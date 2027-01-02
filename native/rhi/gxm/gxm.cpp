// GXM, the graphics API of the PS Vita. VitaGX (https://github.com/Code-Grub/VitaGX) has the memory, the targets, the frames and the display, and
// its compiler makes the programs; what changes from draw to draw goes from here to sceGxm* without anything in between.
//
// What is special about the chip:
// - It draws in tiles, scene by scene. A Pass is a scene, and one that goes on where the last one was stays in its scene: to begin it anew
//   would bring all its px from memory and back. Depths only exist in the tiles, until somebody comes back to them.
// - Blending, smooth edges and how corners lie in memory are patched into the programs. So a Pipeline has programs of its own.
// - It cuts at its tiles of 32 px only. Where that is not enough, a second version of the program leaves out what lies outside.
// - It works on the last frame while the next one is made: nothing it may still read is written to or freed before.
#include "rhi/rhi.h"
#include "rhi/slots.h"
#include "vgx/compiled.h"
#include "vgx/translate.h"
#include <algorithm>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <map>
#include <psp2/common_dialog.h>
#include <psp2/display.h>
#include <stdexcept>
extern "C" {
#include "vgx_internal.h"
}

namespace dgms::rhi {
namespace {
using ::love::graphics::vgx::Compiled;
using ::love::graphics::vgx::getCompiled;
using ::love::graphics::vgx::Source;
constexpr uint32_t ON_WAY = 2;      // frames until the chip is done with what was used
constexpr size_t TARGETS = 40;      // an app gets 48
constexpr int UNITS = 8;            // pictures a program may have
constexpr size_t BLOCK = 512 << 10; // of what is drawn once
constexpr size_t MOST = 6 << 20;    // of that in a frame: then it waits, as while loading many pictures are drawn and no frame ends

struct Tex {
	TextureDesc d;
	vgxTexture *t = nullptr;
	void *depth = nullptr;
	uint32_t used = 0;
	size_t bytes = 0;
	bool empty = true;  // depths: there are none yet
	bool mips = false;  // they are there already
	bool keeps = false; // depths: they are written to memory after each scene, since somebody came back to them
};
struct Buf {
	Kind kind = Kind::vertex;
	size_t bytes = 0;
	struct Copy {
		uint8_t *m = nullptr;
		uint32_t used = 0;
	} copies[3]; // for what changes while the chip reads
	int now = 0;
	uint8_t *at() const { return copies[now].m; }
};
struct Value {
	std::vector<float> v;
	uint32_t change = 1;
};
struct Code { // a compiled program, and what it was told
	const SceGxmProgram *gxp = nullptr;
	SceGxmShaderPatcherId id = nullptr;
	struct Place {
		int value;
		vgxUniform to;
		uint32_t seen;
	};
	std::vector<Place> places;
	struct Unit {
		uint8_t unit, ours;
	};
	std::vector<Unit> units;
	std::vector<uint32_t> buffer; // as it goes to the chip
	size_t bytes = 0;
	uint32_t seen = 0;
	bool dirty = true;
};
struct Prog {
	std::unique_ptr<Source> vertex; // none: the usual one
	std::string pixel;
	std::vector<Source::Variable> attributes;
	std::map<int, std::unique_ptr<Code>> vertices; // by how many numbers position and place in the picture have
	std::unique_ptr<Code> pixels[2];               // the second one cuts
	std::vector<Uniform> uniforms;
	std::vector<Value> values; // of each, and then the scissor
	uint32_t change = 1;
	std::vector<uint32_t> pipelines;
};
struct Pipe {
	PipelineDesc d;
	Code *code = nullptr;
	SceGxmVertexProgram *vertex[2] = {};     // for indices of 16 and of 32 bits
	SceGxmFragmentProgram *pixel[2] = {};    // without and with the scissor
	int buffers = 1;
	bool constants = false;                  // what the layout leaves out comes from one more stream
	SceGxmDepthFunc depth = SCE_GXM_DEPTH_FUNC_ALWAYS;
	SceGxmCullMode cull = SCE_GXM_CULL_NONE;
	SceGxmPrimitiveType shape = SCE_GXM_PRIMITIVE_TRIANGLES;
};
struct Statics { // what the chip always reads
	float constant[8];   // 0 0 0 0 1 1 1 1, and the first four end in a 1
	float whole[8];      // a rectangle over everything
	uint16_t order[4];
};

[[noreturn]] void full(const char *what) { throw std::runtime_error(std::string("Out of graphics memory for ") + what); }
bool said(int error, const char *what) // true if it went wrong; the log gets the first ones
{
	static int times = 0;
	if (error >= 0) return false;
	if (times++ < 20) fprintf(stderr, "GXM: %s: 0x%08x\n", what, unsigned(error));
	return true;
}

bool formatOf(Format f, SceGxmTextureFormat &out)
{
	switch (f) {
	case Format::r8: out = SCE_GXM_TEXTURE_FORMAT_U8_1RRR; return true;
	case Format::rg8: out = SCE_GXM_TEXTURE_FORMAT_U8U8_00GR; return true;
	case Format::rgba8: out = SCE_GXM_TEXTURE_FORMAT_U8U8U8U8_ABGR; return true;
	case Format::rgb5a1: out = SCE_GXM_TEXTURE_FORMAT_U5U5U5U1_RGBA; return true;
	case Format::bc1: out = SCE_GXM_TEXTURE_FORMAT_UBC1_ABGR; return true;
	case Format::bc3: out = SCE_GXM_TEXTURE_FORMAT_UBC3_ABGR; return true;
	default: return false;
	}
}
bool plain(const Blend &b) // it only replaces: the chip then need not know what was there
{
	return b.mask == 15 && (!b.on || (b.rgb == Op::add && b.a == Op::add && b.srcRgb == Factor::one && b.srcA == Factor::one && b.dstRgb == Factor::zero && b.dstA == Factor::zero));
}
SceGxmBlendInfo blendOf(const Blend &b)
{
	static const SceGxmBlendFactor factor[] = {SCE_GXM_BLEND_FACTOR_ZERO, SCE_GXM_BLEND_FACTOR_ONE, SCE_GXM_BLEND_FACTOR_SRC_ALPHA, SCE_GXM_BLEND_FACTOR_ONE_MINUS_SRC_ALPHA, SCE_GXM_BLEND_FACTOR_DST_COLOR, SCE_GXM_BLEND_FACTOR_ONE_MINUS_SRC_COLOR};
	static const SceGxmBlendFunc func[] = {SCE_GXM_BLEND_FUNC_ADD, SCE_GXM_BLEND_FUNC_REVERSE_SUBTRACT, SCE_GXM_BLEND_FUNC_MIN, SCE_GXM_BLEND_FUNC_MAX};
	auto alone = [](Op o) { return o == Op::min || o == Op::max; }; // OpenGL leaves the factors out there
	SceGxmBlendInfo i;
	memset(&i, 0, sizeof i);
	i.colorMask = uint8_t((b.mask & 1 ? SCE_GXM_COLOR_MASK_R : 0) | (b.mask & 2 ? SCE_GXM_COLOR_MASK_G : 0) | (b.mask & 4 ? SCE_GXM_COLOR_MASK_B : 0) | (b.mask & 8 ? SCE_GXM_COLOR_MASK_A : 0));
	i.colorFunc = i.alphaFunc = SCE_GXM_BLEND_FUNC_ADD;
	i.colorSrc = i.alphaSrc = SCE_GXM_BLEND_FACTOR_ONE;
	i.colorDst = i.alphaDst = SCE_GXM_BLEND_FACTOR_ZERO;
	if (!b.on) return i;
	i.colorFunc = func[size_t(b.rgb)];
	i.alphaFunc = func[size_t(b.a)];
	i.colorSrc = alone(b.rgb) ? SCE_GXM_BLEND_FACTOR_ONE : factor[size_t(b.srcRgb)];
	i.colorDst = alone(b.rgb) ? SCE_GXM_BLEND_FACTOR_ONE : factor[size_t(b.dstRgb)];
	i.alphaSrc = alone(b.a) ? SCE_GXM_BLEND_FACTOR_ONE : factor[size_t(b.srcA)];
	i.alphaDst = alone(b.a) ? SCE_GXM_BLEND_FACTOR_ONE : factor[size_t(b.dstA)];
	return i;
}
SceGxmMultisampleMode samplesOf(int n) { return n >= 4 ? SCE_GXM_MULTISAMPLE_4X : n >= 2 ? SCE_GXM_MULTISAMPLE_2X : SCE_GXM_MULTISAMPLE_NONE; }

class GxmDevice final : public Device {
	Caps caps_;
	SceGxmContext *gxm = nullptr;
	SceGxmShaderPatcher *patcher = nullptr;
	Slots<Tex> textures;
	Slots<Buf> buffers;
	Slots<std::unique_ptr<Prog>> programs;
	Slots<Pipe> pipelines;
	Stats counts;
	size_t textureBytes = 0, bufferBytes = 0;
	uint32_t textureCount = 0, bufferCount = 0;
	uint32_t now = ON_WAY; // the frame
	bool running = false;

