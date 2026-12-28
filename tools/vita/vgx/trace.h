// What the graphics chip was given last, for faults that only the console has: ux0:data/love2d/dwds-engine/vitagx.txt, anew at every start.
// Written at once: errors, frames the chip does not finish (with all that was drawn in them), and now and then that all is well.
#pragma once
#include <stdint.h>

namespace love
{
namespace graphics
{
namespace vgx
{

struct Trace
{
	const char *volatile doing = "nothing yet"; // what the main thread is in, for the thread that watches it
	void start(); // starts that thread; from the main thread
	void line(const char *format, ...); // to the file
	// Notes for the frame that is being made
	void scene(int w, int h, const void *target, int error);
	void draw(const void *shader, bool clip, uint32_t primitive, int count, bool index, const void *vertices, const void *texture, int w, int h,
		uint32_t format, int error);
	void frame(uint32_t ending, uint32_t beginning); // us that both took; after vgxFrameBegin
};

extern Trace trace;

struct Doing
{
	const char *before;
	Doing(const char *what) : before(trace.doing) { trace.doing = what; }
	~Doing() { trace.doing = before; }
};

} // vgx
} // graphics
} // love
