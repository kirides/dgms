// OpenGL 3.3, OpenGL ES 3.0, and what vitaGL has of both (Caps::old). The game's textures are drawn in the order they come in: what costs is
// changing the state, so only what differs from before is handed on.
#include "rhi/rhi.h"
#include <SDL3/SDL_opengl.h>
#include <SDL3/SDL_opengl_glext.h>
#include <algorithm>
#include <cstdio>
#include <cstring>

#define FUNCTIONS(X) \
	X(PFNGLACTIVETEXTUREPROC, ActiveTexture) X(PFNGLATTACHSHADERPROC, AttachShader) X(PFNGLBINDATTRIBLOCATIONPROC, BindAttribLocation) \
	X(PFNGLBINDBUFFERPROC, BindBuffer) X(PFNGLBINDFRAMEBUFFERPROC, BindFramebuffer) X(PFNGLBINDRENDERBUFFERPROC, BindRenderbuffer) \
	X(PFNGLBINDVERTEXARRAYPROC, BindVertexArray) X(PFNGLBLENDEQUATIONSEPARATEPROC, BlendEquationSeparate) \
	X(PFNGLBLENDFUNCSEPARATEPROC, BlendFuncSeparate) X(PFNGLBLITFRAMEBUFFERPROC, BlitFramebuffer) X(PFNGLBUFFERDATAPROC, BufferData) \
	X(PFNGLBUFFERSUBDATAPROC, BufferSubData) X(PFNGLCHECKFRAMEBUFFERSTATUSPROC, CheckFramebufferStatus) X(PFNGLCOMPILESHADERPROC, CompileShader) \
	X(PFNGLCOMPRESSEDTEXIMAGE2DPROC, CompressedTexImage2D) X(PFNGLCREATEPROGRAMPROC, CreateProgram) X(PFNGLCREATESHADERPROC, CreateShader) \
	X(PFNGLDELETEBUFFERSPROC, DeleteBuffers) X(PFNGLDELETEFRAMEBUFFERSPROC, DeleteFramebuffers) X(PFNGLDELETEPROGRAMPROC, DeleteProgram) \
	X(PFNGLDELETERENDERBUFFERSPROC, DeleteRenderbuffers) X(PFNGLDELETESHADERPROC, DeleteShader) \
	X(PFNGLDISABLEVERTEXATTRIBARRAYPROC, DisableVertexAttribArray) X(PFNGLDRAWARRAYSINSTANCEDPROC, DrawArraysInstanced) \
	X(PFNGLDRAWELEMENTSINSTANCEDPROC, DrawElementsInstanced) X(PFNGLENABLEVERTEXATTRIBARRAYPROC, EnableVertexAttribArray) \
	X(PFNGLFRAMEBUFFERRENDERBUFFERPROC, FramebufferRenderbuffer) X(PFNGLFRAMEBUFFERTEXTURE2DPROC, FramebufferTexture2D) \
	X(PFNGLGENBUFFERSPROC, GenBuffers) X(PFNGLGENFRAMEBUFFERSPROC, GenFramebuffers) X(PFNGLGENRENDERBUFFERSPROC, GenRenderbuffers) \
	X(PFNGLGENVERTEXARRAYSPROC, GenVertexArrays) X(PFNGLGENERATEMIPMAPPROC, GenerateMipmap) X(PFNGLGETACTIVEUNIFORMPROC, GetActiveUniform) \
	X(PFNGLGETPROGRAMINFOLOGPROC, GetProgramInfoLog) X(PFNGLGETPROGRAMIVPROC, GetProgramiv) X(PFNGLGETSHADERINFOLOGPROC, GetShaderInfoLog) \
	X(PFNGLGETSHADERIVPROC, GetShaderiv) X(PFNGLGETSTRINGIPROC, GetStringi) X(PFNGLGETUNIFORMLOCATIONPROC, GetUniformLocation) \
	X(PFNGLINVALIDATEFRAMEBUFFERPROC, InvalidateFramebuffer) X(PFNGLLINKPROGRAMPROC, LinkProgram) X(PFNGLMAPBUFFERRANGEPROC, MapBufferRange) \
	X(PFNGLRENDERBUFFERSTORAGEPROC, RenderbufferStorage) X(PFNGLRENDERBUFFERSTORAGEMULTISAMPLEPROC, RenderbufferStorageMultisample) \
	X(PFNGLSHADERSOURCEPROC, ShaderSource) X(PFNGLUNIFORM1FVPROC, Uniform1fv) X(PFNGLUNIFORM1IPROC, Uniform1i) X(PFNGLUNIFORM1IVPROC, Uniform1iv) \
	X(PFNGLUNIFORM2FVPROC, Uniform2fv) X(PFNGLUNIFORM3FVPROC, Uniform3fv) X(PFNGLUNIFORM4FVPROC, Uniform4fv) \
	X(PFNGLUNIFORMMATRIX3FVPROC, UniformMatrix3fv) X(PFNGLUNIFORMMATRIX4FVPROC, UniformMatrix4fv) X(PFNGLUNMAPBUFFERPROC, UnmapBuffer) \
	X(PFNGLUSEPROGRAMPROC, UseProgram) X(PFNGLVERTEXATTRIB4FPROC, VertexAttrib4f) X(PFNGLVERTEXATTRIBPOINTERPROC, VertexAttribPointer)
