// tools/vita/ was written for SDL 2, this engine has SDL 3: the few names threads.h asks for
#pragma once
#include <SDL3/SDL.h>
typedef SDL_Mutex SDL_mutex;
typedef SDL_Condition SDL_cond;
#define SDL_CreateCond SDL_CreateCondition
#define SDL_CondSignal SDL_SignalCondition
#define SDL_CondBroadcast SDL_BroadcastCondition
#define SDL_CondWait SDL_WaitCondition
#define SDL_CondWaitTimeout SDL_WaitConditionTimeout

inline SDL_Thread *SDL_CreateThreadWithStackSize(SDL_ThreadFunction f, const char *name, size_t stack, void *data)
{
	SDL_PropertiesID p = SDL_CreateProperties();
	SDL_SetPointerProperty(p, SDL_PROP_THREAD_CREATE_ENTRY_FUNCTION_POINTER, reinterpret_cast<void *>(f));
	SDL_SetPointerProperty(p, SDL_PROP_THREAD_CREATE_USERDATA_POINTER, data);
	SDL_SetStringProperty(p, SDL_PROP_THREAD_CREATE_NAME_STRING, name);
	SDL_SetNumberProperty(p, SDL_PROP_THREAD_CREATE_STACKSIZE_NUMBER, Sint64(stack));
	SDL_Thread *t = SDL_CreateThreadWithProperties(p);
	SDL_DestroyProperties(p);
	return t;
}
