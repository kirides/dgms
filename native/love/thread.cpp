// love.thread: each thread has a Lua of its own. It has neither the window nor the state of the game; channels carry copies between them.
#include "love/api.h"
#include <chrono>
#include <condition_variable>
#include <deque>
#include <map>
#include <thread>
#ifdef __vita__
#include <SDL3/SDL.h>
#include <functional>
#include <utility>
extern "C" {
#include "luajit.h"
}
#endif

extern "C" int luaopen_dgms_pictures(lua_State *L);
extern "C" int luaopen_dgms_synth(lua_State *L);

namespace dgms::love {
int openUtf8(lua_State *L);
bool libraries = true;
namespace {

struct Variant {
	enum { none, yesNo, number, text, table, thing, pointer } kind = none;
	double n = 0;
	std::string s;
	std::shared_ptr<std::vector<std::pair<Variant, Variant>>> t;
	Ref<Thing> o;
	void *p = nullptr;
};
Variant take(lua_State *L, int at, int deep = 0)
{
	Variant v;
	if (at < 0) at = lua_gettop(L) + at + 1;
	switch (lua_type(L, at)) {
	case LUA_TNONE: case LUA_TNIL: break;
	case LUA_TBOOLEAN: v.kind = Variant::yesNo; v.n = lua_toboolean(L, at); break;
	case LUA_TNUMBER: v.kind = Variant::number; v.n = lua_tonumber(L, at); break;
	case LUA_TSTRING: v.kind = Variant::text; v.s = str(L, at); break;
	case LUA_TLIGHTUSERDATA: v.kind = Variant::pointer; v.p = lua_touserdata(L, at); break;
	case LUA_TTABLE:
		if (deep > 32) fail("a table that holds itself cannot go through a channel");
		v.kind = Variant::table;
		v.t = std::make_shared<std::vector<std::pair<Variant, Variant>>>();
		luaL_checkstack(L, 6, "too deep");
		lua_pushnil(L);
		for (;;) { // through `next`, which knows the views of the state
			lua_getglobal(L, "next");
			lua_pushvalue(L, at);
			lua_pushvalue(L, -3);
			lua_call(L, 2, 2);
			if (lua_isnil(L, -2)) {
				lua_pop(L, 3);
				break;
			}
			v.t->push_back({take(L, -2, deep + 1), take(L, -1, deep + 1)});
			lua_pop(L, 1);
			lua_remove(L, -2);
		}
		break;
	default:
		if (Thing *t = thing(L, at)) {
			v.kind = Variant::thing;
			v.o = Ref<Thing>(t);
			break;
		}
		fail("boolean, number, string, love type, or table expected, got %s", luaL_typename(L, at));
	}
	return v;
}
void give(lua_State *L, const Variant &v)
{
	luaL_checkstack(L, 4, "too deep");
	switch (v.kind) {
	case Variant::none: lua_pushnil(L); break;
	case Variant::yesNo: lua_pushboolean(L, v.n != 0); break;
	case Variant::number: lua_pushnumber(L, v.n); break;
	case Variant::text: push(L, v.s); break;
	case Variant::pointer: lua_pushlightuserdata(L, v.p); break;
	case Variant::thing: push(L, v.o.get()); break;
	case Variant::table:
		lua_createtable(L, 0, int(v.t->size()));
		for (auto &e : *v.t) {
			give(L, e.first);
			give(L, e.second);
			lua_rawset(L, -3);
		}
	}
}

struct Channel : Thing {
	std::mutex m;
	std::condition_variable c;
	std::deque<Variant> q;
	double sent = 0, got = 0;
	const char *type() const override { return "Channel"; }
};
Channel *self(lua_State *L) { return check<Channel>(L, 1, "Channel"); }
int cPush(lua_State *L)
{
	Channel *c = self(L);
	Variant v = take(L, 2);
	std::lock_guard g(c->m);
	c->q.push_back(std::move(v));
	c->c.notify_all();
	return lua_pushnumber(L, ++c->sent), 1;
}
int cSupply(lua_State *L) // waits until it was taken
{
	Channel *c = self(L);
	Variant v = take(L, 2);
	std::unique_lock g(c->m);
	c->q.push_back(std::move(v));
	double id = ++c->sent;
	c->c.notify_all();
	auto taken = [&] { return c->got >= id; };
	bool ok = true;
	if (lua_isnoneornil(L, 3)) c->c.wait(g, taken);
	else ok = c->c.wait_for(g, std::chrono::duration<double>(luaL_checknumber(L, 3)), taken);
	return lua_pushboolean(L, ok), 1;
}
int out(lua_State *L, std::unique_lock<std::mutex> &g, bool keep)
{
	Channel *c = self(L);
	if (c->q.empty()) return lua_pushnil(L), 1;
	Variant v = keep ? c->q.front() : std::move(c->q.front());
	if (!keep) {
		c->q.pop_front();
		c->got++;
		c->c.notify_all();
	}
	g.unlock();
	return give(L, v), 1;
}
int cPop(lua_State *L)
{
	std::unique_lock g(self(L)->m);
	return out(L, g, false);
}
int cPeek(lua_State *L)
{
	std::unique_lock g(self(L)->m);
	return out(L, g, true);
}
int cDemand(lua_State *L)
{
	Channel *c = self(L);
	std::unique_lock g(c->m);
	auto there = [&] { return !c->q.empty(); };
	if (lua_isnoneornil(L, 2)) c->c.wait(g, there);
	else c->c.wait_for(g, std::chrono::duration<double>(luaL_checknumber(L, 2)), there);
	return out(L, g, false);
}
int cCount(lua_State *L)
{
	std::lock_guard g(self(L)->m);
	return lua_pushnumber(L, double(self(L)->q.size())), 1;
}
int cHasRead(lua_State *L)
{
	std::lock_guard g(self(L)->m);
	return lua_pushboolean(L, self(L)->got >= luaL_checknumber(L, 2)), 1;
}
int cClear(lua_State *L)
{
	Channel *c = self(L);
	std::lock_guard g(c->m);
	c->got += double(c->q.size());
	c->q.clear();
	c->c.notify_all();
	return 0;
}
int newChannel(lua_State *L) { return push(L, Ref<Channel>(new Channel).get()), 1; }
int getChannel(lua_State *L)
{
	static std::mutex m;
	static std::map<std::string, Ref<Channel>> all;
	std::lock_guard g(m);
	Ref<Channel> &c = all[str(L, 1)];
	if (!c) c = Ref<Channel>(new Channel);
	return push(L, c.get()), 1;
}

#ifdef __vita__ // where std::thread has no say in how large its stack is: a megabyte or so for each is too much, and 64 KB too little for Lua
class Worker {
	SDL_Thread *t = nullptr;

public:
	Worker() = default;
	template <class F> explicit Worker(F f)
	{
		auto *run = new std::function<void()>([f = std::make_shared<F>(std::move(f))] { (*f)(); });
		SDL_PropertiesID p = SDL_CreateProperties();
		SDL_SetPointerProperty(p, SDL_PROP_THREAD_CREATE_ENTRY_FUNCTION_POINTER, reinterpret_cast<void *>(+[](void *of) {
			std::unique_ptr<std::function<void()>> it(static_cast<std::function<void()> *>(of));
			(*it)();
			return 0;
		}));
		SDL_SetPointerProperty(p, SDL_PROP_THREAD_CREATE_USERDATA_POINTER, run);
		SDL_SetStringProperty(p, SDL_PROP_THREAD_CREATE_NAME_STRING, "lua");
		SDL_SetNumberProperty(p, SDL_PROP_THREAD_CREATE_STACKSIZE_NUMBER, 256 * 1024);
		t = SDL_CreateThreadWithProperties(p);
		SDL_DestroyProperties(p);
		if (!t) delete run, fail("Could not start a thread: %s", SDL_GetError());
	}
	Worker(Worker &&o) noexcept : t(std::exchange(o.t, nullptr)) {}
	Worker &operator=(Worker &&o) noexcept { return t = std::exchange(o.t, nullptr), *this; }
	bool joinable() const { return t != nullptr; }
	void join() { SDL_WaitThread(std::exchange(t, nullptr), nullptr); }
	void detach() { SDL_DetachThread(std::exchange(t, nullptr)); }
};
#else
using Worker = std::thread;
#endif

struct Thread : Thing {
	std::string code, name;
	Worker t;
	std::atomic<bool> running{false};
	std::mutex m;
	std::string error;
	const char *type() const override { return "Thread"; }
	~Thread() override { if (t.joinable()) t.detach(); }
	void run(std::vector<Variant> args)
	{
		lua_State *L = luaL_newstate();
		luaL_openlibs(L);
#ifdef __vita__
		luaJIT_setmode(L, 0, LUAJIT_MODE_ENGINE | LUAJIT_MODE_OFF); // memory for code is writable or not for all threads at once: only the first compiles
#endif
		openAll(L, false);
		openParts(L);
		lua_getglobal(L, "debug");
		lua_getfield(L, -1, "traceback");
		int trace = lua_gettop(L);
		bool bad = luaL_loadbuffer(L, code.data(), code.size(), name.c_str());
		if (!bad) {
			for (auto &a : args) give(L, a);
			bad = lua_pcall(L, int(args.size()), 0, trace);
		}
		if (bad) {
			std::lock_guard g(m);
			error = lua_tostring(L, -1) ? lua_tostring(L, -1) : "?";
			fprintf(stderr, "thread: %s\n", error.c_str());
		}
		args.clear();
		lua_close(L);
		running = false;
	}
	static void openParts(lua_State *L)
	{
		lua_getglobal(L, "package");
		lua_getfield(L, -1, "preload");
		lua_pushcfunction(L, openUtf8);
		lua_setfield(L, -2, "utf8");
		if (!libraries) return lua_pop(L, 2);
		lua_pushcfunction(L, luaopen_dgms_pictures);
		lua_setfield(L, -2, "dgms.pictures");
		lua_pushcfunction(L, luaopen_dgms_synth);
		lua_setfield(L, -2, "dgms.synth");
		lua_pop(L, 2);
	}
};
std::mutex threads;
std::vector<Ref<Thread>> started;
Thread *thread(lua_State *L) { return check<Thread>(L, 1, "Thread"); }
int newThread(lua_State *L)
{
	Ref<Thread> t(new Thread);
	if (to<Data>(L, 1)) t->code = bytesOf(L, 1), t->name = "@thread";
	else {
		std::string s = str(L, 1);
		if (s.size() >= 1024 || s.find('\n') != std::string::npos) t->code = s, t->name = "=thread";
		else if (!readFile(s, t->code)) fail("Could not open file %s. Does not exist.", s.c_str());
		else t->name = "@" + s;
	}
	return push(L, t.get()), 1;
}
int tStart(lua_State *L)
{
	Ref<Thread> t(thread(L));
	if (t->running) return lua_pushboolean(L, 0), 1;
	if (t->t.joinable()) t->t.join();
	std::vector<Variant> args;
	for (int i = 2; i <= lua_gettop(L); i++) args.push_back(take(L, i));
	t->running = true;
	t->error.clear();
	t->t = Worker([p = t.get(), a = std::move(args)]() mutable { p->run(std::move(a)); });
	std::lock_guard g(threads);
	for (size_t i = started.size(); i-- > 0;)
		if (!started[i]->running && started[i].get() != t.get()) {
			if (started[i]->t.joinable()) started[i]->t.join();
			started.erase(started.begin() + long(i));
		}
	started.push_back(t);
	return lua_pushboolean(L, 1), 1;
}
int tWait(lua_State *L)
{
	if (thread(L)->t.joinable()) thread(L)->t.join();
	return 0;
}
int tRunning(lua_State *L) { return lua_pushboolean(L, thread(L)->running), 1; }
int tError(lua_State *L)
{
	std::lock_guard g(thread(L)->m);
	thread(L)->error.empty() ? lua_pushnil(L) : lua_pushstring(L, thread(L)->error.c_str());
	return 1;
}
} // namespace

void closeThreads() // those that still wait for work end with the program
{
	std::lock_guard g(threads);
	for (auto &t : started) {
		if (!t->t.joinable()) continue;
		for (int i = 0; i < 100 && t->running; i++) std::this_thread::sleep_for(std::chrono::milliseconds(5));
		if (t->running) t->t.detach(), t->refs++; // its Lua goes on until the end
		else t->t.join();
	}
	started.clear();
}
void openLibraries(lua_State *L) { Thread::openParts(L); }

void openThread(lua_State *L)
{
	static const luaL_Reg all[] = {{"newThread", safe<newThread>}, {"newChannel", safe<newChannel>}, {"getChannel", safe<getChannel>}, {nullptr, nullptr}};
	part(L, "thread", all);
	static const luaL_Reg c[] = {{"push", safe<cPush>}, {"supply", safe<cSupply>}, {"pop", safe<cPop>}, {"peek", safe<cPeek>}, {"demand", safe<cDemand>}, {"getCount", safe<cCount>}, {"hasRead", safe<cHasRead>}, {"clear", safe<cClear>}, {nullptr, nullptr}};
	methods(L, "Channel", c);
	static const luaL_Reg t[] = {{"start", safe<tStart>}, {"wait", safe<tWait>}, {"isRunning", safe<tRunning>}, {"getError", safe<tError>}, {nullptr, nullptr}};
	methods(L, "Thread", t);
}

} // namespace dgms::love
