// The PS Vita: how the program starts and ends there, what it draws with, and the modules vita.* that the game asks for (as tools/vita/vita.cpp has them for
// LOVE). Nothing here touches the app with LOVE: this one has an id and a folder of its own.
#include "vita/vita.h"
#include "love/api.h"
#include <SDL3/SDL.h>
#include <malloc.h>
#include <psp2/appmgr.h>
#include <psp2/io/fcntl.h>
#include <psp2/io/stat.h>
#include <psp2/kernel/processmgr.h>
#include <psp2/kernel/sysmem.h>
#include <psp2/power.h>
#include <psp2/sysmodule.h>
#include <unistd.h>
#ifdef DGMS_GXM
#include <vgx.h>
#else
#include <vitaGL.h>
#endif

// Lua nests deeper than the 256 KB of stack that a program gets
extern "C" unsigned int sceUserMainThreadStackSize = 2 * 1024 * 1024;
extern "C" int _newlib_heap_size_user = 200 * 1024 * 1024;
extern "C" unsigned int sceLibcHeapSize = 32 * 1024 * 1024;
extern "C" void __sinit(struct _reent *);           // of the C library
extern "C" int luaopen_vita_keyboard(lua_State *L); // tools/vita/keyboard.cpp
void vita_shaderCount(int &built, int &others);     // tools/vita/shaders.cpp, tools/vita/vgx/compiled.cpp
void vita_watchThis() {}                            // tools/vita/watch.cpp looks after the threads of LOVE's version

namespace dgms::vita {
namespace {
const char HOME[] = "ux0:data/dgms-native";

// The console runs an app at 333 MHz (graphics 111) to save power. These are the usual highest values for homebrew
struct Clocks {
	int arm, bus, gpu, xbar;
};
const Clocks FULL = {444, 222, 222, 166};
Clocks usual; // what the console chose
void set(const Clocks &c)
{
	if (scePowerGetArmClockFrequency() != c.arm) scePowerSetArmClockFrequency(c.arm);
	if (scePowerGetBusClockFrequency() != c.bus) scePowerSetBusClockFrequency(c.bus);
	if (scePowerGetGpuClockFrequency() != c.gpu) scePowerSetGpuClockFrequency(c.gpu);
	if (scePowerGetGpuXbarClockFrequency() != c.xbar) scePowerSetGpuXbarClockFrequency(c.xbar);
}
int clocks(lua_State *L) // full: the highest ones, or those the console chose
{
	if (lua_toboolean(L, 1)) set(FULL);
	else if (usual.arm > 0 && usual.bus > 0 && usual.gpu > 0 && usual.xbar > 0) set(usual);
	return 0;
}
int battery(lua_State *L) // percent, mAh left, charging, MHz of the processor and of the graphics chip
{
	lua_pushinteger(L, scePowerGetBatteryLifePercent());
	lua_pushinteger(L, scePowerGetBatteryRemainCapacity());
	lua_pushboolean(L, scePowerIsBatteryCharging());
	lua_pushinteger(L, scePowerGetArmClockFrequency());
	lua_pushinteger(L, scePowerGetGpuClockFrequency());
	return 5;
}
int shaderCount(lua_State *L) // how many come compiled with the program, how many others were asked for
{
	int built, others;
	vita_shaderCount(built, others);
	return lua_pushinteger(L, built), lua_pushinteger(L, others), 2;
}
int power(lua_State *L)
{
	static const luaL_Reg all[] = {{"clocks", clocks}, {"battery", battery}, {"shaderCount", shaderCount}, {nullptr, nullptr}};
	lua_newtable(L);
	for (const luaL_Reg *f = all; f->name; f++) lua_pushcfunction(L, f->func), lua_setfield(L, -2, f->name);
	lua_pushliteral(L, "vcg");
	lua_setfield(L, -2, "shaders");
	lua_pushboolean(L, 1);
	return lua_setfield(L, -2, "mipmaps"), 1; // of compressed textures: tools/vita/gl.patch makes them safe
}
// bytes: heap in use and taken so far; free of main memory, of video memory, of that with whole pages; free and size of vitaGL's share of video and
// of main memory (VitaGX: of what is free in all and what it has); then MHz of the processor and of the graphics chip
int memory(lua_State *L)
{
	struct mallinfo heap = mallinfo();
	SceKernelFreeMemorySizeInfo left = {};
	left.size = sizeof left;
	sceKernelGetFreeMemorySize(&left);
#ifdef DGMS_GXM
	vgxMemStats video, ram; // it takes more from the system when it needs it
	vgxGetMemStats(VGX_MEM_VRAM, &video);
	vgxGetMemStats(VGX_MEM_RAM, &ram);
	const size_t shares[] = {left.size_cdram + video.reserved - video.used, left.size_cdram + video.reserved, left.size_user + ram.reserved - ram.used, left.size_user + ram.reserved};
#else
	const size_t shares[] = {vglMemFree(VGL_MEM_VRAM), vglMemTotal(VGL_MEM_VRAM), vglMemFree(VGL_MEM_RAM), vglMemTotal(VGL_MEM_RAM)};
#endif
	const double all[] = {double(heap.uordblks), double(heap.arena), double(left.size_user), double(left.size_cdram), double(left.size_phycont),
		double(shares[0]), double(shares[1]), double(shares[2]), double(shares[3]),
		double(scePowerGetArmClockFrequency()), double(scePowerGetGpuClockFrequency())};
	for (double n : all) lua_pushnumber(L, n);
	return int(std::size(all));
}
int openMemory(lua_State *L) { return lua_pushcfunction(L, memory), 1; }
} // namespace

std::vector<char *> words()
{
	usual = {scePowerGetArmClockFrequency(), scePowerGetBusClockFrequency(), scePowerGetGpuClockFrequency(), scePowerGetGpuXbarClockFrequency()};
	set(FULL);
	sceIoMkdir("ux0:data", 0777);
	sceIoMkdir(HOME, 0777);
	const std::string home = HOME;
	const std::string log = home + "/log.txt";
	sceIoRemove(log.c_str());
	__sinit(_REENT); // until the first use, stdout and stderr are only stand-ins that do not keep what follows
	freopen(log.c_str(), "a", stderr);
	freopen(log.c_str(), "a", stdout);
	stdout->_file = stderr->_file; // both into one file, without dup2(), which is not there
	setvbuf(stderr, nullptr, _IONBF, 0); // what was said last must be there after a crash
	setvbuf(stdout, nullptr, _IOLBF, 1024);
	SDL_SetHint(SDL_HINT_VITA_ENABLE_BACK_TOUCH, "0");
	static std::vector<std::string> kept = {"dgms", "--gles", "--game-folder=app0:game", "--save-folder=" + home + "/save"};
	if (FILE *f = fopen((home + "/args.txt").c_str(), "r")) {
		char line[1024];
		while (fgets(line, sizeof line, f)) {
			line[strcspn(line, "\r\n")] = 0;
			char *value = *line == '-' ? nullptr : strchr(line, '=');
			if (value) { // NAME=VALUE for the environment
				*value++ = 0;
				setenv(line, value, 1);
				SDL_SetHint(line, value);
			} else if (*line) kept.push_back(line);
		}
		fclose(f);
	}
	std::vector<char *> all;
	for (auto &s : kept) all.push_back(s.data());
	return all;
}

std::unique_ptr<rhi::Device> openGraphics(std::string &error)
{
	sceSysmoduleLoadModule(SCE_SYSMODULE_IME); // the keyboard of the system is drawn over the picture when it is shown
	rhi::Window win;
	win.w = 960;
	win.h = 544;
#ifdef DGMS_GXM
	return rhi::open(rhi::Api::gxm, win, error);
#else
	vglSetShaderCachePath("ux0:data/dgms-native/shaders");
	vglInitExtended(0, 960, 544, 12 * 1024 * 1024, SCE_GXM_MULTISAMPLE_NONE);
	win.load = [](const char *name) { return vglGetProcAddress(name); };
	win.swap = [](void *) { vglSwapBuffers(GL_TRUE); };
	return rhi::open(rhi::Api::gles, win, error);
#endif
}
void sync(int interval)
{
#ifdef DGMS_GXM
	vgxSetVsync(interval != 0);
#else
	vglWaitVblankStart(interval != 0);
#endif
}

void openModules(lua_State *L)
{
	lua_getglobal(L, "package");
	lua_getfield(L, -1, "preload");
	static const luaL_Reg all[] = {{"vita.power", power}, {"vita.memory", openMemory}, {"vita.keyboard", luaopen_vita_keyboard}, {nullptr, nullptr}};
	for (const luaL_Reg *f = all; f->name; f++) lua_pushcfunction(L, f->func), lua_setfield(L, -2, f->name);
	lua_pop(L, 2);
	if (luaL_dostring(L, "jit.opt.start('maxtrace=2000', 'maxrecord=8000')")) lua_pop(L, 1);
	// the putchar() that LuaJIT ends its lines with does not reach the log here
	if (luaL_dostring(L, "function print(...) local t = { ... } for i = 1, select('#', ...) do t[i] = tostring(t[i]) end io.write(table.concat(t, '\\t'), '\\n') end")) lua_pop(L, 1);
}

void end(bool again)
{
	fflush(stderr);
	if (again) sceAppMgrLoadExec("app0:eboot.bin", nullptr, nullptr);
	sceKernelExitProcess(0);
	for (;;) {}
}
} // namespace dgms::vita

