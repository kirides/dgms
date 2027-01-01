#include "device.h"
#include "trace.h"
#include "common/Exception.h"
#include <string.h>
#include <psp2/common_dialog.h>
#include <psp2/display.h>
#include <psp2/kernel/processmgr.h>

namespace love
{
namespace graphics
{
namespace vgx
{

Device device;

bool Device::start(SceGxmMultisampleMode msaa)
{
	if (running)
		return true;
	vgxInitParams p;
	vgxInitParamsDefault(&p);
	p.multisample = msaa;
	p.frameMemSize = 4096; // the vertices of LÖVE lie in its own StreamBuffers
	p.patcherBufferSize = p.patcherVertexUsseSize = p.patcherFragmentUsseSize = 256 * 1024;
	if (vgxInit(&p) < 0 || vgxFrameBegin() < 0)
		return false;
	vgxSetDepthTest(0, SCE_GXM_DEPTH_FUNC_ALWAYS);
	vgxSetDepthWrite(0);
	idleTarget.texture = newTexture(32, 32, SCE_GXM_TEXTURE_FORMAT_U8U8U8U8_ABGR, VGX_TEX_LINEAR);
	vgxRenderTargetCreateFromTexture(&idle, idleTarget.texture, 0);
	wanted = vgxGetScreen();
	return running = true;
}

void Device::stop()
{
	if (!running)
		return;
	running = false;
	vgxFrameEnd();
	vgxFinish();
	sceGxmDisplayQueueFinish();
	sceDisplaySetFrameBuf(nullptr, SCE_DISPLAY_SETBUF_NEXTFRAME); // vgxFini frees the picture that is on the screen
	sceDisplayWaitVblankStartMulti(2);
	vgxFini();
}

void Device::setTarget(Target *t, bool depth)
{
	if (t)
		prepare(t, depth);
	target = t;
	wanted = t ? t->vgx : vgxGetScreen();
	wantsDepth = t && depth;
}

// The chip has depths only while it draws a tile, and begins each scene with empty ones. Only for a target that is gone back to, like after sync(),
// they go through memory from then on: that takes time, and much of it with smooth edges.
bool Device::setDepthUse(SceGxmDepthStencilSurface *depths) const
{
	if (!loads && !stores)
		return false;
	sceGxmDepthStencilSurfaceSetForceLoadMode(depths, loads ? SCE_GXM_DEPTH_STENCIL_FORCE_LOAD_ENABLED : SCE_GXM_DEPTH_STENCIL_FORCE_LOAD_DISABLED);
	sceGxmDepthStencilSurfaceSetForceStoreMode(depths, stores ? SCE_GXM_DEPTH_STENCIL_FORCE_STORE_ENABLED : SCE_GXM_DEPTH_STENCIL_FORCE_STORE_DISABLED);
	return true;
}

bool Device::open(bool clear, uint32_t rgba, bool clearDepth, float depth)
{
	if (opened == wanted)
		return false;
	loads = stores = false;
	if (wantsDepth)
	{
		loads = target->keeps && !clearDepth;
		target->keeps = stores = target->keeps || !clearDepth;
	}
	vgxRenderTargetSetClear(wanted, clear ? VGX_CLEAR_COLOR : 0, rgba, clearDepth ? depth : 1.0f);
	int error = vgxFrameDrawOn(wanted);
	loads = stores = false;
	trace.scene(vgxRenderTargetGetWidth(wanted), vgxRenderTargetGetHeight(wanted), wanted, error);
	if (error < 0)
	{
		opened = nullptr;
		throw love::Exception("The graphics chip did not begin a scene.");
	}
	opened = wanted;
	return true;
}

void Device::present()
{
	Target *before = target;
	bool depth = wantsDepth;
	setTarget(nullptr);
	open();
	uint32_t start = sceKernelGetProcessTimeLow();
	vgxFrameEnd();
	uint32_t ended = sceKernelGetProcessTimeLow();
	opened = nullptr;
	vgxFrameBegin(); // waits for the last frame but one
	trace.frame(ended - start, sceKernelGetProcessTimeLow() - ended);
	now++;
	collect();
	setTarget(before, depth);
}

void Device::sync()
{
	vgxFrameDrawOn(idle); // ends the scene
	opened = idle;
	uint32_t start = sceKernelGetProcessTimeLow();
	vgxFinish();
	uint32_t took = sceKernelGetProcessTimeLow() - start;
	if (took > 1000000)
		trace.line("waiting for all took %u ms", (unsigned) took / 1000);
	now += 2;
	collect();
}

void Device::collect()
{
	size_t kept = 0;
	for (size_t i = 0; i < dropped.size(); i++)
	{
		Dropped &d = dropped[i];
		if (busy(d.used))
		{
			dropped[kept++] = d;
			continue;
		}
		vgxFree(d.memory);
		if (d.target)
			vgxRenderTargetDelete(d.target);
		if (d.texture)
		{
			vgxTextureFree(d.texture);
			delete d.texture;
		}
	}
	dropped.resize(kept);
}

void *Device::alloc(vgxMemType type, size_t size)
{
	void *p = vgxAlloc(type, size);
	if (!p && running)
	{
		sync();
		p = vgxAlloc(type, size);
	}
	if (!p)
		throw love::Exception("Out of graphics memory.");
	return p;
}

vgxTexture *Device::newTexture(int w, int h, SceGxmTextureFormat format, vgxTexLayout layout, int levels)
{
	vgxTexture *t = new vgxTexture;
	for (int i = 0; i < 2; i++)
	{
		if (vgxTextureInitMips(t, w, h, format, layout, VGX_MEM_VRAM, levels) >= 0 || vgxTextureInitMips(t, w, h, format, layout, VGX_MEM_RAM, levels) >= 0)
			return t;
		if (i == 0 && running)
			sync();
	}
	delete t;
	throw love::Exception("Out of graphics memory for a picture of %d x %d.", w, h);
}

void Device::prepare(Target *t, bool depth)
{
	if (depth && !t->depth && t->vgx)
	{
		drop(nullptr, t->vgx);
		t->vgx = nullptr;
	}
	t->depth |= depth;
	unsigned int flags = (t->depth ? VGX_TARGET_DEPTH : 0) | (t->msaa == 4 ? VGX_TARGET_MSAA_4X : t->msaa == 2 ? VGX_TARGET_MSAA_2X : 0);
	for (size_t i = targets.size(); i-- > 0;)
		if (targets[i] == t)
			targets.erase(targets.begin() + i);
	while (!t->vgx)
	{
		if (targets.size() < MOST && vgxRenderTargetCreateFromTexture(&t->vgx, t->texture, flags) >= 0)
			break;
		t->vgx = nullptr;
		if (targets.empty())
			throw love::Exception("The graphics chip has no target for a picture of %d x %d.", t->texture->width, t->texture->height);
		// Its picture stays in the texture
		Target *oldest = targets.front();
		if (busy(oldest->used) || opened == oldest->vgx || wanted == oldest->vgx)
		{
			setTarget(nullptr); // the one that is prepared follows
			sync();
		}
		vgxRenderTargetDelete(oldest->vgx);
		oldest->vgx = nullptr;
		targets.erase(targets.begin());
	}
	targets.push_back(t);
	t->used = now;
}

void Device::drop(Target &t)
{
	for (size_t i = targets.size(); i-- > 0;)
		if (targets[i] == &t)
			targets.erase(targets.begin() + i);
	if (target == &t)
		setTarget(nullptr);
	drop(t.texture, t.vgx);
}

} // vgx
} // graphics
} // love

