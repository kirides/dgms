// The thin layer over the graphics API of a system. What the engine draws with knows only this file.
//
// A backend is one class. It is written after what the narrowest of them need, so that none has to guess:
//   OpenGL 3.3, OpenGL ES 3.0 (and with it WebGL 2)   rhi/gl/
//   GXM of the PS Vita, with VitaGX   rhi/gxm/   blending is part of the program there: it comes with the Pipeline, not as a state of its own
//   Direct3D 11   the state objects come from the same Pipeline, a Pass is OMSetRenderTargets and a clear
// Chips of phones and of the Vita draw in tiles: what a picture begins with and whether its depth is kept is said once,
// at the beginning and at the end of a Pass, and a canvas is never cleared in between.
//
// Conventions: colours are not premultiplied by the backend, the first row of a texture is its upper one, clip space is that of OpenGL
// (y up, z from -1 to 1); a backend whose API differs changes the end of the vertex program (Caps::program).
#pragma once
#include <cstddef>
#include <cstdint>
#include <memory>
#include <string>
#include <vector>

namespace dgms::rhi {

enum class Format : uint8_t { none, r8, rg8, rgba8, rgb5a1, rgb10a2, rg11b10f, rgba16f, bc1, bc3, bc7, etc1, etc2, etc2a, astc4x4, astc6x6, astc8x8, depth16, depth24, depth24s8, depth32f, count };
struct FormatInfo {
	const char *name;       // as Lua calls it
	uint8_t bytes, block;   // bytes for a block of block x block px
	bool depth;
};
const FormatInfo &info(Format f);
size_t bytesOf(Format f, int w, int h);

template <class T> struct Id { // 0: none
	uint32_t n = 0;
	explicit operator bool() const { return n != 0; }
	bool operator==(const Id &) const = default;
};
using Texture = Id<struct TextureTag>;
using Buffer = Id<struct BufferTag>;
using Program = Id<struct ProgramTag>;
using Pipeline = Id<struct PipelineTag>;

struct TextureDesc {
	int w = 1, h = 1;
	Format format = Format::rgba8;
	int mips = 1, samples = 1;
	bool target = false, sampled = true;
	bool grows = false; // what write() adds later goes where no draw has read yet, so it need not wait for the chip
};
enum class Filter : uint8_t { nearest, linear };
enum class Mip : uint8_t { none, nearest, linear };
enum class Wrap : uint8_t { clamp, repeat, mirror };
struct Sampler {
	Filter min = Filter::linear, mag = Filter::linear;
	Mip mip = Mip::none;
	Wrap u = Wrap::clamp, v = Wrap::clamp;
	bool operator==(const Sampler &) const = default;
};

enum class Kind : uint8_t { vertex, index };
enum class Usage : uint8_t { fixed, changing, stream };

enum class Component : uint8_t { f32, u8n, s8n, u16n, s16n, u8, u16 };
struct Attribute {
	uint8_t location = 0, buffer = 0, size = 4;
	Component kind = Component::f32;
	uint16_t offset = 0;
	bool operator==(const Attribute &) const = default;
};
struct Layout { // what it leaves out reads as 0, 0, 0, 1, and as 1, 1, 1, 1 at COLOUR
	static constexpr int COLOUR = 2;
	Attribute at[8];
	uint8_t count = 0;
	uint16_t stride[2] = {0, 0};
	bool operator==(const Layout &) const = default;
};

enum class Factor : uint8_t { zero, one, srcAlpha, oneMinusSrcAlpha, dstColour, oneMinusSrcColour };
enum class Op : uint8_t { add, reverseSubtract, min, max };
struct Blend {
	bool on = true;
	Op rgb = Op::add, a = Op::add;
	Factor srcRgb = Factor::one, dstRgb = Factor::zero, srcA = Factor::one, dstA = Factor::zero;
	uint8_t mask = 15; // r 1, g 2, b 4, a 8
	bool operator==(const Blend &) const = default;
};
enum class Compare : uint8_t { always, less, lequal, equal, gequal, greater, notequal, never };
enum class Cull : uint8_t { none, back, front };
enum class Shape : uint8_t { triangles, strip, fan, points };

struct PipelineDesc {
	Program program;
	Layout layout;
	Blend blend;
	Compare depth = Compare::always;
	bool depthWrite = false;
	Cull cull = Cull::none;
	bool frontClockwise = false;
	Shape shape = Shape::triangles;
	Format colour = Format::rgba8, depthFormat = Format::none; // of the target: GXM and Direct3D want to know
	uint8_t samples = 1;
	bool operator==(const PipelineDesc &) const = default;
};

struct Uniform {
	enum Type : uint8_t { f, v2, v3, v4, m3, m4, i, texture } type = f;
	std::string name;
	int count = 1; // of an array
	int unit = -1; // of a texture
	int floats() const { static constexpr int n[] = {1, 2, 3, 4, 9, 16, 1, 0}; return n[type]; }
};

enum class Begin : uint8_t { keep, clear, drop }; // drop: nothing of it will be read
struct Pass {
	Texture colour, depth; // no colour: the window
	Begin colours = Begin::keep, depths = Begin::keep;
	float clear[4] = {0, 0, 0, 0}, clearDepth = 1;
	bool keepDepth = true; // after it
};
struct Rect {
	int x = 0, y = 0, w = 0, h = 0;
	bool operator==(const Rect &) const = default;
};

struct Caps {
	std::string api, version, vendor, device;
	std::string program;     // what a program begins with, vertex and fragment alike
	bool es = false;
	bool old = false;        // GLSL 1.00 only: attributes have names and no numbers there, see place()
	bool flipped = false;    // the rows of a canvas lie the other way round than those of the window
	int maxTexture = 0, maxSamples = 1;
	bool sampled[size_t(Format::count)] = {}, target[size_t(Format::count)] = {};
};

struct Stats {
	uint32_t draws = 0, passes = 0, programs = 0, textures = 0, buffers = 0;
	size_t textureBytes = 0, bufferBytes = 0;
};

class Device {
public:
	virtual ~Device() = default;
	virtual const Caps &caps() const = 0;