	struct Dropped {
		uint32_t when;
		void *memory;
		vgxTexture *texture;
	};
	std::vector<Dropped> dropped;
	struct Target {
		vgxRenderTarget *rt;
		uint32_t owner, used; // owner 0: its picture is gone
	};
	std::vector<Target> targets;
	vgxTexture *idlePicture = nullptr, *white = nullptr;
	vgxRenderTarget *idle = nullptr;

	struct Ring {
		std::vector<Buffer> blocks;
		size_t block = 0, at = 0, sum = 0;
	} rings[2]; // for every second frame

	// what is wanted
	Pass pass;
	bool inPass = false, opened = false, shown = false; // shown: something was drawn to the screen in this frame
	Pipeline pipe;
	uint32_t bound[UNITS] = {};
	struct {
		Buffer b;
		size_t at = 0;
	} slot[2], index;
	bool wide = false;
	Rect cut;
	bool cuts = false;

	// what the chip has
	vgxRenderTarget *scene = nullptr;
	uint32_t sceneDepth = 0;
	int targetW = 0, targetH = 0;
	bool cutKnown = false, nothing = false, exact = false; // of the scissor: it lets nothing through; it does not fit the tiles
	float edges[4] = {};
	const SceGxmVertexProgram *sentVertex = nullptr;
	const SceGxmFragmentProgram *sentPixel = nullptr;
	const Code *told[2] = {};
	SceGxmTexture sentTexture[16];
	uint32_t sentUnits = 0;
	const void *sentStream[3] = {};
	bool known = false; // the four below
	SceGxmDepthFunc sentDepth = SCE_GXM_DEPTH_FUNC_ALWAYS;
	bool sentWrite = false, sentPoints = false;
	SceGxmCullMode sentCull = SCE_GXM_CULL_NONE;

	Statics *statics = nullptr;
	uint16_t *numbers = nullptr; // 0, 1, 2 ...
	SceGxmShaderPatcherId clearIds[2] = {};
	SceGxmVertexProgram *clearVertex = nullptr;
	SceGxmFragmentProgram *clearPixel[3] = {};
	const SceGxmProgramParameter *clearColour = nullptr;

public:
	static GxmDevice *only;

	const char *open()
	{
		vgxInitParams p;
		vgxInitParamsDefault(&p);
		p.frameMemSize = 4096; // what is drawn once has its own memory here
		p.patcherBufferSize = p.patcherVertexUsseSize = p.patcherFragmentUsseSize = 256 * 1024;
		if (said(vgxInit(&p), "start")) return "the graphics chip did not start";
		running = true;
		only = this;
		gxm = vgxGetContext();
		patcher = vgxGetShaderPatcher();
		// The screen never has depths here: 4 MB
		vgxRenderTarget *s = vgxGetScreen();
		vgxFree(s->depthData);
		vgxFree(s->stencilData);
		s->depthData = s->stencilData = nullptr;
		s->hasDepth = 0;
		sceGxmDepthStencilSurfaceInitDisabled(&s->depthSurface);

		statics = static_cast<Statics *>(vgxAlloc(VGX_MEM_RAM, sizeof(Statics)));
		numbers = static_cast<uint16_t *>(vgxAlloc(VGX_MEM_RAM, 65536 * sizeof(uint16_t)));
		if (!statics || !numbers) return "there is no graphics memory";
		*statics = {{0, 0, 0, 1, 1, 1, 1, 1}, {-1, -1, 1, -1, -1, 1, 1, 1}, {0, 1, 2, 3}};
		for (int i = 0; i < 65536; i++) numbers[i] = uint16_t(i);
		if (const char *e = openClear()) return e;
		idlePicture = make(32, 32, SCE_GXM_TEXTURE_FORMAT_U8U8U8U8_ABGR, VGX_TEX_LINEAR, 1);
		white = make(1, 1, SCE_GXM_TEXTURE_FORMAT_U8U8U8U8_ABGR, VGX_TEX_LINEAR, 1);
		memset(white->data, 255, white->stride);
		if (said(vgxRenderTargetCreateFromTexture(&idle, idlePicture, 0), "a target")) return "the chip gives no target";
		idle->clearFlags = 0;
		if (vgxFrameBegin() < 0) return "no frame begins";

		caps_.api = "GXM";
		caps_.version = "VitaGX 0.6.0";
		caps_.vendor = "Imagination";
		caps_.device = "SGX543MP4+";
		caps_.es = caps_.old = true;
		caps_.maxTexture = 4096;
		caps_.maxSamples = 4;
		for (Format f : {Format::r8, Format::rg8, Format::rgba8, Format::rgb5a1, Format::bc1, Format::bc3}) caps_.sampled[size_t(f)] = true;
		for (Format f : {Format::rgba8, Format::depth16, Format::depth24, Format::depth24s8, Format::depth32f}) caps_.target[size_t(f)] = true;
		return nullptr;
	}
	const char *openClear() // VitaGX has the programs for its own clearing at the beginning of a scene
	{
		const SceGxmProgram *v = reinterpret_cast<const SceGxmProgram *>(vgx_clear_v_gxp), *f = reinterpret_cast<const SceGxmProgram *>(vgx_clear_f_gxp);
		if (vgxShaderRegister(v, &clearIds[0]) < 0 || vgxShaderRegister(f, &clearIds[1]) < 0) return "no program to clear with";
		SceGxmVertexAttribute a{};
		a.format = SCE_GXM_ATTRIBUTE_FORMAT_F32;
		a.componentCount = 2;
		a.regIndex = uint16_t(sceGxmProgramParameterGetResourceIndex(sceGxmProgramFindParameterByName(v, "aPosition")));
		SceGxmVertexStream s{};
		s.stride = 8;
		s.indexSource = SCE_GXM_INDEX_SOURCE_INDEX_16BIT;
		clearColour = sceGxmProgramFindParameterByName(f, "uClearColor");
		bool bad = said(sceGxmShaderPatcherCreateVertexProgram(patcher, clearIds[0], &a, 1, &s, 1, &clearVertex), "clear");
		for (int m = 0; m < 3; m++) bad |= said(sceGxmShaderPatcherCreateFragmentProgram(patcher, clearIds[1], SCE_GXM_OUTPUT_REGISTER_FORMAT_UCHAR4, SceGxmMultisampleMode(m), nullptr, v, &clearPixel[m]), "clear");
		return bad ? "no program to clear with" : nullptr;
	}
	~GxmDevice() override { stop(); }
	void stop() // the chip must not read memory that is gone
	{
		if (!running) return;
		running = false;
		only = nullptr;
		vgxFrameEnd();
		vgxFinish();
		sceGxmDisplayQueueFinish();
		sceDisplaySetFrameBuf(nullptr, SCE_DISPLAY_SETBUF_NEXTFRAME); // vgxFini frees the picture that is on the screen
		sceDisplayWaitVblankStartMulti(2);
		vgxFini();
	}
	const Caps &caps() const override { return caps_; }

