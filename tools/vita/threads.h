// The threads of pictures.cpp: those of SDL 2 on the Vita (or with THREADS_SDL), elsewhere those of C++.
#pragma once

#if defined(__vita__) || defined(THREADS_SDL)
#include <SDL.h>
#ifdef __vita__
#include <psp2/kernel/cpu.h>
#include <psp2/kernel/threadmgr.h>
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

inline bool start(int (*f)(void *))
{
	SDL_Thread *t = SDL_CreateThreadWithStackSize(f, "pictures", 128 * 1024, nullptr);
	if (t)
		SDL_DetachThread(t);
	return t != nullptr;
}

// Called by a thread when it begins
inline void settle()
{
#ifdef __vita__
	// The game usually runs on core 0. The sound (mixer.cpp, priority 170) and all else goes first.
	sceKernelChangeThreadCpuAffinityMask(sceKernelGetThreadId(), SCE_KERNEL_CPU_MASK_USER_1 | SCE_KERNEL_CPU_MASK_USER_2);
	sceKernelChangeThreadPriority(sceKernelGetThreadId(), 180);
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

inline bool start(int (*f)(void *))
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

inline void settle() {}

} // namespace threads
#endif