// LuaJIT frees its memory for compiled code with the function for ordinary memory. The 16 MB an app may have for code would stay counted as used, and
// after some rounds of throwing old code away the compiler would be off. (-Wl,--wrap in vita/app.cmake puts these in between.)
extern "C" {
SceUID __real_sceKernelAllocMemBlockForVM(const char *name, SceSize size);
int __real_sceKernelFreeMemBlock(SceUID uid);
int sceKernelFreeMemBlockForVM(SceUID uid); // the headers of VitaSDK 2026.08 do not name it yet, its library has it
static SceUID codeBlocks[16]; // of 1 MB at least; only the main thread compiles
SceUID __wrap_sceKernelAllocMemBlockForVM(const char *name, SceSize size)
{
	SceUID uid = __real_sceKernelAllocMemBlockForVM(name, size);
	for (SceUID &b : codeBlocks)
		if (uid > 0 && !b) {
			b = uid;
			break;
		}
	return uid;
}
int __wrap_sceKernelFreeMemBlock(SceUID uid)
{
	for (SceUID &b : codeBlocks)
		if (uid > 0 && b == uid) {
			b = 0;
			return sceKernelFreeMemBlockForVM(uid);
		}
	return __real_sceKernelFreeMemBlock(uid);
}

// That memory is writable or executable as a whole. LuaJIT asks for writable again when it needs a further area while it writes, which Vita3K refuses
// (probably the console too), and takes that for a failure that ends the app.
int __real_sceKernelOpenVMDomain(void);
int __real_sceKernelCloseVMDomain(void);
static bool writable = false;
int __wrap_sceKernelOpenVMDomain(void)
{
	int result = writable ? 0 : __real_sceKernelOpenVMDomain();
	writable = writable || result >= 0;
	return result;
}
int __wrap_sceKernelCloseVMDomain(void)
{
	int result = writable ? __real_sceKernelCloseVMDomain() : 0;
	writable = writable && result < 0;
	return result;
}
}
