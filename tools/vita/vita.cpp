#include <string.h>
#include <malloc.h>
#include <lua.hpp>
#include <psp2/io/stat.h>
#include <unistd.h>
#include <psp2/kernel/sysmem.h>
#include <psp2/appmgr.h>
#include <psp2/power.h>
#include <SDL.h>
#ifdef VITA_VGX
#include <vgx.h>
#else
#include <vitaGL.h>
#endif

// The heap is set in love.cpp. LÖVE's Lua code nests deeper than the 256 KB stack a Vita program gets.
extern "C" unsigned int sceUserMainThreadStackSize = 2 * 1024 * 1024;

#ifndef VITA_VGX
// Functions of OpenGL ES 2 that vitaGL does not have. LÖVE calls some of them without asking first.
static void precision(GLenum, GLenum, GLint *range, GLint *bits)
{
	range[0] = range[1] = 127; // floats of 32 bits, also in pixel shaders
	*bits = 23;
}
static void nothing() {} // what LÖVE would read has been set to 0 by it before

void *vita_getProcAddress(const char *name)
{
	static const char *const without[] = {"glBlendColor", "glDetachShader", "glGetRenderbufferParameteriv", "glGetTexParameterfv",
		"glGetTexParameteriv", "glGetUniformfv", "glGetUniformiv", "glSampleCoverage", "glValidateProgram"};
	if (!strcmp(name, "glGetShaderPrecisionFormat"))
		return (void *) precision;
	for (const char *n : without)
		if (!strcmp(name, n))
			return (void *) nothing;
	return nullptr;
}

#endif

// Without this the console runs an app at 333 MHz (graphics 111), to save power. These are the usual highest values for homebrew.
struct Clocks { int arm, bus, gpu, xbar; };
static const Clocks FULL = {444, 222, 222, 166};
static Clocks usual; // what the console chose

static void setClocks(const Clocks &c)
{
	if (scePowerGetArmClockFrequency() != c.arm)
		scePowerSetArmClockFrequency(c.arm);
	if (scePowerGetBusClockFrequency() != c.bus)
		scePowerSetBusClockFrequency(c.bus);
	if (scePowerGetGpuClockFrequency() != c.gpu)
		scePowerSetGpuClockFrequency(c.gpu);
	if (scePowerGetGpuXbarClockFrequency() != c.xbar)
		scePowerSetGpuXbarClockFrequency(c.xbar);
}

// The folder of the app, where its files are read. While app0: is mounted the console refuses to write there, also under its name on the card,
// so src/engine.lua could not replace the program. VitaShell and Adrenaline give it back the same way. Once, before anything is open.
const char *vita_folder()
{
	static const char *folder = nullptr;
	if (!folder)
	{
		SceIoStat info;
		folder = "app0:/";
		if (sceIoGetstat("ux0:app/DGWD00001/game.love", &info) >= 0 && sceAppMgrUmount("app0:") >= 0)
			folder = "ux0:app/DGWD00001/";
	}
	return folder;
}

// First of all in the program
void vita_clocks()
{
	chdir(vita_folder()); // LÖVE looks for game.love in the working directory
	usual = {scePowerGetArmClockFrequency(), scePowerGetBusClockFrequency(), scePowerGetGpuClockFrequency(), scePowerGetGpuXbarClockFrequency()};
	setClocks(FULL);
}

// require("vita.power").clocks(full): the highest clocks, or those the console chose for this app
static int clocks(lua_State *L)
{
	if (lua_toboolean(L, 1))
		setClocks(FULL);
	else if (usual.arm > 0 && usual.bus > 0 && usual.gpu > 0 && usual.xbar > 0)
		setClocks(usual);
	return 0;
}

// battery() -> percent, mAh left, whether it is charging, MHz of the processor and of the graphics chip
static int battery(lua_State *L)
{
	lua_pushinteger(L, scePowerGetBatteryLifePercent());
	lua_pushinteger(L, scePowerGetBatteryRemainCapacity());
	lua_pushboolean(L, scePowerIsBatteryCharging());
	lua_pushinteger(L, scePowerGetArmClockFrequency());
	lua_pushinteger(L, scePowerGetGpuClockFrequency());
	return 5;
}