	// ---- memory
	bool busy(uint32_t used) const { return used + ON_WAY > now; }
	void collect()
	{
		size_t kept = 0;
		for (size_t i = 0; i < dropped.size(); i++) {
			Dropped d = dropped[i];
			if (busy(d.when)) {
				dropped[kept++] = d;
				continue;
			}
			vgxFree(d.memory);
			if (d.texture) {
				vgxTextureFree(d.texture);
				delete d.texture;
			}
		}
		dropped.resize(kept);
	}
	void leave() // the scene ends, and the chip may begin with it
	{
		if (scene) vgxFrameDrawOn(idle);
		scene = nullptr;
	}
	void sync() // waits until the chip has done everything; a pass goes on after it
	{
		vgxFrameDrawOn(idle);
		scene = nullptr;
		vgxFinish();
		if (opened) {
			opened = false;
			pass.colours = pass.depths = Begin::keep;
		}
		now += ON_WAY;
		collect();
	}
	void *memory(size_t bytes, const char *what)
	{
		void *p = vgxAlloc(VGX_MEM_RAM, bytes);
		if (!p) {
			sync();
			p = vgxAlloc(VGX_MEM_RAM, bytes);
		}
		if (!p) p = vgxAlloc(VGX_MEM_VRAM, bytes);
		if (!p) full(what);
		return p;
	}
	vgxTexture *make(int w, int h, SceGxmTextureFormat f, vgxTexLayout l, int mips)
	{
		auto *t = new vgxTexture;
		for (int i = 0; i < 2; i++) {
			for (vgxMemType where : {VGX_MEM_VRAM, VGX_MEM_RAM})
				if (vgxTextureInitMips(t, unsigned(w), unsigned(h), f, l, where, unsigned(mips)) >= 0) return t;
			if (!i && idle) sync();
		}
		delete t;
		full("a picture");
	}

	// ---- textures
	Texture texture(const TextureDesc &d) override
	{
		Tex t;
		t.d = d;
		t.d.samples = d.samples >= 4 ? 4 : d.samples >= 2 ? 2 : 1;
		if (d.target) t.d.mips = 1;
		if (info(d.format).depth) { // one number of 4 bytes for each sample, in tiles of 32 x 32
			size_t w = size_t((d.w + 31) & ~31), h = size_t((d.h + 31) & ~31);
			t.bytes = w * h * 4 * size_t(t.d.samples);
			t.depth = memory(t.bytes, "depths");
		} else {
			SceGxmTextureFormat f;
			if (!formatOf(d.format, f)) throw std::runtime_error(std::string(info(d.format).name) + " is not supported here");
			bool blocks = info(d.format).block > 1;
			t.t = make(d.w, d.h, f, blocks ? VGX_TEX_SWIZZLED : VGX_TEX_LINEAR, std::max(1, t.d.mips));
			t.bytes = blocks ? bytesOf(d.format, d.w, d.h) : size_t(t.t->stride) * size_t(d.h);
			if (t.d.mips > 1) t.bytes = t.bytes * 4 / 3;
		}
		textureBytes += t.bytes;
		textureCount++;
		return {textures.add(t)};
	}
	void write(Texture id, int mip, Rect r, const void *px, size_t) override
	{
		Tex &t = textures[id.n];
		if (!t.t) return;
		bool whole = r.x == 0 && r.y == 0 && r.w == std::max(1, t.d.w >> mip) && r.h == std::max(1, t.d.h >> mip);
		if (busy(t.used) && !t.d.grows) {
			if (t.d.target || t.d.mips > 1) sync();
			else { // the chip goes on reading the old one
				vgxTexture *old = t.t;
				t.t = make(t.d.w, t.d.h, old->format, old->layout, 1);
				if (!whole) memcpy(t.t->data, old->data, size_t(old->stride) * size_t(t.d.h));
				sceGxmTextureSetUAddrMode(&t.t->gxm, sceGxmTextureGetUAddrMode(&old->gxm));
				sceGxmTextureSetVAddrMode(&t.t->gxm, sceGxmTextureGetVAddrMode(&old->gxm));
				vgxTextureSetFilter(t.t, SceGxmTextureFilter(old->gxm.generic.mag_filter), sceGxmTextureGetMinFilter(&old->gxm));
				dropped.push_back({now, nullptr, old});
				t.used = 0;
			}
		}
		if (whole || !t.t->stride) {
			vgxTextureUploadLevel(t.t, unsigned(mip), px, 0);
			if (t.d.mips > 1 && mip == 0) t.mips = halve(t, static_cast<const uint8_t *>(px));
			return;
		}
		if (mip) return;
		const size_t one = t.t->bytesPerTexel, row = size_t(r.w) * one;
		auto *from = static_cast<const uint8_t *>(px);
		auto *to = static_cast<uint8_t *>(t.t->data) + size_t(r.y) * t.t->stride + size_t(r.x) * one;
		for (int y = 0; y < r.h; y++, from += row, to += t.t->stride) memcpy(to, from, row);
	}
	// The smaller ones of a picture, made from what Lua gave: the processor reads the memory of the chip very slowly
	static bool halve(Tex &t, const uint8_t *px)
	{
		if (t.d.format != Format::rgba8) return false;
		std::vector<uint8_t> a, b;
		int w = t.d.w, h = t.d.h;
		for (int m = 1; m < t.d.mips; m++) {
			int nw = std::max(1, w / 2), nh = std::max(1, h / 2);
			b.resize(size_t(nw * nh) * 4);
			uint8_t *to = b.data();
			for (int y = 0; y < nh; y++) {
				const uint8_t *up = px + size_t(y * 2) * size_t(w) * 4, *down = px + size_t(std::min(y * 2 + 1, h - 1)) * size_t(w) * 4;
				const size_t next = w > 1 ? 4 : 0;
				for (int x = 0; x < nw; x++, up += 8, down += 8)
					for (int c = 0; c < 4; c++) *to++ = uint8_t((up[c] + up[c + int(next)] + down[c] + down[c + int(next)] + 2) >> 2);
			}
			vgxTextureUploadLevel(t.t, unsigned(m), b.data(), 0);
			a.swap(b);
			px = a.data();
			w = nw;
			h = nh;
		}
		return true;
	}
	void mipmaps(Texture id) override
	{
		Tex &t = textures[id.n];
		if (!t.t || t.d.mips < 2 || t.mips) return;
		if (busy(t.used)) sync();
		vgxTextureGenerateMips(t.t);
		t.mips = true;
	}
	void sampler(Texture id, const Sampler &s) override
	{
		vgxTexture *t = textures[id.n].t;
		if (!t) return;
		auto filter = [](Filter f) { return f == Filter::nearest ? SCE_GXM_TEXTURE_FILTER_POINT : SCE_GXM_TEXTURE_FILTER_LINEAR; };
		auto wrap = [](Wrap w) { return w == Wrap::repeat ? SCE_GXM_TEXTURE_ADDR_REPEAT : w == Wrap::mirror ? SCE_GXM_TEXTURE_ADDR_MIRROR : SCE_GXM_TEXTURE_ADDR_CLAMP; };
		vgxTextureSetFilter(t, filter(s.mag), filter(s.min));
		vgxTextureSetWrap(t, wrap(s.u), wrap(s.v));
		if (t->mipCount > 1) vgxTextureSetLod(t, s.mip == Mip::linear ? SCE_GXM_TEXTURE_MIP_FILTER_ENABLED : SCE_GXM_TEXTURE_MIP_FILTER_DISABLED, s.mip == Mip::none ? -4.f : 0.f);
	}
	void read(Texture id, Rect r, void *out) override
	{
		sync();
		const uint8_t *from;
		size_t stride, one = 4;
		if (id) {
			const vgxTexture *t = textures[id.n].t;
			if (!t || !t->stride) return;
			from = static_cast<const uint8_t *>(t->data);
			stride = t->stride;
			one = t->bytesPerTexel;
		} else { // what was drawn in this frame, or the last one
			uint32_t n = vgxGetFrameCount() + (shown ? 0 : VGX_DISPLAY_BUFFER_COUNT - 1);
			from = static_cast<const uint8_t *>(vgxGetScreen()->colorData[n % VGX_DISPLAY_BUFFER_COUNT]);
			stride = VGX_SCREEN_STRIDE * 4;
		}
		auto *to = static_cast<uint8_t *>(out);
		for (int y = 0; y < r.h; y++) memcpy(to + size_t(y) * size_t(r.w) * one, from + size_t(r.y + y) * stride + size_t(r.x) * one, size_t(r.w) * one);
	}
	void drop(Texture id) override
	{
		if (!id || !running) return;
		Tex &t = textures[id.n];
		if (t.t || t.depth) dropped.push_back({now, t.depth, t.t});
		for (Target &x : targets)
			if (x.owner == id.n) {
				if (x.rt == scene) leave();
				x.owner = 0;
			}
		if (sceneDepth == id.n) leave(), sceneDepth = 0;
		for (uint32_t &b : bound)
			if (b == id.n) b = 0;
		textureBytes -= t.bytes;
		textureCount--;
		textures.drop(id.n);
	}

