// The threads of pictures.cpp and mixer.cpp: those of SDL 2 on the Vita (or with THREADS_SDL), elsewhere those of C++.
#pragma once

#if defined(__vita__) || defined(THREADS_SDL)
#include <SDL.h>
#ifdef __vita__
#include <psp2/kernel/cpu.h>
#include <psp2/kernel/threadmgr.h>
#include "watch.h"
#endif

namespace threads
{

struct Mutex
{
	SDL_mutex *m = SDL_CreateMutex();
	void lock() { SDL_LockMutex(m); }
	void unlock() { SDL_UnlockMutex(m); }
};

// Everything here is called with the mutex locked
struct Condition
{
	SDL_cond *c = SDL_CreateCond();
	void one() { SDL_CondSignal(c); }
	void all() { SDL_CondBroadcast(c); }
	void wait(Mutex &m) { SDL_CondWait(c, m.m); }
	void wait(Mutex &m, int ms) { SDL_CondWaitTimeout(c, m.m, ms); }
};

inline bool start(int (*f)(void *), const char *name)
{
	SDL_Thread *t = SDL_CreateThreadWithStackSize(f, name, 128 * 1024, nullptr);
	if (t)
		SDL_DetachThread(t);
	return t != nullptr;
}

// So many of pictures.cpp beside the main thread
inline int count() { return 2; }

// Called by a thread when it begins. priority: on the Vita, where a higher number has to wait for the lower ones
inline void settle(int priority)
{
#ifdef __vita__
	// Not on core 0, where the game usually runs
	sceKernelChangeThreadCpuAffinityMask(sceKernelGetThreadId(), SCE_KERNEL_CPU_MASK_USER_1 | SCE_KERNEL_CPU_MASK_USER_2);
	sceKernelChangeThreadPriority(sceKernelGetThreadId(), priority);
	vita_watchThis();
#else
	(void) priority;
#endif
}

} // namespace threads

#else
#include <chrono>
#include <condition_variable>
#include <mutex>
#include <system_error>
#include <thread>

namespace threads
{

typedef std::mutex Mutex;

struct Condition
{
	std::condition_variable_any c;
	void one() { c.notify_one(); }
	void all() { c.notify_all(); }
	void wait(Mutex &m) { c.wait(m); }
	void wait(Mutex &m, int ms) { c.wait_for(m, std::chrono::milliseconds(ms)); }
};

inline bool start(int (*f)(void *), const char *)
{
	try
	{
		std::thread(f, nullptr).detach();
		return true;
	}
	catch (const std::system_error &)
	{
		return false;
	}
}

// One for each core but that of the main thread. Of many cores only some are fast on a phone, and src/fill.lua has at most 8 tasks at a time.
inline int count()
{
	int cores = std::thread::hardware_concurrency(); // 0: not known
	return cores == 0 ? 2 : cores < 3 ? 1 : cores > 5 ? 4 : cores - 1;
}

inline void settle(int) {}

} // namespace threads
#endif