void vita_shaderCount(int &built, int &others); // shaders.cpp, vgx/compiled.cpp

// shaderCount() -> how many come compiled with the engine, how many others were asked for
static int shaderCount(lua_State *L)
{
	int built, others;
	vita_shaderCount(built, others);
	lua_pushinteger(L, built);
	lua_pushinteger(L, others);
	return 2;
}

extern "C" int luaopen_vita_power(lua_State *L)
{
	lua_newtable(L);
	lua_pushcfunction(L, clocks);
	lua_setfield(L, -2, "clocks");
	lua_pushcfunction(L, battery);
	lua_setfield(L, -2, "battery");
#if defined(OWN_SHADERS) || defined(VITA_VGX)
	lua_pushliteral(L, "vcg");
#else
	lua_pushliteral(L, "libshacccg");
#endif
	lua_setfield(L, -2, "shaders"); // what compiles them
	lua_pushcfunction(L, shaderCount);
	lua_setfield(L, -2, "shaderCount");
#ifndef VITA_VGX
	lua_pushboolean(L, 1);
	lua_setfield(L, -2, "mipmaps"); // of compressed textures: gl.patch makes them safe, see src/bc1.lua
#endif
	return 1;
}

#ifdef VITA_VGX
bool vita_canDraw() { return true; } // VitaGX has its own compiler
#elif defined(OWN_SHADERS)
extern "C" void vglSetShaderCachePath(const char *path);
bool vita_canDraw()
{
	vglSetShaderCachePath("ux0:data/shader_cache/DGWD00001-vcg"); // those that Sony's compiler made stay apart
	return true;
}
#else
bool vita_canDraw()
{
	SceIoStat info;
	if (sceIoGetstat("ur0:/data/libshacccg.suprx", &info) >= 0 || sceIoGetstat("ur0:/data/external/libshacccg.suprx", &info) >= 0)
		return true;
	SDL_ShowSimpleMessageBox(SDL_MESSAGEBOX_ERROR, "libshacccg.suprx",
		"This app needs the shader compiler of the console at ur0:/data/libshacccg.suprx.", nullptr);
	return false;
}
#endif

// LuaJIT frees its memory for compiled code with the function for ordinary memory. The 16 MB an app may have for code would stay counted as
// used, and after some rounds of throwing old code away the compiler would be off. (-Wl,--wrap in CMakeLists.txt puts these in between.)
extern "C" SceUID __real_sceKernelAllocMemBlockForVM(const char *name, SceSize size);
extern "C" int __real_sceKernelFreeMemBlock(SceUID uid);
extern "C" int sceKernelFreeMemBlockForVM(SceUID uid); // the headers of VitaSDK 2026.08 do not name it yet, its library has it
static SceUID codeBlocks[16]; // of 1 MB at least; only the main thread compiles

extern "C" SceUID __wrap_sceKernelAllocMemBlockForVM(const char *name, SceSize size)
{
	SceUID uid = __real_sceKernelAllocMemBlockForVM(name, size);
	for (SceUID &block : codeBlocks)
		if (uid > 0 && !block)
		{
			block = uid;
			break;
		}
	return uid;
}

extern "C" int __wrap_sceKernelFreeMemBlock(SceUID uid)
{
	for (SceUID &block : codeBlocks)
		if (uid > 0 && block == uid)
		{
			block = 0;
			return sceKernelFreeMemBlockForVM(uid);
		}
	return __real_sceKernelFreeMemBlock(uid);
}

// The memory for code is writable or executable as a whole. LuaJIT asks for writable again when it needs a further area while it writes, which
// Vita3K refuses (probably the console too), and LuaJIT takes that for a failure that ends the app.
extern "C" int __real_sceKernelOpenVMDomain(void);
extern "C" int __real_sceKernelCloseVMDomain(void);
static bool writable = false;