	// ---- buffers
	Buffer buffer(Kind kind, Usage, size_t bytes, const void *data) override
	{
		Buf b;
		b.kind = kind;
		b.bytes = bytes;
		b.copies[0].m = static_cast<uint8_t *>(memory(std::max<size_t>(bytes, 4), "a mesh"));
		if (data) memcpy(b.copies[0].m, data, bytes);
		bufferBytes += bytes;
		bufferCount++;
		return {buffers.add(b)};
	}
	void write(Buffer id, size_t at, const void *data, size_t bytes) override
	{
		Buf &b = buffers[id.n];
		if (busy(b.copies[b.now].used)) { // the chip goes on reading the old one
			int n = 0;
			while (n < 3 && b.copies[n].m && busy(b.copies[n].used)) n++;
			if (n == 3) {
				dropped.push_back({now, b.copies[n = (b.now + 1) % 3].m, nullptr});
				b.copies[n].m = nullptr;
			}
			if (!b.copies[n].m) {
				b.copies[n].m = static_cast<uint8_t *>(memory(b.bytes, "a mesh"));
				bufferBytes += b.bytes;
			}
			if (at || bytes < b.bytes) memcpy(b.copies[n].m, b.at(), b.bytes);
			b.copies[n].used = 0;
			b.now = n;
		}
		memcpy(b.at() + at, data, bytes);
	}
	void drop(Buffer id) override
	{
		if (!id || !running) return;
		Buf &b = buffers[id.n];
		for (auto &c : b.copies)
			if (c.m) {
				dropped.push_back({now, c.m, nullptr});
				bufferBytes -= b.bytes;
			}
		for (auto &s : slot)
			if (s.b == id) s.b = {};
		if (index.b == id) index.b = {};
		bufferCount--;
		buffers.drop(id.n);
	}
	Buffer stream(Kind kind, const void *data, size_t bytes, size_t align, size_t &at) override
	{
		Ring *r = &rings[now & 1];
		if (r->sum + bytes > MOST && kind == Kind::vertex) { // indices always follow their corners, which have to stay until then
			sync();
			*r = {std::move(r->blocks), 0, 0, 0};
		}
		at = (r->at + align - 1) / align * align;
		while (r->block < r->blocks.size() && at + bytes > buffers[r->blocks[r->block].n].bytes) r->block++, at = 0;
		if (r->block == r->blocks.size()) r->blocks.push_back(buffer(Kind::vertex, Usage::stream, std::max(BLOCK, bytes), nullptr)), at = 0;
		r->at = at + bytes;
		r->sum += bytes;
		Buffer b = r->blocks[r->block];
		memcpy(buffers[b.n].at() + at, data, bytes);
		return b;
	}