// Those of OpenGL 1.1, which are not declared as types
#define OLD(X) \
	X(void, BindTexture, (GLenum, GLuint)) X(void, Clear, (GLbitfield)) X(void, ClearColor, (GLfloat, GLfloat, GLfloat, GLfloat)) \
	X(void, ColorMask, (GLboolean, GLboolean, GLboolean, GLboolean)) X(void, CullFace, (GLenum)) X(void, DeleteTextures, (GLsizei, const GLuint *)) \
	X(void, DepthFunc, (GLenum)) X(void, DepthMask, (GLboolean)) X(void, Disable, (GLenum)) X(void, DrawArrays, (GLenum, GLint, GLsizei)) \
	X(void, DrawElements, (GLenum, GLsizei, GLenum, const void *)) X(void, Enable, (GLenum)) X(void, FrontFace, (GLenum)) \
	X(void, GenTextures, (GLsizei, GLuint *)) X(GLenum, GetError, ()) X(void, GetIntegerv, (GLenum, GLint *)) X(const GLubyte *, GetString, (GLenum)) \
	X(void, PixelStorei, (GLenum, GLint)) X(void, ReadPixels, (GLint, GLint, GLsizei, GLsizei, GLenum, GLenum, void *)) \
	X(void, Scissor, (GLint, GLint, GLsizei, GLsizei)) \
	X(void, TexImage2D, (GLenum, GLint, GLint, GLsizei, GLsizei, GLint, GLenum, GLenum, const void *)) X(void, TexParameteri, (GLenum, GLenum, GLint)) \
	X(void, TexSubImage2D, (GLenum, GLint, GLint, GLint, GLsizei, GLsizei, GLenum, GLenum, const void *)) X(void, Viewport, (GLint, GLint, GLsizei, GLsizei))