// SDL is built for vitaGL. These are the functions of vitaGL that it calls, so its window, and with it LÖVE's Window.cpp, work as they are.
using love::graphics::vgx::device;

static const unsigned char *getString(unsigned int) { return (const unsigned char *) "OpenGL ES 2.0"; } // Window.cpp asks for the version

extern "C"
{
unsigned char vglInitExtended(int, int, int, int, SceGxmMultisampleMode msaa) { return device.start(msaa); }
void *vglGetProcAddress(const char *name) { return strcmp(name, "glGetString") ? nullptr : (void *) getString; }
void vglSwapBuffers(unsigned char) { device.present(); }
void eglSwapInterval(void *, int interval) { vgxSetVsync(interval != 0); }
void glFinish(void) {}
void glClear(unsigned int) {}
void glClearColor(float, float, float, float) {}

// Every end of the program comes here, also those that leave out atexit. Right after it the heap is given back, with the context of the chip in it.
void __real__exit(int result);
void __wrap__exit(int result)
{
	device.stop();
	__real__exit(result);
}

// For times.cpp, as each scene begins: with the depths of the one before or not
bool vita_depthUse(SceGxmDepthStencilSurface *depths) { return device.setDepthUse(depths); }

// The last call of vgx before it shows a picture. Dialogs of the system are drawn onto it here.
int __real_sceGxmPadHeartbeat(const SceGxmColorSurface *surface, SceGxmSyncObject *sync);
int __wrap_sceGxmPadHeartbeat(const SceGxmColorSurface *surface, SceGxmSyncObject *sync)
{
	SceCommonDialogUpdateParam p;
	memset(&p, 0, sizeof(p));
	p.renderTarget.colorFormat = SCE_GXM_COLOR_FORMAT_A8B8G8R8;
	p.renderTarget.surfaceType = SCE_GXM_COLOR_SURFACE_LINEAR;
	p.renderTarget.width = VGX_SCREEN_WIDTH;
	p.renderTarget.height = VGX_SCREEN_HEIGHT;
	p.renderTarget.strideInPixels = VGX_SCREEN_STRIDE;
	p.renderTarget.colorSurfaceData = sceGxmColorSurfaceGetData(surface);
	p.displaySyncObject = sync;
	sceCommonDialogUpdate(&p);
	return __real_sceGxmPadHeartbeat(surface, sync);
}
}