	// ---- programs
	std::unique_ptr<Code> codeOf(Prog &p, const void *program, vgxStage stage)
	{
		auto c = std::make_unique<Code>();
		c->gxp = static_cast<const SceGxmProgram *>(program);
		if (said(vgxShaderRegister(c->gxp, &c->id), "a program")) throw std::runtime_error("The graphics chip does not take the shader.");
		// The size comes in words or in bytes: as VitaGX does, by what the values need
		unsigned words = 0, size = sceGxmProgramGetDefaultUniformBufferSize(c->gxp);
		for (unsigned i = 0, n = sceGxmProgramGetParameterCount(c->gxp); i < n; i++) {
			const SceGxmProgramParameter *q = sceGxmProgramGetParameter(c->gxp, i);
			if (sceGxmProgramParameterGetCategory(q) == SCE_GXM_PARAMETER_CATEGORY_UNIFORM && sceGxmProgramParameterGetContainerIndex(q) == VGX_DEFAULT_UNIFORM_CONTAINER)
				words = std::max(words, sceGxmProgramParameterGetResourceIndex(q) + sceGxmProgramParameterGetComponentCount(q) * sceGxmProgramParameterGetArraySize(q));
			if (stage == VGX_STAGE_FRAGMENT && sceGxmProgramParameterGetCategory(q) == SCE_GXM_PARAMETER_CATEGORY_SAMPLER)
				for (const Uniform &u : p.uniforms)
					if (u.type == Uniform::texture && u.name == sceGxmProgramParameterGetName(q)) c->units.push_back({uint8_t(sceGxmProgramParameterGetResourceIndex(q)), uint8_t(u.unit)});
		}
		c->bytes = words * 4 > size ? size * 4 : size;
		c->buffer.assign(size + 4, 0);
		vgxProgram asks{};
		(stage == VGX_STAGE_VERTEX ? asks.vertexGxp : asks.fragmentGxp) = c->gxp;
		for (size_t i = 0; i < p.values.size(); i++) {
			vgxUniform to;
			if (!p.values[i].v.empty() && vgxProgramGetUniform(&asks, stage, inside(p, i), &to) >= 0) c->places.push_back({int(i), to, 0});
		}
		return c;
	}
	// graphics.cpp knows LÖVE's names, translate.cpp has others
	static constexpr const char *NAMES[][2] = {{"loveAll", "ClipSpaceFromLocal"}, {"loveTransform", "ViewSpaceFromLocal"}, {"loveProjection", "ClipSpaceFromView"}, {"loveColor", "ConstantColor"}};
	static const char *inside(const Prog &p, size_t i)
	{
		if (i == p.uniforms.size()) return "loveScissor";
		for (auto &n : NAMES)
			if (p.uniforms[i].name == n[1]) return n[0];
		return p.uniforms[i].name.c_str();
	}
	static void addUniforms(Prog &p, const char *list) // "float3 fill", "float4[8] lights", one in each line
	{
		for (const char *line = list; *line;) {
			const char *end = line + strcspn(line, "\n");
			std::string s(line, end);
			line = *end ? end + 1 : end;
			char type[32], name[128];
			if (sscanf(s.c_str(), "%31s %127s", type, name) != 2 || !strcmp(name, "loveScissor")) continue;
			Uniform u;
			u.name = name;
			for (auto &n : NAMES)
				if (u.name == n[0]) u.name = n[1];
			if (std::any_of(p.uniforms.begin(), p.uniforms.end(), [&](const Uniform &o) { return o.name == u.name; })) continue;
			if (const char *many = strchr(type, '[')) u.count = atoi(many + 1);
			int a = 1, b = 0;
			sscanf(type + strcspn(type, "0123456789["), "%dx%d", &a, &b);
			if (!strncmp(type, "sampler", 7)) {
				u.type = Uniform::texture;
				u.unit = 0;
				if (u.name != "MainTex") {
					u.unit = 1;
					for (const Uniform &o : p.uniforms) u.unit += o.type == Uniform::texture && o.name != "MainTex";
				}
			} else
				u.type = b == 4 ? Uniform::m4 : b == 3 ? Uniform::m3 : a == 4 ? Uniform::v4 : a == 3 ? Uniform::v3 : a == 2 ? Uniform::v2 : Uniform::f;
			p.uniforms.push_back(u);
		}
	}
	Code &vertexCode(Prog &p, int position, int texcoord)
	{
		if (!p.vertex) position = texcoord = 2;
		auto &c = p.vertices[position * 10 + texcoord];
		if (!c) c = codeOf(p, getCompiled("vertex", p.vertex ? p.vertex->getVertex(position, texcoord) : ::love::graphics::vgx::STANDARD, VCG_STAGE_VERTEX).program, VGX_STAGE_VERTEX);
		return *c;
	}
	Code &pixelCode(Prog &p, bool cutting)
	{
		auto &c = p.pixels[cutting];
		if (!c) c = codeOf(p, getCompiled("pixel", p.pixel, VCG_STAGE_FRAGMENT, cutting ? "CLIP" : nullptr).program, VGX_STAGE_FRAGMENT);
		return *c;
	}
	Program program(const std::string &vertex, const std::string &fragment, std::string &error) override
	{
		try {
			auto p = std::make_unique<Prog>();
			Source pixel(fragment);
			p->pixel = pixel.getPixel();
			if (vertex.find("\treturn clipSpaceFromLocal * localPosition;\n") == std::string::npos) {
				p->vertex = std::make_unique<Source>(vertex);
				p->attributes = p->vertex->attributes;
			}
			for (size_t i = 0; i < pixel.varyings.size(); i++) // both count them
				if (!p->vertex || i >= p->vertex->varyings.size() || !(p->vertex->varyings[i] == pixel.varyings[i])) {
					error = "The vertex shader has to declare 'varying " + pixel.varyings[i].type + " " + pixel.varyings[i].name + "' in the same place as the pixel shader.";
					return {};
				}
			addUniforms(*p, getCompiled("pixel", p->pixel, VCG_STAGE_FRAGMENT).uniforms);
			addUniforms(*p, getCompiled("vertex", p->vertex ? p->vertex->getVertex(3, 2) : ::love::graphics::vgx::STANDARD, VCG_STAGE_VERTEX).uniforms);
			p->values.resize(p->uniforms.size() + 1);
			for (size_t i = 0; i < p->uniforms.size(); i++) p->values[i].v.assign(size_t(p->uniforms[i].count * p->uniforms[i].floats()), 0.f);
			p->values.back().v.assign(4, 0.f);
			return {programs.add(std::move(p))};
		} catch (const std::exception &e) {
			error = e.what();
			return {};
		}
	}
	const std::vector<Uniform> &uniforms(Program p) override { return programs[p.n]->uniforms; }
	void drop(Program id) override
	{
		if (!id || !running) return;
		sync();
		Prog &p = *programs[id.n];
		for (uint32_t n : p.pipelines) {
			for (auto *v : pipelines[n].vertex)
				if (v) sceGxmShaderPatcherReleaseVertexProgram(patcher, v);
			for (auto *f : pipelines[n].pixel)
				if (f) sceGxmShaderPatcherReleaseFragmentProgram(patcher, f);
			if (pipe.n == n) pipe = {};
			pipelines.drop(n);
		}
		for (auto &c : p.vertices) vgxShaderUnregister(c.second->id);
		for (auto &c : p.pixels)
			if (c) vgxShaderUnregister(c->id);
		programs.drop(id.n);
	}
	Pipeline pipeline(const PipelineDesc &d) override
	{
		Prog &p = *programs[d.program.n];
		for (uint32_t n : p.pipelines)
			if (pipelines[n].d == d) return {n};
		static const SceGxmDepthFunc depth[] = {SCE_GXM_DEPTH_FUNC_ALWAYS, SCE_GXM_DEPTH_FUNC_LESS, SCE_GXM_DEPTH_FUNC_LESS_EQUAL, SCE_GXM_DEPTH_FUNC_EQUAL, SCE_GXM_DEPTH_FUNC_GREATER_EQUAL, SCE_GXM_DEPTH_FUNC_GREATER, SCE_GXM_DEPTH_FUNC_NOT_EQUAL, SCE_GXM_DEPTH_FUNC_NEVER};
		static const SceGxmPrimitiveType shape[] = {SCE_GXM_PRIMITIVE_TRIANGLES, SCE_GXM_PRIMITIVE_TRIANGLE_STRIP, SCE_GXM_PRIMITIVE_TRIANGLE_FAN, SCE_GXM_PRIMITIVE_POINTS};
		Pipe x;
		x.d = d;
		x.depth = depth[size_t(d.depth)];
		x.shape = shape[size_t(d.shape)];
		// What turns clockwise with y up is the back, unless the description says otherwise
		if (d.cull != Cull::none) x.cull = (d.cull == Cull::back) != d.frontClockwise ? SCE_GXM_CULL_CW : SCE_GXM_CULL_CCW;
		int size[2] = {2, 2};
		for (int i = 0; i < d.layout.count; i++) {
			const Attribute &a = d.layout.at[i];
			if (a.location < 2) size[a.location] = std::min(std::max(int(a.size), 2), 4);
			x.buffers = std::max(x.buffers, a.buffer + 1);
		}
		x.code = &vertexCode(p, size[0], size[1]);
		uint32_t n = pipelines.add(x);
		p.pipelines.push_back(n);
		return {n};
	}
	bool patchVertex(Prog &p, Pipe &x, bool wider)
	{
		static const SceGxmAttributeFormat format[] = {SCE_GXM_ATTRIBUTE_FORMAT_F32, SCE_GXM_ATTRIBUTE_FORMAT_U8N, SCE_GXM_ATTRIBUTE_FORMAT_S8N, SCE_GXM_ATTRIBUTE_FORMAT_U16N, SCE_GXM_ATTRIBUTE_FORMAT_S16N, SCE_GXM_ATTRIBUTE_FORMAT_U8, SCE_GXM_ATTRIBUTE_FORMAT_U16};
		static const char *const usual[] = {"VertexPosition", "VertexTexCoord", "VertexColor"};
		std::vector<SceGxmVertexAttribute> all;
		for (size_t i = 0; i < 3 + p.attributes.size(); i++) {
			const std::string name = i < 3 ? usual[i] : p.attributes[i - 3].name;
			const SceGxmProgramParameter *q = sceGxmProgramFindParameterByName(x.code->gxp, ("loveIn_" + name).c_str());
			if (!q) continue; // the program does nothing with it
			const int where = place(name), most = int(sceGxmProgramParameterGetComponentCount(q));
			SceGxmVertexAttribute a{};
			a.regIndex = uint16_t(sceGxmProgramParameterGetResourceIndex(q));
			a.streamIndex = uint16_t(x.buffers);
			a.format = SCE_GXM_ATTRIBUTE_FORMAT_F32;
			a.componentCount = uint8_t(most);
			a.offset = where == Layout::COLOUR ? 16 : 0;
			bool there = false;
			for (int k = 0; k < x.d.layout.count && !there; k++) {
				const Attribute &o = x.d.layout.at[k];
				if (o.location != where) continue;
				there = true;
				a.streamIndex = o.buffer;
				a.offset = o.offset;
				a.format = uint8_t(format[size_t(o.kind)]);
				a.componentCount = uint8_t(std::min(most, int(o.size)));
			}
			x.constants |= !there;
			all.push_back(a);
		}
		SceGxmVertexStream s[3]{};
		for (int i = 0; i < 3; i++) {
			s[i].stride = i < x.buffers ? x.d.layout.stride[i] : 0;
			s[i].indexSource = uint16_t(wider ? SCE_GXM_INDEX_SOURCE_INDEX_32BIT : SCE_GXM_INDEX_SOURCE_INDEX_16BIT);
		}
		return !said(sceGxmShaderPatcherCreateVertexProgram(patcher, x.code->id, all.data(), unsigned(all.size()), s, unsigned(x.buffers + x.constants), &x.vertex[wider]), "a vertex program");
	}
	bool patchPixel(Prog &p, Pipe &x, bool cutting)
	{
		SceGxmBlendInfo b = blendOf(x.d.blend);
		return !said(sceGxmShaderPatcherCreateFragmentProgram(patcher, pixelCode(p, cutting).id, SCE_GXM_OUTPUT_REGISTER_FORMAT_UCHAR4, samplesOf(x.d.samples), plain(x.d.blend) ? nullptr : &b, x.code->gxp, &x.pixel[cutting]), "a pixel program");
	}
	void uniform(Program id, int which, const float *v, int count) override
	{
		Prog &p = *programs[id.n];
		set(p, size_t(which), v, size_t(count * p.uniforms[size_t(which)].floats()));
	}
	static void set(Prog &p, size_t which, const float *v, size_t n)
	{
		Value &x = p.values[which];
		n = std::min(n, x.v.size());
		if (!n || !memcmp(x.v.data(), v, n * 4)) return;
		memcpy(x.v.data(), v, n * 4);
		x.change = ++p.change;
	}

