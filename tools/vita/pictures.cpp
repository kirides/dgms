// convert.cpp for src/native.lua, on the calling thread or on two of its own:
//   P = require("vita.pictures")   P.version: src/native.lua leaves out one that it does not know
//   P.run(name, ...) -> results          the names are in WORKS below, with what they take
//   job = P.start(name, ...)   job:done() -> true when it is ready   job:finish() -> results, waits for them   job:close() gives it up
//   P.wait(ms): until a job is ready, at most so long; does one itself if none of the threads has begun with it
//   P.held() -> bytes of all jobs that are not finished, with what they are made of
// Results that are a file's fault come as an error. Strings are used where they lie: a job keeps them.
#include <math.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <algorithm>
#include <deque>
#include <exception>
#include <new>
#include <lua.hpp>
#include <SDL.h>
#include "libraries/lz4/lz4.h" // of LÖVE
#ifdef __vita__
#include <psp2/kernel/cpu.h>
#include <psp2/kernel/threadmgr.h>
#endif
#include "convert.h"

using namespace convert;

namespace
{

const int VERSION = 1, THREADS = 2, DEEP = 200;
const size_t SMALL = 4096; // jobs of fewer bytes are done at once: handing them over would take longer
const size_t MOST = 64 * 1024 * 1024; // bytes of one result; more is a broken file

struct Work
{
	std::atomic<bool> stop{false};
	std::string out;
	virtual ~Work() {}
	virtual size_t read(lua_State *L) = 0; // arguments from 2 on -> bytes it will hold. Lua's errors jump out of here: no objects on the stack
	virtual bool run() { return true; }    // on any thread; false: broken
	virtual int give(lua_State *L)         // the results
	{
		lua_pushlstring(L, out.data(), out.size());
		return 1;
	}
};

Bytes bytes(lua_State *L, int i)
{
	Bytes b;
	b.data = (const uint8_t *) luaL_checklstring(L, i, &b.size);
	return b;
}

size_t number(lua_State *L, int i)
{
	lua_Number n = luaL_checknumber(L, i);
	luaL_argcheck(L, n >= 0 && n <= MOST, i, "out of range");
	return (size_t) n;
}

const uint8_t *palette(lua_State *L, int i)
{
	if (lua_isnoneornil(L, i))
		return nullptr;
	Bytes b = bytes(L, i);
	luaL_argcheck(L, b.size == 1024, i, "256 colours expected");
	return b.data;
}

double field(lua_State *L, int table, int i)
{
	lua_rawgeti(L, table, i);
	double n = lua_tonumber(L, -1);
	lua_pop(L, 1);
	return n;
}

// lz(s)   longer(s): type 0x11   expand(s, size)   -> unpacked
struct Unpack : Work
{
	Bytes in;
	size_t read(lua_State *L) override
	{
		in = bytes(L, 2);
		return in.size + (in.size < 4 ? 0 : in.data[1] | in.data[2] << 8 | in.data[3] << 16);
	}
	bool run() override { return unpack(in, out); }
};
struct Longer : Unpack
{
	bool run() override { return unpackLonger(in, out); }
};
struct Expand : Unpack
{
	size_t size;
	size_t read(lua_State *L) override
	{
		in = bytes(L, 2);
		size = number(L, 3);
		return in.size + size;
	}
	bool run() override { return expand(in, size, out); }
};

// cells(entries, w, h, tiles, from, four, colours or nil) -> px, 256 bytes: 1 where the number of a colour occurs
// entries: the bytes of the console, or a table of numbers (convert.h)
struct Picture : Work
{
	Cells c;
	uint8_t seen[256];
	size_t read(lua_State *L) override
	{
		c.w = number(L, 3), c.h = number(L, 4);
		c.tiles = bytes(L, 5);
		c.from = number(L, 6);
		c.four = lua_toboolean(L, 7);
		c.colours = palette(L, 8);
		size_t n = c.w * c.h;
		luaL_argcheck(L, c.w <= 8192 && c.h <= 65536 && n <= MOST / 256, 3, "too large");
		if (lua_istable(L, 2))
		{
			luaL_argcheck(L, lua_objlen(L, 2) >= n, 2, "too short");
			c.entries.resize(n);
			for (size_t i = 0; i < n; i++)
				c.entries[i] = (uint32_t) field(L, 2, i + 1);
		}
		else
		{
			Bytes e = bytes(L, 2);
			luaL_argcheck(L, e.size >= 2 * n, 2, "too short");
			c.entries.resize(n);
			for (size_t i = 0; i < n; i++)
				c.entries[i] = e.data[2 * i] | e.data[2 * i + 1] << 8;
		}
		return n * 64 * (c.colours ? 4 : 1) + c.tiles.size;
	}
	bool run() override
	{
		cells(c, out, seen);
		return true;
	}
	int give(lua_State *L) override
	{
		Work::give(L);
		lua_pushlstring(L, (const char *) seen, 256);
		return 2;
	}
};

// objects({ x, y, w, h, start, colour, across, down, ... }, tiles, four, colours, w, h, trim) -> rgba, and with trim x, y, w, h of what is left,
// or nothing
struct Figure : Work
{
	std::vector<Object> list;
	Bytes tiles, colours;
	bool four, cut, left = true;
	int w, h, box[4];
	size_t read(lua_State *L) override
	{
		luaL_checktype(L, 2, LUA_TTABLE);
		tiles = bytes(L, 3);
		four = lua_toboolean(L, 4);
		colours = bytes(L, 5);
		w = (int) number(L, 6), h = (int) number(L, 7);
		cut = lua_toboolean(L, 8);
		luaL_argcheck(L, w <= 4096 && (size_t) w * h <= MOST / 4, 6, "too large");
		size_t n = lua_objlen(L, 2) / 8;
		list.resize(n);
		for (size_t i = 0; i < n; i++)
		{
			double v[8];
			for (int k = 0; k < 8; k++)
				v[k] = field(L, 2, 8 * i + k + 1);
			list[i] = {(int) v[0], (int) v[1], (int) v[2], (int) v[3], (int64_t) v[4], (int) v[5], v[6] != 0, v[7] != 0};
			const Object &o = list[i];
			luaL_argcheck(L, o.x >= 0 && o.y >= 0 && o.w >= 8 && o.h >= 8 && o.w <= w - o.x && o.h <= h - o.y && o.colour >= 0, 2, "outside");
		}
		return (size_t) w * h * 4 + tiles.size;
	}
	bool run() override
	{
		convert::objects(list, tiles, four, colours, w, h, out);
		if (cut)
			left = trim(out, w, h, box);
		return true;
	}
	int give(lua_State *L) override
	{
		if (!left)
			return 0;
		Work::give(L);
		for (int i = 0; cut && i < 4; i++)
			lua_pushinteger(L, box[i]);
		return cut ? 5 : 1;
	}
};

// water({ index, w, h, makes, ... }, w, h, wet) -> one byte for each px
struct Water : Work
{
	std::vector<Layer> layers;
	size_t w, h;
	bool wet;
	size_t read(lua_State *L) override
	{
		luaL_checktype(L, 2, LUA_TTABLE);
		w = number(L, 3), h = number(L, 4);
		wet = lua_toboolean(L, 5);
		luaL_argcheck(L, w <= 65536 && h <= 65536 && w * h <= MOST, 3, "too large");
		size_t n = lua_objlen(L, 2) / 4;
		layers.resize(n);
		for (size_t i = 0; i < n; i++)
		{
			size_t size = 0, makes = 0;
			lua_rawgeti(L, 2, 4 * i + 1);
			lua_rawgeti(L, 2, 4 * i + 4);
			Layer &l = layers[i];
			l.index = (const uint8_t *) lua_tolstring(L, -2, &size), l.makes = (const uint8_t *) lua_tolstring(L, -1, &makes);
			lua_pop(L, 2); // the table keeps them
			l.w = (size_t) field(L, 2, 4 * i + 2), l.h = (size_t) field(L, 2, 4 * i + 3);
			luaL_argcheck(L, l.index && makes == 256 && l.w <= 65536 && l.h <= 65536 && l.w * l.h <= size, 2, "too short");
		}
		return w * h * (1 + n);
	}
	bool run() override
	{
		water(layers, w, h, wet, out);
		return true;
	}
};

// paint(index, colours) -> rgba
struct Paint : Work
{
	Bytes index;
	const uint8_t *colours;
	size_t read(lua_State *L) override
	{
		index = bytes(L, 2);
		luaL_checkstring(L, 3);
		colours = palette(L, 3);
		return 5 * index.size;
	}
	bool run() override
	{
		paint(index, colours, out);
		return true;
	}
};

// holes(a, b or nil) -> how many bytes are 0 in both
struct Holes : Work
{
	Bytes a, b;
	size_t n = 0;
	size_t read(lua_State *L) override
	{
		a = bytes(L, 2);
		if (!lua_isnoneornil(L, 3))
		{
			b = bytes(L, 3);
			luaL_argcheck(L, b.size == a.size, 3, "another size");
		}
		return a.size + b.size;
	}
	bool run() override
	{
		n = holes(a.data, b.data, a.size);
		return true;
	}
	int give(lua_State *L) override
	{
		lua_pushnumber(L, (lua_Number) n);
		return 1;
	}
};

// bc1(rgba, w, h) -> blocks
struct Bc1 : Work
{
	Bytes px;
	size_t w, h;
	size_t read(lua_State *L) override
	{
		px = bytes(L, 2);
		w = number(L, 3), h = number(L, 4);
		luaL_argcheck(L, w <= 65536 && h <= 65536 && w * h <= px.size / 4, 2, "too short");
		return px.size;
	}
	bool run() override
	{
		bc1(px.data, w, h, out, stop);
		return true;
	}
};

// shorten(from, to, n): pointers to rgba8 and rgb5a1. For P.run only: nobody keeps what they point to
struct Shorten : Work
{
	const uint8_t *from;
	uint16_t *to;
	size_t n;
	size_t read(lua_State *L) override
	{
		from = (const uint8_t *) lua_topointer(L, 2), to = (uint16_t *) lua_topointer(L, 3); // also arrays of the FFI
		n = number(L, 4);
		luaL_argcheck(L, from && to, 2, "pointers expected");
		return 0;
	}
	bool run() override
	{
		shorten(from, to, n);
		return true;
	}
	int give(lua_State *) override { return 0; }
};

// columns(rgba, w, h) -> first line that is not empty (h: none), { [x] = { first, last y } }
struct Columns : Work
{
	Bytes px;
	int w, h, top;
	std::vector<int> first, last;
	size_t read(lua_State *L) override
	{
		px = bytes(L, 2);
		w = (int) number(L, 3), h = (int) number(L, 4);
		luaL_argcheck(L, w <= 65536 && h <= 65536 && (size_t) w * h <= px.size / 4, 2, "too short");
		return px.size;
	}
	bool run() override
	{
		top = h;
		first.assign(w, -1);
		last.assign(w, -1);
		for (int y = 0; y < h; y++)
			for (int x = 0; x < w; x++)
				if (px.data[4 * ((size_t) y * w + x) + 3])
				{
					top = std::min(top, y);
					if (first[x] < 0)
						first[x] = y;
					last[x] = y;
				}
		return true;
	}
	int give(lua_State *L) override
	{
		lua_pushinteger(L, top);
		lua_newtable(L);
		for (int x = 0; x < w; x++)
			if (first[x] >= 0)
			{
				lua_createtable(L, 2, 0);
				lua_pushinteger(L, first[x]);
				lua_rawseti(L, -2, 1);
				lua_pushinteger(L, last[x]);
				lua_rawseti(L, -2, 2);
				lua_rawseti(L, -2, x);
			}
		return 2;
	}
};

// bake(value) -> what src/diskcache.lua writes for it, packed and compressed as love.data.compress does; nothing for what is not kept
struct Bake : Work
{
	std::string plain;
	bool kept = true;
	bool pack(lua_State *L, int i, int deep)
	{
		if (deep > DEEP)
			luaL_error(L, "too deep to be kept");
		char text[40];
		switch (lua_type(L, i))
		{
		case LUA_TNUMBER:
		{
			double n = lua_tonumber(L, i);
			if (n == floor(n) && fabs(n) < 1e9 && !(n == 0 && signbit(n)))
				snprintf(text, sizeof(text), "n%d;", (int) n);
			else
				snprintf(text, sizeof(text), "n%.17g;", n);
			plain += text;
			return true;
		}
		case LUA_TBOOLEAN:
			plain += lua_toboolean(L, i) ? 't' : 'f';
			return true;
		case LUA_TSTRING:
		{
			size_t n;
			const char *s = lua_tolstring(L, i, &n);
			snprintf(text, sizeof(text), "s%u:", (unsigned) n);
			plain += text;
			plain.append(s, n);
			return true;
		}
		case LUA_TTABLE:
			if (lua_getmetatable(L, i))
			{
				lua_pop(L, 1);
				return false;
			}
			luaL_checkstack(L, 4, "too deep to be kept");
			plain += '{';
			lua_pushnil(L);
			while (lua_next(L, i))
			{
				int top = lua_gettop(L);
				if (!pack(L, top - 1, deep + 1) || !pack(L, top, deep + 1))
					return false; // finish and run clear the stack
				lua_pop(L, 1);
			}
			plain += '}';
			return true;
		}
		return false;
	}
	size_t read(lua_State *L) override
	{
		int top = lua_gettop(L);
		kept = pack(L, 2, 0);
		lua_settop(L, top);
		return 2 * plain.size();
	}
	bool run() override
	{
		if (!kept)
			return true;
		int most = LZ4_compressBound((int) plain.size());
		uint32_t size = plain.size();
		out.resize(4 + most);
		memcpy(&out[0], &size, 4);
		int n = LZ4_compress_default(plain.data(), &out[4], (int) size, most);
		std::string().swap(plain);
		out.resize(4 + std::max(n, 0));
		return n > 0;
	}
	int give(lua_State *L) override { return kept ? Work::give(L) : 0; }
};

// unbake(bytes) -> the value
struct Unbake : Work
{
	Bytes in;
	size_t at = 0;
	size_t read(lua_State *L) override
	{
		in = bytes(L, 2);
		return in.size;
	}
	bool run() override
	{
		uint32_t size;
		if (in.size < 4)
			return false;
		memcpy(&size, in.data, 4);
		if (size > MOST)
			return false;
		out.resize(size);
		return LZ4_decompress_safe((const char *) in.data + 4, &out[0], (int) (in.size - 4), (int) size) == (int) size;
	}
	double digits(lua_State *L, char end) // and the sign after them
	{
		const char *from = out.c_str() + at;
		char *to;
		double n = 0;
		for (to = (char *) from; *to >= '0' && *to <= '9' && to - from < 15; to++)
			n = 10 * n + (*to - '0');
		if (to == from || *to != end)
			n = strtod(from, &to);
		if (to == from || *to != end || (size_t) (to - out.c_str()) >= out.size())
			luaL_error(L, "not a number");
		at = to - out.c_str() + 1;
		return n;
	}
	void value(lua_State *L, int deep)
	{
		if (deep > DEEP)
			luaL_error(L, "too deep");
		luaL_checkstack(L, 4, "too deep");
		char c = at < out.size() ? out[at++] : 0;
		if (c == 'n')
			lua_pushnumber(L, digits(L, ';'));
		else if (c == 's')
		{
			double n = digits(L, ':');
			if (!(n >= 0 && n <= out.size() - at))
				luaL_error(L, "cut short");
			lua_pushlstring(L, out.data() + at, (size_t) n);
			at += (size_t) n;
		}
		else if (c == 't' || c == 'f')
			lua_pushboolean(L, c == 't');
		else if (c == '{')
		{
			lua_newtable(L);
			while (at >= out.size() || out[at] != '}')
			{
				value(L, deep + 1);
				value(L, deep + 1);
				lua_rawset(L, -3);
			}
			at++;
		}
		else
			luaL_error(L, "not a value");
	}
	int give(lua_State *L) override
	{
		value(L, 0);
		if (at != out.size())
			luaL_error(L, "too long");
		return 1;
	}
};

template <class T> Work *make() { return new T; }
const struct { const char *name; Work *(*make)(); } WORKS[] = {{"lz", make<Unpack>}, {"longer", make<Longer>}, {"expand", make<Expand>},
	{"cells", make<Picture>}, {"objects", make<Figure>}, {"water", make<Water>}, {"paint", make<Paint>}, {"holes", make<Holes>}, {"bc1", make<Bc1>},
	{"shorten", make<Shorten>}, {"columns", make<Columns>}, {"bake", make<Bake>}, {"unbake", make<Unbake>}};

// Jobs --------------------------------------------------------------------------
enum State { NEW, WAITING, BUSY, READY };
struct Job
{
	Work *work = nullptr;
	std::atomic<State> state{NEW}; // READY is written last: then all else is there
	bool fine = false;
	size_t size = 0;
};

SDL_mutex *mutex;
SDL_cond *added, *ready;
std::deque<Job *> queue;
bool news;     // something has become ready since wait() looked last
size_t held; // only the main thread

bool attempt(Work *w) // memory can run out on any thread
{
	try
	{
		return w->run();
	}
	catch (const std::exception &)
	{
		return false;
	}
}

// With the mutex, which it lets go while it works
void work(Job *j)
{
	j->state = BUSY;
	SDL_UnlockMutex(mutex);
	bool fine = attempt(j->work);
	SDL_LockMutex(mutex);
	j->fine = fine;
	j->state = READY;
	news = true;
	SDL_CondBroadcast(ready);
}

int crew(void *)
{
#ifdef __vita__
	// The game usually runs on core 0. The sound (mixer.cpp, priority 170) and all else goes first.
	sceKernelChangeThreadCpuAffinityMask(sceKernelGetThreadId(), SCE_KERNEL_CPU_MASK_USER_1 | SCE_KERNEL_CPU_MASK_USER_2);
	sceKernelChangeThreadPriority(sceKernelGetThreadId(), 180);
#endif
	SDL_LockMutex(mutex);
	for (;;)
	{
		while (queue.empty())
			SDL_CondWait(added, mutex);
		Job *j = queue.front();
		queue.pop_front();
		work(j);
	}
	return 0;
}

bool threads()
{
	static int running = -1;
	if (running < 0)
	{
		mutex = SDL_CreateMutex();
		added = SDL_CreateCond();
		ready = SDL_CreateCond();
		running = 0;
		for (int i = 0; i < THREADS; i++)
			if (SDL_Thread *t = SDL_CreateThreadWithStackSize(crew, "pictures", 128 * 1024, nullptr))
			{
				SDL_DetachThread(t);
				running++;
			}
	}
	return running > 0;
}

Job *place(lua_State *L) { return (Job *) luaL_checkudata(L, 1, "vita.pictures"); }

void leave(Job *j)
{
	if (!j->work)
		return;
	j->work->stop = true;
	if (j->state == WAITING || j->state == BUSY)
	{
		SDL_LockMutex(mutex); // it may have gone on until now
		if (j->state == WAITING)
			queue.erase(std::find(queue.begin(), queue.end(), j));
		else
			while (j->state == BUSY)
				SDL_CondWait(ready, mutex);
		SDL_UnlockMutex(mutex);
	}
	held -= j->size;
	delete j->work;
	j->work = nullptr;
}

int close(lua_State *L)
{
	leave(place(L));
	return 0;
}

// The arguments of run and start -> the job, on top of the stack
Job *begin(lua_State *L)
{
	const char *name = luaL_checkstring(L, 1);
	Work *(*make)() = nullptr;
	for (const auto &w : WORKS)
		if (!strcmp(w.name, name))
			make = w.make;
	luaL_argcheck(L, make, 1, "not known");
	int top = lua_gettop(L);
	Job *j = new (lua_newuserdata(L, sizeof(Job))) Job;
	luaL_getmetatable(L, "vita.pictures");
	lua_setmetatable(L, -2);
	lua_insert(L, 1); // out of the way of what counts from the end
	lua_remove(L, 2); // the name: arguments begin at 2 as before
	bool full = false;
	try
	{
		j->work = make();
		j->size = j->work->read(L);
	}
	catch (const std::exception &)
	{
		full = true;
		j->size = 0;
	}
	if (full)
		luaL_error(L, "out of memory");
	held += j->size;
	lua_settop(L, top);
	return j;
}

int results(lua_State *L, Job *j)
{
	if (!j->fine)
	{
		leave(j);
		return luaL_error(L, "broken, or out of memory");
	}
	lua_settop(L, 1);
	int n = j->work->give(L);
	leave(j);
	return n;
}

int run(lua_State *L)
{
	Job *j = begin(L);
	j->fine = attempt(j->work);
	return results(L, j);
}

int start(lua_State *L)
{
	Job *j = begin(L);
	if (j->size < SMALL || !threads())
	{
		j->fine = attempt(j->work);
		j->state = READY;
	}
	else
	{
		int n = lua_gettop(L);
		lua_createtable(L, n, 0); // what it is made of has to stay as long as the job
		for (int i = 2; i <= n; i++)
		{
			lua_pushvalue(L, i);
			lua_rawseti(L, -2, i - 1);
		}
		lua_setfenv(L, 1);
		SDL_LockMutex(mutex);
		j->state = WAITING;
		queue.push_back(j);
		SDL_CondSignal(added);
		SDL_UnlockMutex(mutex);
	}
	lua_settop(L, 1);
	return 1;
}

bool over(Job *j)
{
	return j->state == READY || !j->work;
}

int done(lua_State *L)
{
	lua_pushboolean(L, over(place(L)));
	return 1;
}

int finish(lua_State *L)
{
	Job *j = place(L);
	luaL_argcheck(L, j->work, 1, "closed");
	if (!over(j))
	{
		SDL_LockMutex(mutex);
		if (j->state == WAITING)
		{
			queue.erase(std::find(queue.begin(), queue.end(), j));
			work(j);
		}
		while (j->state != READY)
			SDL_CondWait(ready, mutex);
		SDL_UnlockMutex(mutex);
	}
	return results(L, j);
}

int wait(lua_State *L)
{
	int ms = (int) number(L, 1);
	if (!threads())
		return 0;
	SDL_LockMutex(mutex);
	if (!news && !queue.empty())
	{
		Job *j = queue.front();
		queue.pop_front();
		work(j);
	}
	else if (!news)
		SDL_CondWaitTimeout(ready, mutex, ms);
	news = false;
	SDL_UnlockMutex(mutex);
	return 0;
}

int holds(lua_State *L)
{
	lua_pushnumber(L, (lua_Number) held);
	return 1;
}

} // namespace

extern "C" int luaopen_vita_pictures(lua_State *L)
{
	static const luaL_Reg methods[] = {{"done", done}, {"finish", finish}, {"close", close}, {"__gc", close}, {nullptr, nullptr}};
	static const luaL_Reg functions[] = {{"run", run}, {"start", start}, {"wait", wait}, {"held", holds}, {nullptr, nullptr}};
	luaL_newmetatable(L, "vita.pictures");
	lua_pushvalue(L, -1);
	lua_setfield(L, -2, "__index");
	luaL_setfuncs(L, methods, 0);
	lua_newtable(L);
	luaL_setfuncs(L, functions, 0);
	lua_pushinteger(L, VERSION);
	lua_setfield(L, -2, "version");
	return 1;
}
