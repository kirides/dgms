// Where the time of a picture goes: Lua, LÖVE, vitaGL, the C++ of the game, and waiting. For perf.txt, see src/perf.lua. Only some pictures are
// measured, since the clock itself takes time; what it took is subtracted. In all others a call costs a few instructions more than without this.
//   Lua calls LÖVE:     every function that LÖVE hands to Lua goes through called(), see luax_setfuncs in love.patch
//   LÖVE calls vitaGL:  glad gets a small detour for each function of OpenGL, see vita_getProcAddress; SDL's vglSwapBuffers goes through --wrap
//                       with VitaGX its place is taken by vgx/, which calls vita_glBegin and vita_glEnd itself
//   Waiting:            the functions of the system that wait, and those that begin and end a scene, go through --wrap in CMakeLists.txt
#include <string.h>
#include <lua.hpp>
#include <psp2/kernel/processmgr.h>
#include <psp2/kernel/threadmgr.h>
#include <psp2/gxm.h>
#ifdef VITA_VGX
typedef unsigned char GLboolean;
#else
#include <vitaGL.h>
#endif
#include "watch.h"

extern "C" int vita_timing; // the detours read it
int vita_timing = 0;

namespace {

enum Part { LOVE, GAME, GL, SCENE, WAIT, PARTS };
struct Sum { uint32_t us, calls; };
Sum sums[PARTS];                    // as measured: each with what it calls, and with the clock
Sum inLove[PARTS], inGame[PARTS];   // of them, called by LÖVE and by the C++ of the game
Sum inGL[PARTS];
int outer = -1;                     // LOVE or GAME while Lua waits for it
int depth = 0;
bool drawing = false;               // in vitaGL
uint32_t outerSince, glSince, began, held, holding;
const void *watched = nullptr;      // the same, for watch.cpp
const void *ours = nullptr;         // the Lua state of the main thread
SceUID thread = -1;
double inside = 0, whole = 0;       // us that measuring takes: of these inside what is measured, and all in all

inline uint32_t clock() { return sceKernelGetProcessTimeLow(); }

inline void begin(int part)
{
	if (depth++ == 0)
	{
		outer = part;
		outerSince = clock();
	}
}

inline void end()
{
	if (--depth == 0 && outer >= 0)
	{
		sums[outer].us += clock() - outerSince;
		sums[outer].calls++;
		outer = -1;
	}
}

// A function of LÖVE or of the game, called by Lua: upvalue 1 is the function itself
template <int part> int called(lua_State *L)
{
	lua_CFunction f = (lua_CFunction) lua_touserdata(L, lua_upvalueindex(1));
	if (lua_topointer(L, LUA_REGISTRYINDEX) == watched)
	{
		vita_calls[vita_callCount % VITA_CALLS] = (const void *) f;
		vita_callCount = vita_callCount + 1;
		vita_stackMark = (uint32_t) &f;
	}
	if (!vita_timing || lua_topointer(L, LUA_REGISTRYINDEX) != ours) // threads have a Lua of their own
		return f(L);
	begin(part);
	int n = f(L);
	if (vita_timing)
		end();
	return n;
}

int empty(lua_State *) { return 0; }

void add(Part part, uint32_t us)
{
	sums[part].us += us;
	sums[part].calls++;
	Sum *of = drawing ? inGL : outer == LOVE ? inLove : outer == GAME ? inGame : nullptr;
	if (of)
	{
		of[part].us += us;
		of[part].calls++;
	}
}

void clear()
{
	memset(sums, 0, sizeof(sums));
	memset(inLove, 0, sizeof(inLove));
	memset(inGame, 0, sizeof(inGame));
	memset(inGL, 0, sizeof(inGL));
	outer = -1;
	depth = 0;
	drawing = false;
	held = holding = 0;
}

} // namespace

extern "C" void vita_glBegin()
{
	drawing = true;
	glSince = clock();
}

extern "C" void vita_glEnd()
{
	uint32_t us = clock() - glSince;
	drawing = false;
	if (vita_timing)
		add(GL, us);
}

// The detours ------------------------------------------------------------------------------------------------------------------------------------
#define DETOURS 1024
extern "C" void *vita_glTargets[DETOURS];
void *vita_glTargets[DETOURS];
extern "C" volatile uint32_t vita_glLast; // which was called last
volatile uint32_t vita_glLast = DETOURS;
extern "C" char vita_glDetours[]; // 8 bytes each

