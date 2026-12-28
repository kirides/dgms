#include "trace.h"
#include <psp2/io/fcntl.h>
#include <psp2/kernel/processmgr.h>
#include <psp2/kernel/threadmgr.h>
#include <psp2/power.h>
#include <stdarg.h>
#include <stdio.h>
#include <string.h>

namespace love
{
namespace graphics
{
namespace vgx
{

Trace trace;

struct Note
{
	const void *shader, *vertices, *texture;
	uint32_t format;
	int count, error;
	uint16_t w, h;
	int8_t kind; // -1: a scene begins, else the primitive
	bool index, clip;
};
static const int FRAMES = 4, MOST = 600, LINES = 1500;
static const char FILE_NAME[] = "ux0:data/love2d/dwds-engine/vitagx.txt";
static Note notes[FRAMES][MOST];
static int counts[FRAMES], current, written;
static volatile uint32_t frames;
static uint32_t stuck, slowest;
static SceUID mainThread;

void Trace::line(const char *format, ...)
{
	if (written > LINES)
		return;
	SceUID f = sceIoOpen(FILE_NAME, SCE_O_WRONLY | SCE_O_CREAT | (written++ ? SCE_O_APPEND : SCE_O_TRUNC), 0777);
	if (f < 0)
		return;
	char text[400];
	int at = snprintf(text, sizeof(text), "%8.3f frame %u: ", sceKernelGetProcessTimeWide() / 1e6, (unsigned) frames);
	va_list args;
	va_start(args, format);
	vsnprintf(text + at, sizeof(text) - at - 1, format, args);
	va_end(args);
	strcat(text, "\n");
	sceIoWrite(f, text, strlen(text));
	sceIoClose(f);
}

static Note *add()
{
	int &n = counts[current];
	return n < MOST ? &notes[current][n++] : nullptr;
}

void Trace::scene(int w, int h, const void *target, int error)
{
	Note *n = add();
	if (n)
	{
		memset(n, 0, sizeof(*n));
		n->kind = -1;
		n->w = w;
		n->h = h;
		n->texture = target;
		n->error = error;
	}
	if (error < 0)
		line("a scene of %d x %d did not begin: %08x", w, h, error);
}

void Trace::draw(const void *shader, bool clip, uint32_t primitive, int count, bool index, const void *vertices, const void *texture, int w, int h,
	uint32_t format, int error)
{
	Note *n = add();
	if (n)
	{
		n->shader = shader;
		n->clip = clip;
		n->kind = (int8_t) (primitive >> 26);
		n->count = count;
		n->index = index;
		n->vertices = vertices;
		n->texture = texture;
		n->w = w;
		n->h = h;
		n->format = format;
		n->error = error;
	}
	if (error < 0)
		line("a draw failed: %08x", error);
}

static void dump(int f)
{
	static char text[MOST * 160];
	int at = 0;
	for (int i = 0; i < counts[f]; i++)
	{
		const Note &n = notes[f][i];
		if (n.kind < 0)
			at += snprintf(text + at, 160, "  scene %d x %d, target %p, %x\n", n.w, n.h, n.texture, n.error);
		else
			at += snprintf(text + at, 160, "    shader %p%s, primitive %d, %d %s from %p, picture %p %d x %d %08x, %x\n", n.shader, n.clip ? " clipped" : "",
				n.kind, n.count, n.index ? "indices" : "vertices", n.vertices, n.texture, n.w, n.h, (unsigned) n.format, n.error);
	}
	SceUID file = sceIoOpen(FILE_NAME, SCE_O_WRONLY | SCE_O_CREAT | SCE_O_APPEND, 0777);
	if (file < 0)
		return;
	sceIoWrite(file, text, at);
	sceIoClose(file);
}

// Some faults leave the main thread in a call that never returns
static int watch(SceSize, void *)
{
	uint32_t seen = 0;
	int still = 0;
	for (;;)
	{
		sceKernelDelayThread(1000000);
		if (frames != seen)
		{
			if (still >= 4)
				trace.line("it goes on");
			seen = frames;
			still = 0;
			continue;
		}
		if (++still != 4 && still != 15 && still != 60)
			continue;
		SceKernelThreadInfo info;
		memset(&info, 0, sizeof(info));
		info.size = sizeof(info);
		int error = sceKernelGetThreadInfo(mainThread, &info);
		trace.line("NO NEW FRAME FOR %d s. The main thread is in: %s; status %x, waits for %x, id %x (%x). Drawn, the oldest first:", still, trace.doing,
			info.status, info.waitType, info.waitId, error);
		if (still == 4)
			for (int i = 1; i <= FRAMES; i++)
			{
				trace.line("%d frames before:", FRAMES - i);
				dump((current + i) % FRAMES);
			}
	}
	return 0;
}

void Trace::start()
{
	mainThread = sceKernelGetThreadId();
	SceUID t = sceKernelCreateThread("watch", watch, 64, 16 * 1024, 0, 0, nullptr);
	if (t >= 0)
		sceKernelStartThread(t, 0, nullptr);
	doing = "Lua or LÖVE";
}

void Trace::frame(uint32_t ending, uint32_t beginning)
{
	frames++;
	uint32_t took = ending + beginning;
	slowest = took > slowest ? took : slowest;
	if (took > 1000000)
	{
		stuck++;
		if (stuck <= 3)
		{
			line("THE CHIP DOES NOT ANSWER: ending the frame took %u ms, waiting for the last but one %u ms. What was drawn, the oldest first:",
				(unsigned) ending / 1000, (unsigned) beginning / 1000);
			for (int i = 1; i <= FRAMES; i++)
			{
				line("%d frames before:", FRAMES - i);
				dump((current + i) % FRAMES);
			}
		}
		else if (stuck % 20 == 0)
			line("it still does not answer (%u times)", (unsigned) stuck);
	}
	if (frames <= 3 || frames == 10 || frames == 60 || frames % 300 == 0)
	{
		line("alive; slowest wait %u ms, %d scenes and draws, chip at %d MHz", (unsigned) slowest / 1000, counts[current], scePowerGetGpuClockFrequency());
		slowest = 0;
	}
	current = (current + 1) % FRAMES;
	counts[current] = 0;
}

} // vgx
} // graphics
} // love