namespace dgms::rhi {
namespace {

struct Gl {
#define X(T, n) T n = nullptr;
	FUNCTIONS(X)
#undef X
	PFNGLCLEARDEPTHFPROC ClearDepthf = nullptr;
	void(APIENTRY *ClearDepth)(double) = nullptr;
#define X(R, n, a) R(APIENTRY *n) a = nullptr;
	OLD(X)
#undef X
	// vitaGL has none of these two. Only canvases with several samples need the one, and the other only saves work
	static bool spare(const char *n) { return !strcmp(n, "glInvalidateFramebuffer") || !strcmp(n, "glRenderbufferStorageMultisample"); }
	const char *load(const Window &w)
	{
#define X(T, n) \
	if (!(n = reinterpret_cast<T>(w.load("gl" #n))) && !spare("gl" #n)) return "gl" #n;
		FUNCTIONS(X)
#undef X
#define X(R, n, a) \
	if (!(n = reinterpret_cast<R(APIENTRY *) a>(w.load("gl" #n)))) return "gl" #n;
		OLD(X)
#undef X
		ClearDepthf = reinterpret_cast<PFNGLCLEARDEPTHFPROC>(w.load("glClearDepthf"));
		ClearDepth = reinterpret_cast<void(APIENTRY *)(double)>(w.load("glClearDepth"));
		return nullptr;
	}
};

struct GlFormat {
	GLenum internal, format, type;
};
GlFormat glOf(Format f)
{
	switch (f) {
	case Format::r8: return {GL_R8, GL_RED, GL_UNSIGNED_BYTE};
	case Format::rg8: return {GL_RG8, GL_RG, GL_UNSIGNED_BYTE};
	case Format::rgba8: return {GL_RGBA8, GL_RGBA, GL_UNSIGNED_BYTE};
	case Format::rgb5a1: return {GL_RGB5_A1, GL_RGBA, GL_UNSIGNED_SHORT_5_5_5_1};
	case Format::rgb10a2: return {GL_RGB10_A2, GL_RGBA, GL_UNSIGNED_INT_2_10_10_10_REV};
	case Format::rg11b10f: return {GL_R11F_G11F_B10F, GL_RGB, GL_UNSIGNED_INT_10F_11F_11F_REV};
	case Format::rgba16f: return {GL_RGBA16F, GL_RGBA, GL_HALF_FLOAT};
	case Format::bc1: return {GL_COMPRESSED_RGBA_S3TC_DXT1_EXT, 0, 0};
	case Format::bc3: return {GL_COMPRESSED_RGBA_S3TC_DXT5_EXT, 0, 0};
	case Format::bc7: return {GL_COMPRESSED_RGBA_BPTC_UNORM, 0, 0};
	case Format::etc1: case Format::etc2: return {GL_COMPRESSED_RGB8_ETC2, 0, 0};
	case Format::etc2a: return {GL_COMPRESSED_RGBA8_ETC2_EAC, 0, 0};
	case Format::astc4x4: return {GL_COMPRESSED_RGBA_ASTC_4x4_KHR, 0, 0};
	case Format::astc6x6: return {GL_COMPRESSED_RGBA_ASTC_6x6_KHR, 0, 0};
	case Format::astc8x8: return {GL_COMPRESSED_RGBA_ASTC_8x8_KHR, 0, 0};
	case Format::depth16: return {GL_DEPTH_COMPONENT16, GL_DEPTH_COMPONENT, GL_UNSIGNED_SHORT};
	case Format::depth24: return {GL_DEPTH_COMPONENT24, GL_DEPTH_COMPONENT, GL_UNSIGNED_INT};
	case Format::depth24s8: return {GL_DEPTH24_STENCIL8, GL_DEPTH_STENCIL, GL_UNSIGNED_INT_24_8};
	case Format::depth32f: return {GL_DEPTH_COMPONENT32F, GL_DEPTH_COMPONENT, GL_FLOAT};
	default: return {0, 0, 0};
	}
}

template <class T> struct Slots {
	std::vector<T> all{1};
	std::vector<uint32_t> free;
	uint32_t add(T t)
	{
		if (free.empty()) {
			all.push_back(std::move(t));
			return uint32_t(all.size() - 1);
		}
		uint32_t n = free.back();
		free.pop_back();
		all[n] = std::move(t);
		return n;
	}
	void drop(uint32_t n)
	{
		all[n] = T();
		free.push_back(n);
	}
	T &operator[](uint32_t n) { return all[n]; }
};

struct Tex {
	TextureDesc d;
	GLuint name = 0, render = 0; // render: the px that are drawn to where there are several for each
	size_t bytes = 0;
	int levels = 1;
};
struct Buf {
	GLuint name = 0;
	size_t bytes = 0;
	Kind kind = Kind::vertex;
};
struct Prog {
	GLuint name = 0;
	std::vector<Uniform> uniforms;
	std::vector<GLint> places;
	std::vector<uint32_t> pipelines;
	float constant[4] = {1, 1, 1, 1}; // Caps::old
};
struct Frame {
	GLuint colour, depth, name, resolve;
	uint32_t c, d;
};

class GlDevice final : public Device {
	Gl gl;
	Window window;
	Caps caps_;
	Slots<Tex> textures;
	Slots<Buf> buffers;
	Slots<Prog> programs;
	Slots<PipelineDesc> pipelines;
	std::vector<Frame> frames;
	Stats counts, last;
	size_t textureBytes = 0, bufferBytes = 0;
	uint32_t textureCount = 0, bufferCount = 0;
	GLuint vao = 0;

	// what is set
	PipelineDesc now;
	Pipeline used;
	GLuint program_ = 0, unitTex[8] = {}, arrayBuffer = 0, elementBuffer = 0;
	int unit = 0;
	unsigned enabled = 0;
	Pass pass;
	bool inPass = false;
	Rect cut;
	bool cuts = false;
	struct {
		Buffer b;
		size_t at = 0;
	} slot[2], index;
	bool wide = false, pointers = true;
	int targetW = 0, targetH = 0;

	struct Ring {
		GLuint name[3] = {};
		Buffer id[3];
		size_t size = 0, at = 0;
		int turn = 0;
	} rings[2];
	static constexpr int FRESH = 8;
	Buffer fresh[2][FRESH];

public:
	const char *open(bool es, const Window &w)
	{
		window = w;
		if (const char *missing = gl.load(w)) return missing;
		if (!gl.ClearDepth && !gl.ClearDepthf) return "glClearDepth";
		auto text = [&](GLenum e) { const GLubyte *s = gl.GetString(e); return std::string(s ? reinterpret_cast<const char *>(s) : "?"); };
		caps_.api = es ? "OpenGL ES" : "OpenGL";
		caps_.version = text(GL_VERSION);
		caps_.vendor = text(GL_VENDOR);
		caps_.device = text(GL_RENDERER);
		caps_.es = es;
		caps_.flipped = true;
		caps_.old = caps_.version.find("VitaGL") != std::string::npos;
		caps_.program = es ? "#version 300 es\n" : "#version 330 core\n";
		GLint n = 0;
		gl.GetIntegerv(GL_MAX_TEXTURE_SIZE, &n);
		caps_.maxTexture = n;
		if (gl.RenderbufferStorageMultisample) {
			gl.GetIntegerv(GL_MAX_SAMPLES, &n);
			caps_.maxSamples = n;
		}
		gl.GetIntegerv(GL_NUM_EXTENSIONS, &n);
		bool s3tc = false, bptc = false, astc = false, etc = es, floats = !es, writes = !es;
		for (GLint i = 0; i < n; i++) {
			const char *e = reinterpret_cast<const char *>(gl.GetStringi(GL_EXTENSIONS, GLuint(i)));
			s3tc |= strstr(e, "texture_compression_s3tc") || strstr(e, "texture_compression_dxt1");
			bptc |= strstr(e, "texture_compression_bptc") != nullptr;
			astc |= strstr(e, "texture_compression_astc_ldr") != nullptr;
			etc |= strstr(e, "ES3_compatibility") != nullptr;
			floats |= strstr(e, "EXT_color_buffer_float") != nullptr;
			writes |= strstr(e, "sRGB_write_control") != nullptr;
		}
		for (Format f : {Format::r8, Format::rg8, Format::rgba8, Format::rgb5a1, Format::rgb10a2, Format::rg11b10f, Format::rgba16f, Format::depth16, Format::depth24, Format::depth24s8, Format::depth32f})
			caps_.sampled[size_t(f)] = caps_.target[size_t(f)] = true;
		caps_.target[size_t(Format::rg11b10f)] = caps_.target[size_t(Format::rgba16f)] = floats;
		caps_.sampled[size_t(Format::bc1)] = caps_.sampled[size_t(Format::bc3)] = s3tc;
		caps_.sampled[size_t(Format::bc7)] = bptc;
		caps_.sampled[size_t(Format::etc1)] = caps_.sampled[size_t(Format::etc2)] = caps_.sampled[size_t(Format::etc2a)] = etc;
		if (caps_.old) { // what glTexImage2D knows there, and what can be drawn to
			for (Format f : {Format::rgb10a2, Format::rg11b10f, Format::depth16, Format::depth24, Format::depth24s8, Format::depth32f, Format::etc1, Format::etc2, Format::etc2a}) caps_.sampled[size_t(f)] = false;
			for (Format f : {Format::rg8, Format::rgb5a1, Format::rgb10a2, Format::rg11b10f}) caps_.target[size_t(f)] = false;
			caps_.target[size_t(Format::rgba16f)] = true;
		}
		caps_.sampled[size_t(Format::astc4x4)] = caps_.sampled[size_t(Format::astc6x6)] = caps_.sampled[size_t(Format::astc8x8)] = astc;
		gl.GenVertexArrays(1, &vao);
		gl.BindVertexArray(vao);
		gl.PixelStorei(GL_UNPACK_ALIGNMENT, 1);
		gl.PixelStorei(GL_PACK_ALIGNMENT, 1);
		gl.Disable(GL_DITHER);
		if (writes) gl.Disable(0x8DB9); // GL_FRAMEBUFFER_SRGB: ES else turns the colours lighter where the window has such a surface
		if (!es) gl.Enable(GL_MULTISAMPLE);
		gl.Enable(GL_BLEND);
		gl.DepthFunc(GL_ALWAYS);
		gl.DepthMask(GL_FALSE);
		now.blend = Blend();
		gl.BlendFuncSeparate(GL_ONE, GL_ZERO, GL_ONE, GL_ZERO);
		for (GLuint i = 0; i < places(); i++) rest(i);
		if (caps_.old) while (gl.GetError()) {} // it has not all of what was asked for above
		return nullptr;
	}
	const Caps &caps() const override { return caps_; }

	// ---- textures
	void bindTo(int u, GLuint name)
	{
		if (unitTex[u] == name) return;
		if (unit != u) gl.ActiveTexture(GL_TEXTURE0 + GLenum(unit = u));
		gl.BindTexture(GL_TEXTURE_2D, unitTex[u] = name);
	}
	void hold(GLuint name) // to change it
	{
		bindTo(7, name);
		if (unit != 7) gl.ActiveTexture(GL_TEXTURE0 + GLenum(unit = 7));
	}
	Texture texture(const TextureDesc &d) override
	{
		Tex t;
		t.d = d;
		t.d.samples = std::min(std::max(1, d.samples), caps_.maxSamples);
		GlFormat f = glOf(d.format);
		t.levels = std::max(1, d.mips);
		if (d.sampled) {
			gl.GenTextures(1, &t.name);
			hold(t.name);
			if (f.format)
				for (int m = 0; m < t.levels; m++) gl.TexImage2D(GL_TEXTURE_2D, m, GLint(f.internal), std::max(1, d.w >> m), std::max(1, d.h >> m), 0, f.format, f.type, nullptr);
			if (!caps_.old) gl.TexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MAX_LEVEL, t.levels - 1);
			set(Sampler());
			for (int m = 0; m < t.levels; m++) t.bytes += bytesOf(d.format, std::max(1, d.w >> m), std::max(1, d.h >> m));
		}
		if (!d.sampled || t.d.samples > 1) {
			gl.GenRenderbuffers(1, &t.render);
			gl.BindRenderbuffer(GL_RENDERBUFFER, t.render);
			if (t.d.samples > 1)
				gl.RenderbufferStorageMultisample(GL_RENDERBUFFER, t.d.samples, f.internal, d.w, d.h);
			else
				gl.RenderbufferStorage(GL_RENDERBUFFER, f.internal, d.w, d.h);
			t.bytes += bytesOf(d.format, d.w, d.h) * size_t(t.d.samples);
		}
		textureBytes += t.bytes;
		textureCount++;
		return {textures.add(t)};
	}
	void write(Texture id, int mip, Rect to, const void *px, size_t bytes) override
	{
		Tex &t = textures[id.n];
		GlFormat f = glOf(t.d.format);
		hold(t.name);
		if (f.format)
			gl.TexSubImage2D(GL_TEXTURE_2D, mip, to.x, to.y, to.w, to.h, f.format, f.type, px);
		else
			gl.CompressedTexImage2D(GL_TEXTURE_2D, mip, f.internal, to.w, to.h, 0, GLsizei(bytes), px);
	}
	void mipmaps(Texture id) override
	{
		hold(textures[id.n].name);
		gl.GenerateMipmap(GL_TEXTURE_2D);
	}
	void set(const Sampler &s)
	{
		GLint min = s.min == Filter::linear ? GL_LINEAR : GL_NEAREST;
		if (s.mip == Mip::nearest) min = s.min == Filter::linear ? GL_LINEAR_MIPMAP_NEAREST : GL_NEAREST_MIPMAP_NEAREST;
		if (s.mip == Mip::linear) min = s.min == Filter::linear ? GL_LINEAR_MIPMAP_LINEAR : GL_NEAREST_MIPMAP_LINEAR;
		auto wrap = [](Wrap w) { return w == Wrap::clamp ? GL_CLAMP_TO_EDGE : w == Wrap::repeat ? GL_REPEAT : GL_MIRRORED_REPEAT; };
		gl.TexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MIN_FILTER, min);
		gl.TexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MAG_FILTER, s.mag == Filter::linear ? GL_LINEAR : GL_NEAREST);
		gl.TexParameteri(GL_TEXTURE_2D, GL_TEXTURE_WRAP_S, wrap(s.u));
		gl.TexParameteri(GL_TEXTURE_2D, GL_TEXTURE_WRAP_T, wrap(s.v));
	}
	void sampler(Texture id, const Sampler &s) override
	{
		if (!textures[id.n].name) return;
		hold(textures[id.n].name);
		set(s);
	}
	void read(Texture id, Rect r, void *out) override
	{
		if (id) {
			Frame &f = frame(id, {});
			gl.BindFramebuffer(GL_FRAMEBUFFER, f.resolve ? f.resolve : f.name);
			gl.ReadPixels(r.x, r.y, r.w, r.h, GL_RGBA, GL_UNSIGNED_BYTE, out);
		} else {
			gl.BindFramebuffer(GL_FRAMEBUFFER, 0);
			gl.ReadPixels(r.x, window.h - r.y - r.h, r.w, r.h, GL_RGBA, GL_UNSIGNED_BYTE, out);
			size_t row = size_t(r.w) * 4;
			std::vector<char> line(row);
			char *p = static_cast<char *>(out);
			for (int y = 0; y < r.h / 2; y++) {
				char *a = p + size_t(y) * row, *b = p + size_t(r.h - 1 - y) * row;
				memcpy(line.data(), a, row);
				memcpy(a, b, row);
				memcpy(b, line.data(), row);
			}
		}
	}
	void drop(Texture id) override
	{
		if (!id) return;
		Tex &t = textures[id.n];
		for (size_t i = frames.size(); i-- > 0;)
			if (frames[i].c == id.n || frames[i].d == id.n) {
				gl.DeleteFramebuffers(1, &frames[i].name);
				if (frames[i].resolve) gl.DeleteFramebuffers(1, &frames[i].resolve);
				frames.erase(frames.begin() + long(i));
			}
		for (GLuint &u : unitTex)
			if (u == t.name) u = 0;
		if (t.name) gl.DeleteTextures(1, &t.name);
		if (t.render) gl.DeleteRenderbuffers(1, &t.render);
		textureBytes -= t.bytes;
		textureCount--;
		textures.drop(id.n);
	}

	// ---- buffers
	void array(GLuint name)
	{
		if (arrayBuffer != name) gl.BindBuffer(GL_ARRAY_BUFFER, arrayBuffer = name);
	}
	void elements(GLuint name)
	{
		if (elementBuffer != name) gl.BindBuffer(GL_ELEMENT_ARRAY_BUFFER, elementBuffer = name);
	}
	GLenum take(const Buf &b)
	{
		if (b.kind == Kind::vertex) {
			array(b.name);
			return GL_ARRAY_BUFFER;
		}
		elements(b.name);
		return GL_ELEMENT_ARRAY_BUFFER;
	}
	Buffer buffer(Kind kind, Usage usage, size_t bytes, const void *data) override
	{
		Buf b;
		b.kind = kind;
		b.bytes = bytes;
		gl.GenBuffers(1, &b.name);
		gl.BufferData(take(b), GLsizeiptr(bytes), data, usage == Usage::fixed ? GL_STATIC_DRAW : usage == Usage::changing ? GL_DYNAMIC_DRAW : GL_STREAM_DRAW);
		bufferBytes += bytes;
		bufferCount++;
		return {buffers.add(b)};
	}
	void write(Buffer id, size_t at, const void *data, size_t bytes) override { gl.BufferSubData(take(buffers[id.n]), GLintptr(at), GLsizeiptr(bytes), data); }
	void drop(Buffer id) override
	{
		if (!id) return;
		Buf &b = buffers[id.n];
		if (arrayBuffer == b.name) arrayBuffer = 0;
		if (elementBuffer == b.name) elementBuffer = 0;
		for (auto &s : slot)
			if (s.b == id) s.b = {}, pointers = true;
		if (index.b == id) index.b = {};
		gl.DeleteBuffers(1, &b.name);
		bufferBytes -= b.bytes;
		bufferCount--;
		buffers.drop(id.n);
	}
	Buffer stream(Kind kind, const void *data, size_t bytes, size_t align, size_t &at) override
	{
		Ring &r = rings[size_t(kind)];
		if (caps_.es) { // a new piece of memory each time: with a mapped one the Adreno 306 waits in UnmapBuffer until the chip is done, 14 ms a picture
			Buffer &b = fresh[size_t(kind)][r.turn = (r.turn + 1) % FRESH];
			if (!b) b = buffer(kind, Usage::stream, bytes, nullptr);
			Buf &to = buffers[b.n];
			bufferBytes += bytes - to.bytes;
			to.bytes = bytes;
			gl.BufferData(take(to), GLsizeiptr(bytes), data, GL_STREAM_DRAW);
			at = 0;
			return b;
		}
		r.at = (r.at + align - 1) / align * align;
		if (r.at + bytes > r.size) { // full: the next one, which the chip has long read
			if (bytes > r.size || r.size == 0) {
				for (Buffer &b : r.id) drop(b);
				r.size = std::max(bytes * 2, size_t(kind == Kind::vertex ? 1 << 20 : 1 << 18));
				for (Buffer &b : r.id) b = buffer(kind, Usage::stream, r.size, nullptr);
			}
			r.turn = (r.turn + 1) % 3;
			r.at = 0;
		}
		Buf &b = buffers[r.id[r.turn].n];
		GLenum target = take(b);
		GLbitfield how = GL_MAP_WRITE_BIT | (r.at == 0 ? GL_MAP_INVALIDATE_BUFFER_BIT : GL_MAP_UNSYNCHRONIZED_BIT | GL_MAP_INVALIDATE_RANGE_BIT);
		if (void *p = gl.MapBufferRange(target, GLintptr(r.at), GLsizeiptr(bytes), how)) {
			memcpy(p, data, bytes);
			gl.UnmapBuffer(target);
		}
		at = r.at;
		r.at += bytes;
		return r.id[r.turn];
	}

	// ---- programs
	GLuint stage(GLenum kind, const std::string &text, std::string &error)
	{
		GLuint s = gl.CreateShader(kind);
		const char *p = text.c_str();
		gl.ShaderSource(s, 1, &p, nullptr);
		gl.CompileShader(s);
		GLint ok = 0;
		gl.GetShaderiv(s, GL_COMPILE_STATUS, &ok);
		if (ok) return s;
		char log[2048] = "";
		gl.GetShaderInfoLog(s, sizeof log, nullptr, log);
		error = std::string(kind == GL_VERTEX_SHADER ? "vertex: " : "pixel: ") + log;
		gl.DeleteShader(s);
		return 0;
	}
	Program program(const std::string &vertex, const std::string &fragment, std::string &error) override
	{
		GLuint v = stage(GL_VERTEX_SHADER, vertex, error), f = v ? stage(GL_FRAGMENT_SHADER, fragment, error) : 0;
		if (!f) {
			if (v) gl.DeleteShader(v);
			return {};
		}
		Prog p;
		p.name = gl.CreateProgram();
		gl.AttachShader(p.name, v);
		gl.AttachShader(p.name, f);
		if (caps_.old) // attribute vec4 Name;
			for (size_t at = 0; (at = vertex.find("attribute ", at)) != std::string::npos;) {
				size_t name = vertex.find_first_of(" \n", at += 10), end = vertex.find_first_of(";\n", at);
				if (name < end && end != std::string::npos && vertex[end] == ';') {
					std::string s = vertex.substr(name + 1, end - name - 1);
					gl.BindAttribLocation(p.name, GLuint(place(s)), s.c_str());
				}
			}
		gl.LinkProgram(p.name);
		gl.DeleteShader(v);
		gl.DeleteShader(f);
		GLint ok = 0, n = 0;
		gl.GetProgramiv(p.name, GL_LINK_STATUS, &ok);
		if (!ok) {
			char log[2048] = "";
			gl.GetProgramInfoLog(p.name, sizeof log, nullptr, log);
			error = std::string("link: ") + log;
			if (caps_.old)
				for (GLuint s : {v, f}) { // which are only compiled now
					*log = 0;
					gl.GetShaderInfoLog(s, sizeof log, nullptr, log);
					error += log;
				}
			gl.DeleteProgram(p.name);
			return {};
		}
		if (program_ != p.name) gl.UseProgram(program_ = p.name);
		used = {};
		gl.GetProgramiv(p.name, GL_ACTIVE_UNIFORMS, &n);
		int units = 0;
		for (GLint i = 0; i < n; i++) {
			char name[256];
			GLint size = 0;
			GLenum type = 0;
			gl.GetActiveUniform(p.name, GLuint(i), sizeof name, nullptr, &size, &type, name);
			Uniform u;
			GLint place = gl.GetUniformLocation(p.name, name);
			u.name = name;
			if (size_t b = u.name.find('['); b != std::string::npos) u.name.resize(b);
			u.count = size;
			if (std::any_of(p.uniforms.begin(), p.uniforms.end(), [&](const Uniform &o) { return o.name == u.name; })) continue; // vitaGL tells those of both parts
			switch (type) {
			case GL_FLOAT: u.type = Uniform::f; break;
			case GL_FLOAT_VEC2: u.type = Uniform::v2; break;
			case GL_FLOAT_VEC3: u.type = Uniform::v3; break;
			case GL_FLOAT_VEC4: u.type = Uniform::v4; break;
			case GL_FLOAT_MAT3: u.type = Uniform::m3; break;
			case GL_FLOAT_MAT4: u.type = Uniform::m4; break;
			case GL_SAMPLER_2D: u.type = Uniform::texture; break;
			default: u.type = Uniform::i;
			}
			if (u.type == Uniform::texture) {
				u.unit = u.name == "MainTex" ? 0 : ++units;
				gl.Uniform1i(place, u.unit);
			}
			p.uniforms.push_back(u);
			p.places.push_back(place);
		}
		if (caps_.old) {
			Uniform u;
			u.type = Uniform::v4;
			u.name = "ConstantColor";
			p.uniforms.push_back(u);
			p.places.push_back(AS_ATTRIBUTE);
		}
		return {programs.add(p)};
	}
	const std::vector<Uniform> &uniforms(Program p) override { return programs[p.n].uniforms; }
	void drop(Program id) override
	{
		if (!id) return;
		Prog &p = programs[id.n];
		if (program_ == p.name) gl.UseProgram(program_ = 0);
		for (uint32_t n : p.pipelines) {
			if (used.n == n) used = {};
			pipelines.drop(n);
		}
		gl.DeleteProgram(p.name);
		programs.drop(id.n);
	}
	Pipeline pipeline(const PipelineDesc &d) override
	{
		Prog &p = programs[d.program.n];
		for (uint32_t n : p.pipelines)
			if (pipelines[n] == d) return {n};
		uint32_t n = pipelines.add(d);
		p.pipelines.push_back(n);
		return {n};
	}
	void uniform(Program id, int which, const float *v, int count) override
	{
		Prog &p = programs[id.n];
		if (p.places[size_t(which)] == AS_ATTRIBUTE) {
			memcpy(p.constant, v, sizeof p.constant);
			return;
		}
		if (program_ != p.name) {
			gl.UseProgram(program_ = p.name);
			used = {};
		}
		GLint at = p.places[size_t(which)];
		switch (p.uniforms[size_t(which)].type) {
		case Uniform::f: gl.Uniform1fv(at, count, v); break;
		case Uniform::v2: gl.Uniform2fv(at, count, v); break;
		case Uniform::v3: gl.Uniform3fv(at, count, v); break;
		case Uniform::v4: gl.Uniform4fv(at, count, v); break;
		case Uniform::m3: gl.UniformMatrix3fv(at, count, GL_FALSE, v); break;
		case Uniform::m4: gl.UniformMatrix4fv(at, count, GL_FALSE, v); break;
		case Uniform::i: gl.Uniform1i(at, GLint(*v)); break;
		case Uniform::texture: break;
		}
	}

	// ---- drawing
	Frame &frame(Texture c, Texture d)
	{
		for (Frame &f : frames)
			if (f.c == c.n && f.d == d.n) return f;
		Frame f{};
		f.c = c.n;
		f.d = d.n;
		Tex &t = textures[c.n];
		gl.GenFramebuffers(1, &f.name);
		gl.BindFramebuffer(GL_FRAMEBUFFER, f.name);
		if (t.render)
			gl.FramebufferRenderbuffer(GL_FRAMEBUFFER, GL_COLOR_ATTACHMENT0, GL_RENDERBUFFER, t.render);
		else
			gl.FramebufferTexture2D(GL_FRAMEBUFFER, GL_COLOR_ATTACHMENT0, GL_TEXTURE_2D, t.name, 0);
		if (d) {
			Tex &z = textures[d.n];
			GLenum to = z.d.format == Format::depth24s8 ? GL_DEPTH_STENCIL_ATTACHMENT : GL_DEPTH_ATTACHMENT;
			if (z.render)
				gl.FramebufferRenderbuffer(GL_FRAMEBUFFER, to, GL_RENDERBUFFER, z.render);
			else
				gl.FramebufferTexture2D(GL_FRAMEBUFFER, to, GL_TEXTURE_2D, z.name, 0);
		}
		if (GLenum s = gl.CheckFramebufferStatus(GL_FRAMEBUFFER); s != GL_FRAMEBUFFER_COMPLETE) fprintf(stderr, "OpenGL: a canvas is not complete: 0x%x\n", s);
		if (t.render && t.name) {
			gl.GenFramebuffers(1, &f.resolve);
			gl.BindFramebuffer(GL_FRAMEBUFFER, f.resolve);
			gl.FramebufferTexture2D(GL_FRAMEBUFFER, GL_COLOR_ATTACHMENT0, GL_TEXTURE_2D, t.name, 0);
		}
		frames.push_back(f);
		return frames.back();
	}
	void begin(const Pass &p) override
	{
		if (inPass) end();
		pass = p;
		inPass = true;
		counts.passes++;
		if (p.colour) {
			gl.BindFramebuffer(GL_FRAMEBUFFER, frame(p.colour, p.depth).name);
			targetW = textures[p.colour.n].d.w;
			targetH = textures[p.colour.n].d.h;
		} else {
			gl.BindFramebuffer(GL_FRAMEBUFFER, 0);
			targetW = window.w;
			targetH = window.h;
		}
		GLbitfield what = 0;
		if (p.colours == Begin::clear) {
			gl.ClearColor(p.clear[0], p.clear[1], p.clear[2], p.clear[3]);
			what |= GL_COLOR_BUFFER_BIT;
			if (now.blend.mask != 15) {
				gl.ColorMask(1, 1, 1, 1);
				now.blend.mask = 15;
				used = {};
			}
		}
		if (p.depth && p.depths == Begin::clear) {
			if (caps_.es || !gl.ClearDepth) gl.ClearDepthf(p.clearDepth);
			else gl.ClearDepth(double(p.clearDepth));
			what |= GL_DEPTH_BUFFER_BIT;
			if (!now.depthWrite) {
				gl.DepthMask(GL_TRUE);
				now.depthWrite = true;
				used = {};
			}
		}
		if (cuts) gl.Disable(GL_SCISSOR_TEST);
		cuts = false;
		if (what) gl.Clear(what);
		gl.Viewport(0, 0, targetW, targetH);
	}
	void end() override
	{
		if (!inPass) return;
		inPass = false;
		if (!pass.colour) return;
		Frame &f = frame(pass.colour, pass.depth);
		if (f.resolve) {
			gl.BindFramebuffer(GL_READ_FRAMEBUFFER, f.name);
			gl.BindFramebuffer(GL_DRAW_FRAMEBUFFER, f.resolve);
			if (cuts) gl.Disable(GL_SCISSOR_TEST), cuts = false;
			gl.BlitFramebuffer(0, 0, targetW, targetH, 0, 0, targetW, targetH, GL_COLOR_BUFFER_BIT, GL_NEAREST);
		}
		if (pass.depth && !pass.keepDepth) {
			GLenum z = textures[pass.depth.n].d.format == Format::depth24s8 ? GL_DEPTH_STENCIL_ATTACHMENT : GL_DEPTH_ATTACHMENT;
			gl.BindFramebuffer(GL_FRAMEBUFFER, f.name);
			if (gl.InvalidateFramebuffer) gl.InvalidateFramebuffer(GL_FRAMEBUFFER, 1, &z);
		}
	}
	int fromBelow(int y, int h) const { return pass.colour ? y : targetH - y - h; }
	void viewport(Rect r) override { gl.Viewport(r.x, fromBelow(r.y, r.h), r.w, r.h); }
	void scissor(const Rect *r) override
	{
		if (!r) {
			if (cuts) gl.Disable(GL_SCISSOR_TEST);
			cuts = false;
			return;
		}
		if (!cuts) gl.Enable(GL_SCISSOR_TEST);
		else if (*r == cut) return;
		cuts = true;
		cut = *r;
		gl.Scissor(r->x, fromBelow(r->y, r->h), r->w, r->h);
	}
	void rest(GLuint i) { i == Layout::COLOUR || (caps_.old && i == CONSTANT) ? gl.VertexAttrib4f(i, 1, 1, 1, 1) : gl.VertexAttrib4f(i, 0, 0, 0, 1); }
	void use(Pipeline id) override
	{
		if (used == id) return;
		used = id;
		counts.programs++;
		const PipelineDesc &d = pipelines[id.n];
		GLuint name = programs[d.program.n].name;
		if (program_ != name) gl.UseProgram(program_ = name);
		if (!(d.blend == now.blend)) {
			static const GLenum factor[] = {GL_ZERO, GL_ONE, GL_SRC_ALPHA, GL_ONE_MINUS_SRC_ALPHA, GL_DST_COLOR, GL_ONE_MINUS_SRC_COLOR};
			static const GLenum op[] = {GL_FUNC_ADD, GL_FUNC_REVERSE_SUBTRACT, GL_MIN, GL_MAX};
			const Blend &b = d.blend, &n = now.blend;
			if (b.on != n.on) b.on ? gl.Enable(GL_BLEND) : gl.Disable(GL_BLEND);
			if (b.rgb != n.rgb || b.a != n.a) gl.BlendEquationSeparate(op[size_t(b.rgb)], op[size_t(b.a)]);
			gl.BlendFuncSeparate(factor[size_t(b.srcRgb)], factor[size_t(b.dstRgb)], factor[size_t(b.srcA)], factor[size_t(b.dstA)]);
			if (b.mask != n.mask) gl.ColorMask(b.mask & 1, b.mask >> 1 & 1, b.mask >> 2 & 1, b.mask >> 3 & 1);
		}
		static const GLenum compare[] = {GL_ALWAYS, GL_LESS, GL_LEQUAL, GL_EQUAL, GL_GEQUAL, GL_GREATER, GL_NOTEQUAL, GL_NEVER};
		bool wants = d.depth != Compare::always || d.depthWrite, has = now.depth != Compare::always || now.depthWrite;
		if (wants != depthTest) (depthTest = wants) ? gl.Enable(GL_DEPTH_TEST) : gl.Disable(GL_DEPTH_TEST);
		(void)has;
		if (d.depth != now.depth) gl.DepthFunc(compare[size_t(d.depth)]);
		if (d.depthWrite != now.depthWrite) gl.DepthMask(d.depthWrite);
		if (d.cull != now.cull) {
			if (d.cull == Cull::none) gl.Disable(GL_CULL_FACE);
			else {
				if (now.cull == Cull::none) gl.Enable(GL_CULL_FACE);
				gl.CullFace(d.cull == Cull::back ? GL_BACK : GL_FRONT);
			}
		}
		if (d.frontClockwise != now.frontClockwise) gl.FrontFace(d.frontClockwise ? GL_CW : GL_CCW);
		if (!(d.layout == now.layout)) pointers = true;
		now = d;
	}
	bool depthTest = false;
	void bind(int u, Texture t) override { bindTo(u, textures[t.n].name); }
	void vertices(int s, Buffer b, size_t at) override
	{
		if (slot[s].b == b && slot[s].at == at) return;
		slot[s].b = b;
		slot[s].at = at;
		pointers = true;
	}
	void indices(Buffer b, size_t at, bool w) override
	{
		index.b = b;
		index.at = at;
		wide = w;
	}
	static constexpr GLint AS_ATTRIBUTE = -2;
	float constant[4] = {1, 1, 1, 1}; // as the attribute has it now
	GLuint places() const { return caps_.old ? GLuint(PLACES) : 8; }
	void ready()
	{
		counts.draws++;
		if (caps_.old) {
			const float *c = programs[now.program.n].constant;
			if (memcmp(c, constant, sizeof constant)) {
				memcpy(constant, c, sizeof constant);
				gl.VertexAttrib4f(CONSTANT, c[0], c[1], c[2], c[3]);
			}
		}
		if (!pointers) return;
		pointers = false;
		static const GLenum type[] = {GL_FLOAT, GL_UNSIGNED_BYTE, GL_BYTE, GL_UNSIGNED_SHORT, GL_SHORT, GL_UNSIGNED_BYTE, GL_UNSIGNED_SHORT};
		unsigned on = 0;
		for (int i = 0; i < now.layout.count; i++) {
			const Attribute &a = now.layout.at[i];
			if (!slot[a.buffer].b) continue;
			array(buffers[slot[a.buffer].b.n].name);
			bool norm = a.kind >= Component::u8n && a.kind <= Component::s16n;
			gl.VertexAttribPointer(a.location, a.size, type[size_t(a.kind)], norm, now.layout.stride[a.buffer], reinterpret_cast<const void *>(slot[a.buffer].at + a.offset));
			on |= 1u << a.location;
		}
		for (GLuint i = 0; i < places(); i++) {
			if ((on ^ enabled) >> i & 1) {
				if (on >> i & 1) gl.EnableVertexAttribArray(i);
				else {
					gl.DisableVertexAttribArray(i);
					rest(i);
				}
			}
		}
		enabled = on;
	}
	GLenum shape() const
	{
		static const GLenum all[] = {GL_TRIANGLES, GL_TRIANGLE_STRIP, GL_TRIANGLE_FAN, GL_POINTS};
		return all[size_t(now.shape)];
	}
	void draw(int first, int count, int times) override
	{
		ready();
		times == 1 ? gl.DrawArrays(shape(), first, count) : gl.DrawArraysInstanced(shape(), first, count, times);
	}
	void drawIndexed(int first, int count, int times) override
	{
		ready();
		elements(buffers[index.b.n].name);
		const void *at = reinterpret_cast<const void *>(index.at + size_t(first) * (wide ? 4 : 2));
		GLenum t = wide ? GL_UNSIGNED_INT : GL_UNSIGNED_SHORT;
		times == 1 ? gl.DrawElements(shape(), count, t, at) : gl.DrawElementsInstanced(shape(), count, t, at, times);
	}

	void resized(int w, int h) override
	{
		window.w = w;
		window.h = h;
	}
	void present() override
	{
		end();
		if (GLenum e = gl.GetError()) fprintf(stderr, "OpenGL: error 0x%x\n", e);
		window.swap(window.of);
		last = counts;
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

} // namespace

std::unique_ptr<Device> openGl(bool es, const Window &w, std::string &error)
{
	auto d = std::make_unique<GlDevice>();
	if (const char *missing = d->open(es, w)) {
		error = std::string("OpenGL lacks ") + missing;
		return nullptr;
	}
	return d;
}

} // namespace dgms::rhi
