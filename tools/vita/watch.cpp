// For faults that only the console has: a thread that writes to ux0:data/love2d/dwds-engine/freeze.txt when no picture comes any more.
//   local watch = require("vita.watch")   watch.note("text")   a step, written at once with the time
// Addresses are those of the ELF ($WORK/build/love) moved by "program at"; with -f -C -e of arm-vita-eabi-addr2line they get names.
#include <stdarg.h>
#include <stdio.h>
#include <string.h>
#include <lua.hpp>
#include <psp2/io/fcntl.h>
#include <psp2/kernel/libkernel.h>
#include <psp2/kernel/modulemgr.h>
#include <psp2/kernel/processmgr.h>
#include <psp2/kernel/threadmgr.h>
#include "watch.h"

volatile uint32_t vita_pictures = 0;
const void *volatile vita_calls[VITA_CALLS];
volatile uint32_t vita_callCount = 0;
volatile uint32_t vita_stackMark = 0;
extern "C" volatile uint32_t vita_glLast;
extern "C" void *vita_glTargets[];

namespace
{

const char FILE_NAME[] = "ux0:data/love2d/dwds-engine/freeze.txt";
const int MOST = 8;
SceUID mainThread = -1, others[MOST];
volatile int otherCount = 0;
bool begun = false;
uint32_t from, to; // the code of the program

void put(const char *text, size_t n)
{
	SceUID f = sceIoOpen(FILE_NAME, SCE_O_WRONLY | SCE_O_CREAT | (begun ? SCE_O_APPEND : SCE_O_TRUNC), 0777);
	if (f < 0)
		return;
	begun = true;
	sceIoWrite(f, text, n);
	sceIoClose(f);
}

void line(const char *format, ...)
{
	char text[512];
	int at = snprintf(text, sizeof(text), "%9.3f picture %u: ", sceKernelGetProcessTimeWide() / 1e6, (unsigned) vita_pictures);
	va_list args;
	va_start(args, format);
	vsnprintf(text + at, sizeof(text) - at - 1, format, args);
	va_end(args);
	strcat(text, "\n");
	put(text, strlen(text));
}

bool describe(SceUID thread, SceKernelThreadInfo &info)
{
	memset(&info, 0, sizeof(info));
	info.size = sizeof(info);
	int error = sceKernelGetThreadInfo(thread, &info);
	line("thread %s (%x): status %x, waits for %x, id %x, priority %d, core %d, has run %llu us (%x)", info.name, thread, (unsigned) info.status,
		(unsigned) info.waitType, info.waitId, info.currentPriority, info.currentCpuId, (unsigned long long) info.runClocks, error);
	SceKernelCallFrame frames[32]; // the system may only allow this to developers
	SceUInt32 n = 0;
	memset(frames, 0, sizeof(frames));
	int answer = sceKernelBacktrace(thread, frames, sizeof(frames), &n, 0);
	line("  stack trace: %x, %u", answer, (unsigned) n);
	if (answer >= 0)
		for (uint32_t i = 0; i < n && i < 32; i++)
			line("    %08x", (unsigned) frames[i].pc);
	return error >= 0;
}

// All on the stack that may be an address of the program's code, from below what is in use up to its end
void stack(uint32_t begin, uint32_t end)
{
	static char text[16384];
	int at = snprintf(text, sizeof(text), "  on the stack from %08x to %08x (the last call was at %08x):", (unsigned) begin, (unsigned) end,
		(unsigned) vita_stackMark);
	int n = 0;
	for (uint32_t p = begin & ~3u; p < end && at < (int) sizeof(text) - 40; p += 4)
	{
		uint32_t v = *(volatile uint32_t *) p;
		if (v >= from && v < to)
			at += snprintf(text + at, 40, "%s%x:%08x", n++ % 8 ? " " : "\n    ", (unsigned) (p - begin), (unsigned) v);
	}
	text[at++] = '\n';
	put(text, at);
}

int watch(SceSize, void *)
{
	uint32_t seen = 0;
	int still = 0;
	for (;;)
	{
		sceKernelDelayThread(1000000);
		if (vita_pictures != seen)
		{
			if (still >= 5)
				line("it goes on after %d s", still);
			seen = vita_pictures;
			still = 0;
			continue;
		}
		if (++still != 5 && still != 8 && still != 20 && still != 60)
			continue;
		line("NO NEW PICTURE FOR %d s. Program at %08x to %08x, function of OpenGL %d at %p, %u calls of LÖVE, the last ones:", still, (unsigned) from,
			(unsigned) to, (int) vita_glLast, vita_glLast < 1024 ? vita_glTargets[vita_glLast] : nullptr, (unsigned) vita_callCount);
		for (uint32_t i = VITA_CALLS; i > 0; i--)
			line("  %p", vita_calls[(vita_callCount - i) % VITA_CALLS]);
		SceKernelThreadInfo info;
		if (describe(mainThread, info) && still != 60)
		{
			uint32_t low = (uint32_t) info.stack, high = low + info.stackSize, mark = vita_stackMark;
			if (mark > low && mark < high)
			{
				uint32_t begin = mark - low > 6144 ? mark - 6144 : low;
				stack(begin, high - begin > 24576 ? begin + 24576 : high);
			}
		}
		for (int i = 0; i < otherCount; i++)
			describe(others[i], info);
	}
	return 0;
}

int note(lua_State *L)
{
	line("%s", luaL_checkstring(L, 1));
	return 0;
}

} // namespace

void vita_watchThis()
{
	int i = __atomic_fetch_add(&otherCount, 1, __ATOMIC_SEQ_CST);
	if (i < MOST)
		others[i] = sceKernelGetThreadId();
	else
		__atomic_fetch_sub(&otherCount, 1, __ATOMIC_SEQ_CST);
}

extern "C" int luaopen_vita_watch(lua_State *L)
{
	if (mainThread < 0)
	{
		mainThread = sceKernelGetThreadId();
		SceKernelModuleInfo info;
		memset(&info, 0, sizeof(info));
		info.size = sizeof(info);
		SceUID module = sceKernelGetModuleIdByAddr((void *) &luaopen_vita_watch);
		if (module >= 0 && sceKernelGetModuleInfo(module, &info) >= 0)
		{
			from = (uint32_t) info.segments[0].vaddr;
			to = from + info.segments[0].memsz;
		}
		line("program at %08x to %08x, luaopen_vita_watch at %p", (unsigned) from, (unsigned) to, (void *) &luaopen_vita_watch);
		SceUID t = sceKernelCreateThread("watch", watch, 64, 32 * 1024, 0, 0, nullptr); // before everything else
		if (t >= 0)
			sceKernelStartThread(t, 0, nullptr);
	}
	lua_newtable(L);
	lua_pushcfunction(L, note);
	lua_setfield(L, -2, "note");
	return 1;
}