	// ---- scenes
	vgxRenderTarget *targetOf(uint32_t id)
	{
		Tex &t = textures[id];
		for (Target &x : targets)
			if (x.owner == id) return x.used = now, x.rt;
		const SceGxmMultisampleMode m = samplesOf(t.d.samples);
		for (Target &x : targets) // what a picture that is gone has left: only where its px lie is new
			if (!x.owner && x.rt->width == t.t->width && x.rt->height == t.t->height && x.rt->multisample == m) {
				if (said(sceGxmColorSurfaceInit(&x.rt->colorSurface[0], SCE_GXM_COLOR_FORMAT_U8U8U8U8_ABGR, SCE_GXM_COLOR_SURFACE_LINEAR, m == SCE_GXM_MULTISAMPLE_NONE ? SCE_GXM_COLOR_SURFACE_SCALE_NONE : SCE_GXM_COLOR_SURFACE_SCALE_MSAA_DOWNSCALE,
					SCE_GXM_OUTPUT_REGISTER_SIZE_32BIT, t.t->width, t.t->height, t.t->stride / 4, t.t->data), "a surface")) break;
				x.rt->colorData[0] = t.t->data;
				x.rt->texture = t.t;
				x.owner = id;
				x.used = now;
				return x.rt;
			}
		for (;;) {
			vgxRenderTarget *rt = nullptr;
			if (targets.size() < TARGETS && vgxRenderTargetCreateFromTexture(&rt, t.t, m == SCE_GXM_MULTISAMPLE_4X ? VGX_TARGET_MSAA_4X : m == SCE_GXM_MULTISAMPLE_2X ? VGX_TARGET_MSAA_2X : 0) >= 0) {
				targets.push_back({rt, id, now});
				return rt;
			}
			if (targets.empty()) full("a target");
			auto oldest = std::min_element(targets.begin(), targets.end(), [](const Target &a, const Target &b) { return std::pair(a.owner != 0, a.used) < std::pair(b.owner != 0, b.used); });
			sync();
			vgxRenderTargetDelete(oldest->rt); // its picture stays
			targets.erase(oldest);
		}
	}
	void forget() // what the chip has been told
	{
		sentVertex = nullptr;
		sentPixel = nullptr;
		told[0] = told[1] = nullptr;
		sentUnits = 0;
		for (auto &s : sentStream) s = nullptr;
		known = cutKnown = false;
	}
	void openPass()
	{
		if (opened) return;
		const Pass p = pass;
		Tex *c = p.colour ? &textures[p.colour.n] : nullptr, *z = c && p.depth ? &textures[p.depth.n] : nullptr;
		const bool clears = p.colours == Begin::clear;
		uint32_t rgba = 0;
		for (float f : p.clear) rgba = rgba << 8 | uint32_t(std::min(std::max(f, 0.f), 1.f) * 255.f + 0.5f);
		vgxRenderTarget *rt = c ? targetOf(p.colour.n) : vgxGetScreen();
		targetW = int(rt->width);
		targetH = int(rt->height);
		const uint32_t depth = z ? p.depth.n : 0;
		const bool clearsDepth = z && p.depths == Begin::clear;
		if (scene == rt && sceneDepth == depth) {
			if (clears || clearsDepth) clearNow(clears, p.clear, clearsDepth, p.clearDepth);
		} else {
			if (scene == rt) leave();
			rt->clearFlags = clears ? VGX_CLEAR_COLOR : 0;
			rt->clearColor = rgba;
			rt->hasDepth = z != nullptr;
			if (z) {
				// They only go through memory if somebody comes back to them: that takes time, and much of it with smooth edges. The first time
				// nobody has kept them.
				const bool back = p.depths == Begin::keep && !z->empty, loads = back && z->keeps;
				z->keeps |= back;
				z->empty = false;
				const unsigned across = unsigned((z->d.w + 31) & ~31) * (z->d.samples == 4 ? 2 : 1);
				said(sceGxmDepthStencilSurfaceInit(&rt->depthSurface, SCE_GXM_DEPTH_STENCIL_FORMAT_S8D24, SCE_GXM_DEPTH_STENCIL_SURFACE_TILED, across, z->depth, nullptr), "depths");
				sceGxmDepthStencilSurfaceSetBackgroundDepth(&rt->depthSurface, clearsDepth ? p.clearDepth : 1.f);
				sceGxmDepthStencilSurfaceSetBackgroundStencil(&rt->depthSurface, 0);
				sceGxmDepthStencilSurfaceSetForceLoadMode(&rt->depthSurface, loads ? SCE_GXM_DEPTH_STENCIL_FORCE_LOAD_ENABLED : SCE_GXM_DEPTH_STENCIL_FORCE_LOAD_DISABLED);
				sceGxmDepthStencilSurfaceSetForceStoreMode(&rt->depthSurface, z->keeps && p.keepDepth ? SCE_GXM_DEPTH_STENCIL_FORCE_STORE_ENABLED : SCE_GXM_DEPTH_STENCIL_FORCE_STORE_DISABLED);
			} else
				sceGxmDepthStencilSurfaceInitDisabled(&rt->depthSurface);
			scene = said(vgxFrameDrawOn(rt), "a scene") ? nullptr : rt;
			sceneDepth = depth;
			forget();
		}
		if (!c) shown = true;
		opened = true;
		viewport({0, 0, targetW, targetH});
		cutKnown = false;
	}
	void clearNow(bool colours, const float *rgba, bool depths, float far) // within a scene: a rectangle over everything
	{
		sceGxmSetRegionClip(gxm, SCE_GXM_REGION_CLIP_NONE, 0, 0, 0, 0);
		sceGxmSetViewport(gxm, float(targetW) / 2, float(targetW) / 2, float(targetH) / 2, float(targetH) / -2, far, 0);
		sceGxmSetFrontDepthFunc(gxm, SCE_GXM_DEPTH_FUNC_ALWAYS);
		sceGxmSetFrontDepthWriteEnable(gxm, depths ? SCE_GXM_DEPTH_WRITE_ENABLED : SCE_GXM_DEPTH_WRITE_DISABLED);
		sceGxmSetCullMode(gxm, SCE_GXM_CULL_NONE);
		sceGxmSetFrontPolygonMode(gxm, SCE_GXM_POLYGON_MODE_TRIANGLE_FILL);
		sceGxmSetBackPolygonMode(gxm, SCE_GXM_POLYGON_MODE_TRIANGLE_FILL);
		sceGxmSetVertexProgram(gxm, clearVertex);
		sceGxmSetFragmentProgram(gxm, clearPixel[scene->multisample]);
		if (!colours) sceGxmSetFrontFragmentProgramEnable(gxm, SCE_GXM_FRAGMENT_PROGRAM_DISABLED);
		void *to = nullptr;
		if (!said(sceGxmReserveFragmentDefaultUniformBuffer(gxm, &to), "values")) {
			sceGxmSetUniformDataF(to, clearColour, 0, 4, rgba);
			sceGxmSetVertexStream(gxm, 0, statics->whole);
			said(sceGxmDraw(gxm, SCE_GXM_PRIMITIVE_TRIANGLE_STRIP, SCE_GXM_INDEX_FORMAT_U16, statics->order, 4), "clear");
		}
		if (!colours) sceGxmSetFrontFragmentProgramEnable(gxm, SCE_GXM_FRAGMENT_PROGRAM_ENABLED);
		forget();
	}
	void begin(const Pass &p) override
	{
		if (inPass) end();
		pass = p;
		inPass = true;
		opened = false; // with the first draw
		counts.passes++;
	}
	void end() override
	{
		if (!inPass) return;
		if (pass.colours == Begin::clear || (pass.depth && pass.depths == Begin::clear)) openPass();
		inPass = opened = false;
	}
	void viewport(Rect r) override
	{
		if (!opened) openPass();
		const float w = float(r.w) / 2, h = float(r.h) / 2;
		sceGxmSetViewport(gxm, float(r.x) + w, w, float(r.y) + h, -h, 0.5f, 0.5f);
	}
	void scissor(const Rect *r) override
	{
		if (!r) {
			cutKnown &= !cuts;
			cuts = false;
			return;
		}
		if (cuts && *r == cut) return;
		cuts = true;
		cut = *r;
		cutKnown = false;
	}
	void applyCut()
	{
		cutKnown = true;
		exact = nothing = false;
		if (!cuts) {
			sceGxmSetRegionClip(gxm, SCE_GXM_REGION_CLIP_NONE, 0, 0, 0, 0);
			return;
		}
		const int x0 = std::max(0, cut.x), y0 = std::max(0, cut.y), x1 = std::min(targetW, cut.x + cut.w), y1 = std::min(targetH, cut.y + cut.h);
		if ((nothing = x0 >= x1 || y0 >= y1)) return;
		sceGxmSetRegionClip(gxm, SCE_GXM_REGION_CLIP_OUTSIDE, unsigned(x0), unsigned(y0), unsigned(x1 - 1), unsigned(y1 - 1));
		exact = x0 % 32 || y0 % 32 || (x1 % 32 && x1 < targetW) || (y1 % 32 && y1 < targetH);
		const float e[] = {float(x0), float(y0), float(x1), float(y1)};
		memcpy(edges, e, sizeof e);
	}

