// The synthesizer of synth.cpp on a thread of its own, for src/mixer.lua:
//   job = require("vita.synth")(code, start, base, volume, bank, wave1, wave2, wave3, wave4, ahead, most)
//     files as strings, a wave can be false; ahead: how many blocks it keeps ready, most: how many it makes in all, 0: until the song ends
//   job:take(pointer) -> true and copies the next 1024 samples there, or false: none is ready
//   job:ready([count, ms]) -> blocks that are ready, whether these are the last, voices. Waits up to ms for count blocks.
//   job:close()
#include <string.h>
#include <algorithm>
#include <deque>
#include <vector>
#include <lua.hpp>
#include <SDL.h>
#include <psp2/kernel/cpu.h>
#include <psp2/kernel/threadmgr.h>
#include "synth.h"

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

SDL_mutex *mutex;
SDL_cond *changed; // work for the thread, or something it has made
std::vector<Job *> jobs;
Job *busy; // the thread works on it without the mutex
Block fresh;

struct Lock
{
	Lock() { SDL_LockMutex(mutex); }
	~Lock() { SDL_UnlockMutex(mutex); }
};

int work(void *)
{
	// Not on the core where the game usually runs, and after everything that is in a hurry, such as the thread that feeds the loudspeaker
	sceKernelChangeThreadCpuAffinityMask(sceKernelGetThreadId(), SCE_KERNEL_CPU_MASK_USER_1 | SCE_KERNEL_CPU_MASK_USER_2);
	sceKernelChangeThreadPriority(sceKernelGetThreadId(), 170);
	Lock lock;
	for (;;)
	{
		Job *next = nullptr; // the one that runs dry first
		for (Job *j : jobs)
			if (!j->over && j->ready.size() < j->ahead && (!next || j->ready.size() < next->ready.size()))
				next = j;
		if (!next)
		{
			SDL_CondWait(changed, mutex);
			continue;
		}
		busy = next;
		SDL_UnlockMutex(mutex);
		next->song.render(fresh.samples, BLOCK);
		SDL_LockMutex(mutex);
		busy = nullptr;
		next->ready.push_back(fresh);
		next->made++;
		next->voices = next->song.voices();
		next->over = next->song.done() || (next->most && next->made >= next->most);
		SDL_CondBroadcast(changed);
	}
	return 0;
}

Job *&place(lua_State *L) { return *(Job **) luaL_checkudata(L, 1, "vita.synth"); }

int close(lua_State *L)
{
	Job *&job = place(L);
	if (!job)
		return 0;
	{
		Lock lock;
		while (busy == job)
			SDL_CondWait(changed, mutex);
		jobs.erase(std::find(jobs.begin(), jobs.end(), job));
	}
	delete job;
	job = nullptr;
	return 0;
}

int take(lua_State *L)
{
	Job *job = place(L);
	void *to = lua_touserdata(L, 2);
	luaL_argcheck(L, to, 2, "pointer expected");
	bool found = false;
	if (job)
	{
		Lock lock;
		found = !job->ready.empty();
		if (found)
		{
			memcpy(to, job->ready.front().samples, sizeof(Block));
			job->ready.pop_front();
			SDL_CondBroadcast(changed);
		}
	}
	lua_pushboolean(L, found);
	return 1;
}

int ready(lua_State *L)
{
	Job *job = place(L);
	size_t count = (size_t) luaL_optinteger(L, 2, 0);
	Uint32 until = SDL_GetTicks() + (Uint32) luaL_optinteger(L, 3, 0);
	size_t n = 0;
	bool over = true;
	int voices = 0;
	if (job)
	{
		Lock lock;
		while (job->ready.size() < count && !job->over)
		{
			int left = (int) (until - SDL_GetTicks());
			if (left <= 0)
				break;
			SDL_CondWaitTimeout(changed, mutex, left);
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
	lua_settop(L, 11);
	for (int i = 0; i < 6; i++)
		if (i < 2 || lua_toboolean(L, from[i]))
			files[i]->data = (const uint8_t *) luaL_checklstring(L, from[i], &files[i]->size);
	d.start = luaL_checkinteger(L, 2);
	d.base = luaL_checkinteger(L, 3);
	d.volume = luaL_checkinteger(L, 4);
	int ahead = luaL_checkinteger(L, 10), most = luaL_optinteger(L, 11, 0);
	if (!mutex)
	{
		mutex = SDL_CreateMutex();
		changed = SDL_CreateCond();
		SDL_Thread *thread = SDL_CreateThreadWithStackSize(work, "synthesizer", 128 * 1024, nullptr);
		if (!thread)
		{
			SDL_DestroyMutex(mutex);
			mutex = nullptr;
			return luaL_error(L, "no thread for the sound: %s", SDL_GetError());
		}
		SDL_DetachThread(thread);
	}
	Job **job = (Job **) lua_newuserdata(L, sizeof(Job *));
	*job = nullptr;
	luaL_getmetatable(L, "vita.synth");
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
	SDL_CondBroadcast(changed);
	return 1;
}

} // namespace

extern "C" int luaopen_vita_synth(lua_State *L)
{
	static const luaL_Reg methods[] = {{"take", take}, {"ready", ready}, {"close", close}, {"__gc", close}, {nullptr, nullptr}};
	luaL_newmetatable(L, "vita.synth");
	lua_pushvalue(L, -1);
	lua_setfield(L, -2, "__index");
	luaL_setfuncs(L, methods, 0);
	lua_pushcfunction(L, create);
	return 1;
}