// They don't know what the functions take, so all registers that may hold arguments are kept, and the stack is as the caller left it. OpenGL is
// only called from one thread and never calls back, so one place for the return address is enough.
__asm__(R"(
	.text
	.syntax unified
	.arm
	.align 3
	.fpu neon
	.global vita_glDetours
vita_glDetours:
	.set detour, 0
	.rept 1024
	movw ip, #detour
	b detoured
	.set detour, detour + 1
	.endr
detoured:
	push {r0, r1}
	movw r0, #:lower16:vita_glLast
	movt r0, #:upper16:vita_glLast
	str ip, [r0]
	movw r0, #:lower16:vita_timing
	movt r0, #:upper16:vita_timing
	ldr r0, [r0]
	movw r1, #:lower16:vita_glTargets
	movt r1, #:upper16:vita_glTargets
	cmp r0, #0
	ldr ip, [r1, ip, lsl #2]
	bne 1f
	pop {r0, r1}
	bx ip
1:	push {r2, r3, ip, lr}
	vpush {d0-d7}
	bl vita_glBegin
	vpop {d0-d7}
	pop {r2, r3, ip, lr}
	movw r0, #:lower16:vita_glReturn
	movt r0, #:upper16:vita_glReturn
	str lr, [r0]
	pop {r0, r1}
	blx ip
	push {r0, r1}
	vpush {d0}
	bl vita_glEnd
	vpop {d0}
	movw r0, #:lower16:vita_glReturn
	movt r0, #:upper16:vita_glReturn
	ldr ip, [r0]
	pop {r0, r1}
	bx ip
	.thumb
)");
extern "C" void *vita_glReturn;
void *vita_glReturn;

// What glad gets for a function of vitaGL
void *vita_timedGL(void *function)
{
	static int used = 0;
	if (!function)
		return nullptr;
	for (int i = 0; i < used; i++)
		if (vita_glTargets[i] == function)
			return vita_glDetours + 8 * i;
	if (used == DETOURS)
		return function;
	vita_glTargets[used] = function;
	return vita_glDetours + 8 * used++;
}

// What Lua gets for a function of LÖVE
void vita_pushTimed(lua_State *L, lua_CFunction f)
{
	lua_pushlightuserdata(L, (void *) f);
	lua_pushcclosure(L, called<LOVE>, 1);
}

// Waiting ----------------------------------------------------------------------------------------------------------------------------------------
static bool measured() { return vita_timing && sceKernelGetThreadId() == thread; }

#define TIMED(part, result, name, takes, gives) \
	extern "C" result __real_##name takes; \
	extern "C" result __wrap_##name takes \
	{ \
		if (!measured()) \
			return __real_##name gives; \
		uint32_t since = clock(); \
		result answer = __real_##name gives; \
		add(part, clock() - since); \
		return answer; \
	}

TIMED(WAIT, int, sceGxmFinish, (SceGxmContext *context), (context))
TIMED(WAIT, int, sceGxmTransferFinish, (void), ())
TIMED(WAIT, int, sceGxmNotificationWait, (const SceGxmNotification *what), (what))
TIMED(WAIT, int, sceGxmDisplayQueueAddEntry, (SceGxmSyncObject *old, SceGxmSyncObject *next, const void *data), (old, next, data))
TIMED(WAIT, int, sceKernelWaitSema, (SceUID sema, int count, SceUInt *timeout), (sema, count, timeout))
TIMED(WAIT, int, sceKernelDelayThread, (SceUInt us), (us))
TIMED(WAIT, int, sceKernelDelayThreadCB, (SceUInt us), (us))
// Mostly the driver of the graphics chip, but it also waits when that has too much to do
extern "C" int __real_sceGxmBeginScene(SceGxmContext *context, unsigned int flags, const SceGxmRenderTarget *target, const SceGxmValidRegion *region,
	SceGxmSyncObject *vertex, SceGxmSyncObject *fragment, const SceGxmColorSurface *color, const SceGxmDepthStencilSurface *depths);
#ifdef VITA_VGX
extern "C" bool vita_depthUse(SceGxmDepthStencilSurface *depths); // vgx/device.cpp
#endif
extern "C" int __wrap_sceGxmBeginScene(SceGxmContext *context, unsigned int flags, const SceGxmRenderTarget *target, const SceGxmValidRegion *region,
	SceGxmSyncObject *vertex, SceGxmSyncObject *fragment, const SceGxmColorSurface *color, const SceGxmDepthStencilSurface *depths)
{
	bool timed = measured();
	uint32_t since = timed ? clock() : 0;
#ifdef VITA_VGX
	SceGxmDepthStencilSurface own = *depths;
	if (vita_depthUse(&own))
		depths = &own;
#endif
	int answer = __real_sceGxmBeginScene(context, flags, target, region, vertex, fragment, color, depths);
	if (timed)
		add(SCENE, clock() - since);
	return answer;
}
TIMED(SCENE, int, sceGxmEndScene, (SceGxmContext *context, const SceGxmNotification *vertex, const SceGxmNotification *fragment),
	(context, vertex, fragment))

extern "C" void __real_vglSwapBuffers(GLboolean dialog);
extern "C" void __wrap_vglSwapBuffers(GLboolean dialog)
{
	bool now = measured() && !drawing;
	if (now)
		vita_glBegin();
	__real_vglSwapBuffers(dialog);
	vita_pictures = vita_pictures + 1;
	if (now)
		vita_glEnd();
}

// For Lua ----------------------------------------------------------------------------------------------------------------------------------------

// How long measuring takes, by measuring what does nothing
static void calibrate(lua_State *L)
{
	const int TIMES = 2000;
	vita_pushTimed(L, empty);
	uint32_t since = clock();
	for (int i = 0; i < TIMES; i++)
	{
		lua_pushvalue(L, -1);
		lua_call(L, 0, 0);
	}
	uint32_t plain = clock() - since;
	clear();
	vita_timing = 1;
	since = clock();
	for (int i = 0; i < TIMES; i++)
	{
		lua_pushvalue(L, -1);
		lua_call(L, 0, 0);
	}
	uint32_t timed = clock() - since;
	vita_timing = 0;
	lua_pop(L, 1);
	inside = (double) sums[LOVE].us / TIMES;
	whole = timed > plain ? (double) (timed - plain) / TIMES : 0;
	if (whole < inside)
		whole = inside;
}

// Time and calls of one part, with what was measured in it (of) taken out
static double own(const Sum &sum, const Sum *of, int first)
{
	double us = sum.us - inside * sum.calls;
	if (of)
		for (int i = first; i < PARTS; i++)
			us -= of[i].us + (whole - inside) * of[i].calls;
	return us > 0 ? us : 0;
}

// frame(measure): a picture ends, the next one is measured or not. Returns of the one that ended, if it was measured, in seconds: all, LÖVE, the
// C++ of the game, vitaGL, beginning and ending scenes, waiting; then the calls of LÖVE and of vitaGL. The rest is Lua.
static int frame(lua_State *L)
{
	uint32_t now = clock();
	bool next = lua_toboolean(L, 1), was = vita_timing && depth == 0;
	vita_timing = 0;
	lua_settop(L, 0);
	if (was)
	{
		// what is in vitaGL is also counted in LÖVE, but only once in inLove: as part of GL
		double calls = 0;
		for (const Sum &s : sums)
			calls += s.calls;
		double parts[] = {
			now - began - held - whole * calls,
			own(sums[LOVE], inLove, GL), own(sums[GAME], inGame, GL), own(sums[GL], inGL, SCENE), own(sums[SCENE], nullptr, 0), own(sums[WAIT], nullptr, 0)};
		for (double us : parts)
			lua_pushnumber(L, us / 1e6);
		lua_pushnumber(L, sums[LOVE].calls);
		lua_pushnumber(L, sums[GL].calls);
	}
	if (next)
	{
		if (!ours)
		{
			ours = lua_topointer(L, LUA_REGISTRYINDEX);
			thread = sceKernelGetThreadId();
			calibrate(L);
		}
		clear();
		began = clock();
		vita_timing = 1;
	}
	return lua_gettop(L);
}

// hold(true) ... hold(false): what happens in between belongs to no part, nor to the picture
static int hold(lua_State *L)
{
	static bool holds = false;
	if (lua_toboolean(L, 1) && vita_timing)
	{
		vita_timing = 0;
		holds = true;
		holding = clock();
	}
	else if (holds && !lua_toboolean(L, 1))
	{
		holds = false;
		held += clock() - holding;
		vita_timing = 1;
	}
	return 0;
}

// clock() -> seconds that measuring one call takes
static int cost(lua_State *L)
{
	lua_pushnumber(L, whole / 1e6);
	return 1;
}

extern "C" int luaopen_vita_times(lua_State *L)
{
	watched = lua_topointer(L, LUA_REGISTRYINDEX);
	ours = nullptr; // after a "restart" it is another Lua
	vita_timing = 0;
	static const luaL_Reg functions[] = {{"frame", frame}, {"hold", hold}, {"cost", cost}, {nullptr, nullptr}};
	lua_newtable(L);
	luaL_setfuncs(L, functions, 0);
	return 1;
}

// The functions in the table at the top of the stack are measured as the C++ of the game
static void measure(lua_State *L)
{
	lua_pushnil(L);
	while (lua_next(L, -2))
	{
		if (lua_iscfunction(L, -1) && lua_type(L, -2) == LUA_TSTRING && strncmp(lua_tostring(L, -2), "__", 2))
		{
			lua_pushvalue(L, -2);
			lua_pushlightuserdata(L, (void *) lua_tocfunction(L, -2));
			lua_pushcclosure(L, called<GAME>, 1);
			lua_settable(L, -5);
		}
		lua_pop(L, 1);
	}
}

extern "C" int luaopen_dgms_synth(lua_State *L);
extern "C" int luaopen_dgms_pictures(lua_State *L);

extern "C" int luaopen_vita_synth(lua_State *L)
{
	luaopen_dgms_synth(L); // one function
	luaL_getmetatable(L, "dgms.synth");
	measure(L);
	lua_pop(L, 1);
	lua_pushlightuserdata(L, (void *) lua_tocfunction(L, -1));
	lua_pushcclosure(L, called<GAME>, 1);
	return 1;
}

extern "C" int luaopen_vita_pictures(lua_State *L)
{
	luaopen_dgms_pictures(L);
	measure(L);
	luaL_getmetatable(L, "dgms.pictures");
	measure(L);
	lua_pop(L, 1);
	return 1;
}

extern "C" int luaopen_dgms_draw(lua_State *L);
extern "C" int luaopen_vita_draw(lua_State *L)
{
	luaopen_dgms_draw(L);
	measure(L);
	return 1;
}