	// ---- drawing
	void use(Pipeline p) override
	{
		if (pipe == p) return;
		pipe = p;
		counts.programs++;
	}
	void bind(int unit, Texture t) override
	{
		if (unit < UNITS) bound[unit] = t.n;
	}
	void vertices(int s, Buffer b, size_t at) override
	{
		slot[s].b = b;
		slot[s].at = at;
	}
	void indices(Buffer b, size_t at, bool w) override
	{
		index.b = b;
		index.at = at;
		wide = w;
	}
	bool tell(Prog &p, Code &c, int stage, bool anew) // the values of a stage
	{
		if (c.seen != p.change) {
			c.seen = p.change;
			for (Code::Place &x : c.places) {
				const Value &v = p.values[size_t(x.value)];
				if (x.seen == v.change) continue;
				x.seen = v.change;
				c.dirty = true;
				if (x.to.words) memcpy(c.buffer.data() + x.to.word, v.v.data(), std::min<size_t>(x.to.words, v.v.size()) * 4);
				else sceGxmSetUniformDataF(c.buffer.data(), x.to.param, 0, unsigned(v.v.size()), v.v.data());
			}
		}
		if (!c.bytes || (!anew && !c.dirty && told[stage] == &c)) return true;
		void *to = nullptr;
		int e = stage ? sceGxmReserveFragmentDefaultUniformBuffer(gxm, &to) : sceGxmReserveVertexDefaultUniformBuffer(gxm, &to);
		if (said(e, "values")) return told[stage] = nullptr, false;
		memcpy(to, c.buffer.data(), c.bytes);
		c.dirty = false;
		told[stage] = &c;
		return true;
	}
	bool ready(int first, bool wider)
	{
		if (!inPass || !pipe) return false;
		openPass();
		if (!scene) return false;
		if (!cutKnown) applyCut();
		if (nothing) return false;
		Pipe &x = pipelines[pipe.n];
		Prog &p = *programs[x.d.program.n];
		if (!x.vertex[wider] && !patchVertex(p, x, wider)) return false;
		if (!x.pixel[exact] && !patchPixel(p, x, exact)) return false;
		if (exact) set(p, p.uniforms.size(), edges, 4);
		Code &pixels = *p.pixels[exact];

		for (Code::Unit u : pixels.units) { // one that has none would stop the chip, and the console with it
			Tex *t = bound[u.ours] ? &textures[bound[u.ours]] : nullptr;
			if (t) t->used = now;
			const vgxTexture *v = t && t->t ? t->t : white;
			if (v->data == scene->colorData[0] && scene->texture) return false; // what it draws to
			if ((sentUnits >> u.unit & 1) && !memcmp(&sentTexture[u.unit], &v->gxm, sizeof v->gxm)) continue;
			said(sceGxmSetFragmentTexture(gxm, u.unit, &v->gxm), "a picture");
			sentTexture[u.unit] = v->gxm;
			sentUnits |= 1u << u.unit;
		}
		const bool newVertex = sentVertex != x.vertex[wider], newPixel = sentPixel != x.pixel[exact];
		if (newVertex) sceGxmSetVertexProgram(gxm, sentVertex = x.vertex[wider]);
		if (newPixel) sceGxmSetFragmentProgram(gxm, sentPixel = x.pixel[exact]);
		if (!tell(p, *x.code, 0, newVertex) || !tell(p, pixels, 1, newPixel)) return false;

		const void *from[3] = {};
		for (int i = 0; i < x.buffers; i++) {
			if (!slot[i].b) return false;
			Buf &b = buffers[slot[i].b.n];
			b.copies[b.now].used = now;
			from[i] = b.at() + slot[i].at + size_t(first) * x.d.layout.stride[i];
		}
		if (x.constants) from[x.buffers] = statics->constant;
		for (int i = 0; i < x.buffers + x.constants; i++)
			if (from[i] != sentStream[i]) sceGxmSetVertexStream(gxm, unsigned(i), sentStream[i] = from[i]);

		const bool points = x.shape == SCE_GXM_PRIMITIVE_POINTS;
		if (!known || x.depth != sentDepth) sceGxmSetFrontDepthFunc(gxm, sentDepth = x.depth);
		if (!known || x.d.depthWrite != sentWrite) sceGxmSetFrontDepthWriteEnable(gxm, (sentWrite = x.d.depthWrite) ? SCE_GXM_DEPTH_WRITE_ENABLED : SCE_GXM_DEPTH_WRITE_DISABLED);
		if (!known || x.cull != sentCull) sceGxmSetCullMode(gxm, sentCull = x.cull);
		if (!known || points != sentPoints) {
			const SceGxmPolygonMode m = (sentPoints = points) ? SCE_GXM_POLYGON_MODE_POINT : SCE_GXM_POLYGON_MODE_TRIANGLE_FILL;
			sceGxmSetFrontPolygonMode(gxm, m);
			sceGxmSetBackPolygonMode(gxm, m);
		}
		known = true;
		counts.draws++;
		return true;
	}
	void draw(int first, int count, int) override
	{
		const int most = 65535; // whole triangles
		for (; count > 0; first += most, count -= most)
			if (ready(first, false)) said(sceGxmDraw(gxm, pipelines[pipe.n].shape, SCE_GXM_INDEX_FORMAT_U16, numbers, unsigned(std::min(count, most))), "a draw");
	}
	void drawIndexed(int first, int count, int) override
	{
		if (count <= 0 || !index.b || !ready(0, wide)) return;
		Buf &b = buffers[index.b.n];
		b.copies[b.now].used = now;
		said(sceGxmDraw(gxm, pipelines[pipe.n].shape, wide ? SCE_GXM_INDEX_FORMAT_U32 : SCE_GXM_INDEX_FORMAT_U16, b.at() + index.at + size_t(first) * (wide ? 4 : 2), unsigned(count)), "a draw");
	}