	virtual Texture texture(const TextureDesc &d) = 0;
	virtual void write(Texture t, int mip, Rect to, const void *px, size_t bytes) = 0; // compressed ones only whole
	virtual void mipmaps(Texture t) = 0;
	virtual void sampler(Texture t, const Sampler &s) = 0;
	virtual void read(Texture t, Rect from, void *rgba8) = 0; // no texture: the window. The upper row first
	virtual void drop(Texture t) = 0;

	virtual Buffer buffer(Kind kind, Usage usage, size_t bytes, const void *data) = 0;
	virtual void write(Buffer b, size_t at, const void *data, size_t bytes) = 0;
	virtual void drop(Buffer b) = 0;
	// For what is drawn once: puts it into a buffer that turns round, and says where it lies there
	virtual Buffer stream(Kind kind, const void *data, size_t bytes, size_t align, size_t &at) = 0;

	virtual Program program(const std::string &vertex, const std::string &fragment, std::string &error) = 0;
	virtual const std::vector<Uniform> &uniforms(Program p) = 0;
	virtual void drop(Program p) = 0;
	virtual Pipeline pipeline(const PipelineDesc &d) = 0; // the same one for the same description; goes with its program

	virtual void begin(const Pass &p) = 0;
	virtual void end() = 0;
	virtual void viewport(Rect r) = 0;
	virtual void scissor(const Rect *r) = 0; // from the upper left corner; nullptr: none
	virtual void use(Pipeline p) = 0;
	virtual void uniform(Program p, int which, const float *v, int count) = 0; // of uniforms(p); stays until it is set anew
	virtual void bind(int unit, Texture t) = 0;
	virtual void vertices(int slot, Buffer b, size_t at) = 0;
	virtual void indices(Buffer b, size_t at, bool wide) = 0;
	virtual void draw(int first, int count, int times = 1) = 0;
	virtual void drawIndexed(int first, int count, int times = 1) = 0;

	virtual void resized(int w, int h) = 0; // px of the window
	virtual void present() = 0;
	virtual Stats stats() const = 0; // the counts since the last present(), and what there is
};

// The number of an attribute by its name, for programs in which it has none: always the same one
int place(const std::string &name);
constexpr int PLACES = 16, CONSTANT = 3; // CONSTANT: "ConstantColor", one value for all corners, which looks like a uniform from outside

// What a backend needs of the window. SDL has it for all but the Vita
struct Window {
	void *(*load)(const char *name) = nullptr; // a function of OpenGL
	void (*swap)(void *of) = nullptr;
	void *of = nullptr;
	int w = 0, h = 0;
};
enum class Api { none, gl, gles, gxm, d3d11 };
std::unique_ptr<Device> open(Api api, const Window &w, std::string &error); // nullptr: not in this build, or it failed

} // namespace dgms::rhi
