// The synthesizer of synth.cpp on a thread of its own, for src/mixer.lua:
//   job = require("dgms.synth")(code, start, base, volume, bank, wave1, wave2, wave3, wave4, ahead, most, important)
//     files as strings, a wave can be false; ahead: how many blocks it keeps ready, most: how many it makes in all, 0: until the song ends
//   job:take(pointer) -> true and copies the next 1024 samples there, or false: none is ready
//   job:ready([count, ms]) -> blocks that are ready, whether these are the last, voices. Waits up to ms for count blocks.
//   job:close()
#include <string.h>
#include <algorithm>
#include <chrono>
#include <deque>
#include <vector>
#include <lua.hpp>
#include "synth.h"
#include "threads.h"

namespace
{

const int BLOCK = 1024;
struct Block { int16_t samples[2 * BLOCK]; };

struct Job
{
	explicit Job(const synth::Song::Data &d) : song(d) {}
	synth::Song song; // only the thread touches it
	std::deque<Block> ready;
	size_t ahead = 1;
	int most = 0, made = 0, voices = 0;
	bool over = false;
};

// Never destroyed: the thread uses them until the program ends
threads::Mutex &mutex = *new threads::Mutex;
threads::Condition &changed = *new threads::Condition; // work for the thread, or something it has made
std::vector<Job *> &jobs = *new std::vector<Job *>;
bool running;
Job *busy; // the thread works on it without the mutex
Block fresh;

struct Lock
{
	Lock() { mutex.lock(); }
	~Lock() { mutex.unlock(); }
};

int work(void *)
{
	threads::settle(170); // after everything that is in a hurry, such as the thread that feeds the loudspeaker
	Lock lock;
	for (;;)
	{
		Job *next = nullptr; // the one that runs dry first
		for (Job *j : jobs)
			if (!j->over && j->ready.size() < j->ahead && (!next || j->ready.size() < next->ready.size()))
				next = j;
		if (!next)
		{
			changed.wait(mutex);
			continue;
		}
		busy = next;
		mutex.unlock();
		next->song.render(fresh.samples, BLOCK);
		mutex.lock();
		busy = nullptr;
		next->ready.push_back(fresh);
		next->made++;
		next->voices = next->song.voices();
		next->over = next->song.done() || (next->most && next->made >= next->most);
		changed.all();
	}
	return 0;
}

Job *&place(lua_State *L) { return *(Job **) luaL_checkudata(L, 1, "dgms.synth"); }

int close(lua_State *L)
{
	Job *&job = place(L);
	if (!job)
		return 0;
	{
		Lock lock;
		while (busy == job)
			changed.wait(mutex);
		jobs.erase(std::find(jobs.begin(), jobs.end(), job));
	}
	delete job;
	job = nullptr;
	return 0;
}

int take(lua_State *L)
{
	Job *job = place(L);
	const int CDATA = 10; // of LuaJIT: an array of the FFI, which tests/test_mixer.lua uses
	luaL_argcheck(L, lua_type(L, 2) == LUA_TLIGHTUSERDATA || lua_type(L, 2) == CDATA, 2, "pointer expected");
	void *to = (void *) lua_topointer(L, 2);
	bool found = false;
	if (job)
	{
		Lock lock;
		found = !job->ready.empty();
		if (found)
		{
			memcpy(to, job->ready.front().samples, sizeof(Block));
			job->ready.pop_front();
			changed.all();
		}
	}
	lua_pushboolean(L, found);
	return 1;
}

int ready(lua_State *L)
{
	Job *job = place(L);
	size_t count = (size_t) luaL_optinteger(L, 2, 0);
	typedef std::chrono::steady_clock Clock;
	const Clock::time_point until = Clock::now() + std::chrono::milliseconds((int) luaL_optinteger(L, 3, 0));
	size_t n = 0;
	bool over = true;
	int voices = 0;
	if (job)
	{
		Lock lock;
		while (job->ready.size() < count && !job->over)
		{
			int left = (int) std::chrono::duration_cast<std::chrono::milliseconds>(until - Clock::now()).count();
			if (left <= 0)
				break;
			changed.wait(mutex, left);
		}
		n = job->ready.size();
		over = job->over;
		voices = job->voices;
	}
	lua_pushinteger(L, (lua_Integer) n);
	lua_pushboolean(L, over);
	lua_pushinteger(L, voices);
	return 3;
}

int create(lua_State *L)
{
	synth::Song::Data d;
	synth::Bytes *files[] = {&d.code, &d.bank, &d.waves[0], &d.waves[1], &d.waves[2], &d.waves[3]};
	static const int from[] = {1, 5, 6, 7, 8, 9};
	lua_settop(L, 12);
	for (int i = 0; i < 6; i++)
		if (i < 2 || lua_toboolean(L, from[i]))
			files[i]->data = (const uint8_t *) luaL_checklstring(L, from[i], &files[i]->size);
	d.start = luaL_checkinteger(L, 2);
	d.base = luaL_checkinteger(L, 3);
	d.volume = luaL_checkinteger(L, 4);
	d.important = luaL_optinteger(L, 12, 0);
	int ahead = luaL_checkinteger(L, 10), most = luaL_optinteger(L, 11, 0);
	if (!running)
		running = threads::start(work, "synthesizer");
	if (!running)
		return luaL_error(L, "no thread for the sound");
	Job **job = (Job **) lua_newuserdata(L, sizeof(Job *));
	*job = nullptr;
	luaL_getmetatable(L, "dgms.synth");
	lua_setmetatable(L, -2);
	lua_createtable(L, 6, 0); // the strings have to stay as long as the job
	for (int i = 0; i < 6; i++)
	{
		lua_pushvalue(L, from[i]);
		lua_rawseti(L, -2, i + 1);
	}
	lua_setfenv(L, -2);
	*job = new Job(d);
	(*job)->ahead = std::max(1, ahead);
	(*job)->most = most;
	Lock lock;
	jobs.push_back(*job);
	changed.all();
	return 1;
}

} // namespace

extern "C" int luaopen_dgms_synth(lua_State *L)
{
	static const luaL_Reg methods[] = {{"take", take}, {"ready", ready}, {"close", close}, {"__gc", close}, {nullptr, nullptr}};
	luaL_newmetatable(L, "dgms.synth");
	lua_pushvalue(L, -1);
	lua_setfield(L, -2, "__index");
	luaL_setfuncs(L, methods, 0);
	lua_pushcfunction(L, create);
	return 1;
}