	void resized(int, int) override {} // it never is
	void present() override
	{
		end();
		if (!shown) {
			begin(Pass());
			openPass();
			end();
		}
		vgxFrameEnd();
		vgxFrameBegin(); // waits for the last frame but one
		scene = nullptr;
		shown = false;
		now++;
		Ring &r = rings[now & 1];
		r.block = r.at = r.sum = 0;
		collect();
		counts = Stats();
	}
	Stats stats() const override
	{
		Stats s = counts;
		s.textures = textureCount;
		s.buffers = bufferCount;
		s.textureBytes = textureBytes;
		s.bufferBytes = bufferBytes;
		return s;
	}
};
GxmDevice *GxmDevice::only = nullptr;
} // namespace

std::unique_ptr<Device> openGxm(std::string &error)
{
	auto d = std::make_unique<GxmDevice>();
	if (const char *what = d->open()) {
		error = what;
		return nullptr;
	}
	return d;
}
} // namespace dgms::rhi

extern "C" {
// Every end of the program comes here, also those that leave out everything else. Right after it the heap is given back, with what the chip reads.
void __real__exit(int result);
void __wrap__exit(int result)
{
	if (auto *d = dgms::rhi::GxmDevice::only) d->stop();
	__real__exit(result);
}

// The last call of VitaGX before it shows a picture. Dialogs of the system, such as the keyboard, are drawn onto it here.
int __real_sceGxmPadHeartbeat(const SceGxmColorSurface *surface, SceGxmSyncObject *sync);
int __wrap_sceGxmPadHeartbeat(const SceGxmColorSurface *surface, SceGxmSyncObject *sync)
{
	SceCommonDialogUpdateParam p;
	memset(&p, 0, sizeof p);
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