extern "C" int __wrap_sceKernelOpenVMDomain(void)
{
	int result = writable ? 0 : __real_sceKernelOpenVMDomain();
	writable = writable || result >= 0;
	return result;
}

extern "C" int __wrap_sceKernelCloseVMDomain(void)
{
	int result = writable ? __real_sceKernelCloseVMDomain() : 0;
	writable = writable && result < 0;
	return result;
}

// The FreeType of VitaSDK's package was built when a jmp_buf had 92 bytes. Today's setjmp writes 104, over the limits FreeType then checks the
// tables of a font against: it refused all of them, and only fonts that name their letters had any (no "★" in signs.ttf). This one fits into 92,
// for whatever uses it here. What it leaves out, s29 to s31, matters only after a longjmp, which FreeType makes when a font is broken.
__asm__(R"(
	.text
	.syntax unified
	.arm
	.align 2
	.fpu neon
	.global __wrap_setjmp
	.type __wrap_setjmp, %function
__wrap_setjmp:
	mov ip, sp
	stmia r0!, {r4-r11, ip, lr}
	vstmia r0!, {d8-d13}
	vstr s28, [r0]
	mov r0, #0
	bx lr
	.global __wrap_longjmp
	.type __wrap_longjmp, %function
__wrap_longjmp:
	ldmia r0!, {r4-r11, ip, lr}
	mov sp, ip
	vldmia r0!, {d8-d13}
	vldr s28, [r0]
	movs r0, r1
	moveq r0, #1
	bx lr
	.thumb
)");

// require("vita.memory")() -> bytes: heap in use, heap taken so far, then free of main memory, of video memory, of the part with whole pages,
// then free and size of vitaGL's own share (VitaGX: of what is free in all and what it has) of video memory and of main memory (0 without a picture); then MHz of the processor and of the graphics chip
static int memory(lua_State *L)
{
	struct mallinfo heap = mallinfo();
	SceKernelFreeMemorySizeInfo left = {sizeof(left)};
	sceKernelGetFreeMemorySize(&left);
#ifdef VITA_VGX
	vgxMemStats video, ram; // it takes more from the system when it needs it
	vgxGetMemStats(VGX_MEM_VRAM, &video);
	vgxGetMemStats(VGX_MEM_RAM, &ram);
	const double pictures[] = {(double) left.size_cdram + video.reserved - video.used, (double) left.size_cdram + video.reserved,
		(double) left.size_user + ram.reserved - ram.used, (double) left.size_user + ram.reserved};
#else
	const double pictures[] = {(double) vglMemFree(VGL_MEM_VRAM), (double) vglMemTotal(VGL_MEM_VRAM), (double) vglMemFree(VGL_MEM_RAM),
		(double) vglMemTotal(VGL_MEM_RAM)};
#endif
	const double all[] = {(double) heap.uordblks, (double) heap.arena, (double) left.size_user, (double) left.size_cdram, (double) left.size_phycont,
		pictures[0], pictures[1], pictures[2], pictures[3],
		(double) scePowerGetArmClockFrequency(), (double) scePowerGetGpuClockFrequency()};
	for (double n : all)
		lua_pushnumber(L, n);
	return sizeof(all) / sizeof(all[0]);
}

extern "C" int luaopen_vita_memory(lua_State *L)
{
	lua_pushcfunction(L, memory);
	return 1;
}

// vita.app.exec("app0:other.bin"): that program of the app goes on instead of this one. Comes back only with what went wrong.
static int exec(lua_State *L)
{
	lua_pushinteger(L, sceAppMgrLoadExec(luaL_checkstring(L, 1), nullptr, nullptr));
	return 1;
}

// require("vita.app").id: which program this is, by engine.sh. src/engine.lua compares it with what a version of the game wants.
extern "C" int luaopen_vita_app(lua_State *L)
{
	lua_newtable(L);
	lua_pushstring(L, ENGINE_ID);
	lua_setfield(L, -2, "id");
	lua_pushcfunction(L, exec);
	lua_setfield(L, -2, "exec");
	return 1;
}
