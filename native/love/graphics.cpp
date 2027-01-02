// love.graphics on top of rhi/. Shapes, letters and pictures are gathered as corners and handed over together as long as nothing else
// changes; meshes have buffers of their own.
#include "love/graphics.h"
#include <algorithm>
#include <cstdio>
#include <map>
#include <unordered_map>

namespace dgms::love {
namespace {
using namespace rhi;

std::unique_ptr<Device> dev;
rhi::Sampler usual;

Rgba packed(const float *c)
{
	auto n = [](float v) { return uint32_t(std::min(1.f, std::max(0.f, v)) * 255.f + 0.5f); };
	return n(c[0]) | n(c[1]) << 8 | n(c[2]) << 16 | n(c[3]) << 24;
}

struct Shader : Thing {
	Program p;
	const char *type() const override { return "Shader"; }
	std::unordered_map<std::string, int> names;
	int all = -1, turn = -1, flat = -1, page = -1, tint = -1;
	struct Sent {
		int unit;
		Ref<Picture> what;
	};
	std::vector<Sent> pictures;
	// what the program was told last
	Mat m;
	float screen[4] = {}, colour[4] = {};
	bool told = false;
	~Shader() override
	{
		if (dev) dev->drop(p);
	}
};
struct Quad : Thing {
	float x, y, w, h, sw, sh;
	const char *type() const override { return "Quad"; }
};
struct Mesh : Thing {
	rhi::Buffer vertices, indices;
	Layout layout;
	size_t count = 0, indexCount = 0;
	bool wide = false, mapped = false;
	std::vector<uint8_t> bytes; // kept as long as Lua may change single corners
	size_t dirtyFrom = ~size_t(0), dirtyTo = 0;
	Shape shape = Shape::fan;
	Usage usage = Usage::changing;
	int from = 0, most = -1;
	Ref<Picture> texture;
	const char *type() const override { return "Mesh"; }
	bool is(const char *n) const override { return Thing::is(n) || !strcmp(n, "Drawable"); }
	~Mesh() override
	{
		if (!dev) return;
		dev->drop(vertices);
		dev->drop(indices);
	}
};
struct SpriteBatch : Thing {
	Ref<Picture> texture;
	std::vector<Vertex> v;
	rhi::Buffer vertices, indices;
	size_t room = 0;
	bool dirty = true;
	Rgba tint = ~0u;
	const char *type() const override { return "SpriteBatch"; }
	bool is(const char *n) const override { return Thing::is(n) || !strcmp(n, "Drawable"); }
	~SpriteBatch() override
	{
		if (!dev) return;
		dev->drop(vertices);
		dev->drop(indices);
	}
};

enum class Mode { alpha, add, subtract, multiply, lighten, darken, screen, replace, none };
const char *const MODES[] = {"alpha", "add", "subtract", "multiply", "lighten", "darken", "screen", "replace", "none", nullptr};
const char *const COMPARES[] = {"always", "less", "lequal", "equal", "gequal", "greater", "notequal", "never", nullptr};

struct State {
	float colour[4] = {1, 1, 1, 1}, ground[4] = {0, 0, 0, 1};
	Mode mode = Mode::alpha;
	bool premultiplied = false, blends = false; // blends: `blend` counts instead of the mode
	Blend blend;
	uint8_t mask = 15;
	float width = 1;
	bool smooth = true;
	int join = 0; // miter, bevel, none
	Ref<Font> font;
	Ref<Shader> shader;
	Ref<Picture> canvas, depthCanvas;
	bool cut = false;
	Rect scissor;
	Compare depth = Compare::always;
	bool depthWrite = false;
	Cull cull = Cull::none;
	bool clockwise = false;
	float point = 1;
};
struct Turn {
	Mat m;
	double scale = 1;
	bool all = false;
};
std::vector<State> states(1);
std::vector<Turn> turns(1);
State &st() { return states.back(); }
Turn &tr() { return turns.back(); }

// ---- the pass
bool passOpen = false;
Begin wantColour = Begin::keep, wantDepth = Begin::keep;
float wantClear[4], wantFar = 1;
std::vector<Ref<Picture>> spareDepths; // of canvases that asked for any

void openPass()
{
	if (passOpen) return;
	Pass p;
	State &s = st();
	if (s.canvas) p.colour = s.canvas->t;
	if (s.depthCanvas) p.depth = s.depthCanvas->t;
	p.colours = wantColour;
	p.depths = wantDepth;
	memcpy(p.clear, wantClear, sizeof p.clear);
	p.clearDepth = wantFar;
	dev->begin(p);
	passOpen = true;
	wantColour = wantDepth = Begin::keep;
}
void closePass()
{
	flush();
	if (!passOpen && (wantColour != Begin::keep || wantDepth != Begin::keep)) openPass();
	if (passOpen) dev->end();
	passOpen = false;
}
int targetW() { return st().canvas ? st().canvas->d.w : screen.w; }
int targetH() { return st().canvas ? st().canvas->d.h : screen.h; }

// ---- programs
const char *const COMMON = R"(
#ifdef GL_ES
precision HIGH float;
#define LOVE_HIGHP_OR_MEDIUMP highp
#else
#define LOVE_HIGHP_OR_MEDIUMP
#endif
#define number float
#define Image sampler2D
#define extern uniform
#define Texel texture
#define texture2D texture
#define gammaCorrectColor
#define unGammaCorrectColor
#define gammaCorrectColorPrecise
#define gammaCorrectColorFast
uniform highp mat4 dgms_Turn;
uniform highp mat4 dgms_Page;
uniform highp mat4 dgms_All;
uniform highp vec4 love_ScreenSize;
#define ViewSpaceFromLocal dgms_Turn
#define ClipSpaceFromView dgms_Page
#define ClipSpaceFromLocal dgms_All
#define TransformMatrix dgms_Turn
#define ProjectionMatrix dgms_Page
#define TransformProjectionMatrix dgms_All
)";
const char *const VERTEX = R"(#define VERTEX
#define attribute in
#define varying out
#define love_Position gl_Position
#define love_VertexID gl_VertexID
#define love_InstanceID gl_InstanceID
layout(location = 0) in vec4 VertexPosition;
layout(location = 1) in vec4 VertexTexCoord;
layout(location = 2) in vec4 VertexColor;
uniform mediump vec4 ConstantColor;
out vec4 VaryingTexCoord;
out mediump vec4 VaryingColor;
vec4 position(mat4 all, vec4 v);
#line 1
)";
const char *const VERTEX_MAIN = R"(
void main() {
	VaryingTexCoord = VertexTexCoord;
	VaryingColor = VertexColor * ConstantColor;
	gl_Position = position(dgms_All, VertexPosition);
	gl_Position.y *= -love_ScreenSize.z;
}
)";
const char *const PIXEL = R"(#define PIXEL
#define varying in
#define love_FrontFacing gl_FrontFacing
#define love_PixelCoord dgms_Coord
#define love_MainTex MainTex
in vec4 VaryingTexCoord;
in mediump vec4 VaryingColor;
layout(location = 0) out mediump vec4 love_PixelColor;
uniform sampler2D MainTex;
highp vec2 dgms_Coord;
#line 1
)";
const char *const PIXEL_MAIN = R"(
void main() {
	dgms_Coord = vec2(gl_FragCoord.x, gl_FragCoord.y * love_ScreenSize.z + love_ScreenSize.w);
	love_PixelColor = effect(VaryingColor, MainTex, VaryingTexCoord.st, dgms_Coord);
}
)";
std::string oldNames(const std::string &n) // what LOVE 11 calls ours
{
	return n == "ClipSpaceFromLocal" ? "dgms_All" : n == "ViewSpaceFromLocal" ? "dgms_Turn" : n == "ClipSpaceFromView" ? "dgms_Page" : n;
}
bool has(const std::string &s, const char *function) // "vec4 effect ("
{
	size_t at = 0;
	while ((at = s.find(function, at)) != std::string::npos) {
		size_t end = s.find_first_not_of(" \t\r\n", at + strlen(function));
		if (end != std::string::npos && s[end] == '(') return true;
		at++;
	}
	return false;
}
std::string withHigh(const char *p)
{
	std::string s = COMMON;
	s.replace(s.find("HIGH"), 4, p);
	if (!dev->caps().es) // core knows the words, not all drivers take them everywhere
		return "#define highp\n#define mediump\n#define lowp\n" + s;
	return s;
}
Ref<Shader> build(const std::string &a, const std::string &b)
{
	std::string v, f;
	for (const std::string *s : {&a, &b}) {
		if (has(*s, "vec4 position")) v = *s;
		if (has(*s, "vec4 effect") || has(*s, "void effect")) f = *s;
	}
	auto plain = [](std::string s) { // the language is ours to choose
		size_t at = s.find("#pragma language");
		if (at != std::string::npos) s.erase(at, s.find('\n', at) - at);
		return s;
	};
	const std::string head = dev->caps().program;
	std::string vertex = head + withHigh("highp") + VERTEX + (v.empty() ? "vec4 position(mat4 all, vec4 v) { return all * v; }\n" : plain(v)) + VERTEX_MAIN;
	std::string pixel = head + withHigh("mediump") + PIXEL + (f.empty() ? "vec4 effect(vec4 c, Image t, vec2 uv, vec2 p) { return texture(t, uv) * c; }\n" : plain(f)) + PIXEL_MAIN;
	const bool old = dev->caps().old;
	if (old) vertex = oldVertex(v), pixel = oldPixel(f, has(f, "void effect"));
	std::string error;
	Program p = dev->program(vertex, pixel, error);
	if (!p) fail("Error validating shader code:\n%s", error.c_str());
	Ref<Shader> s(new Shader);
	s->p = p;
	const auto &us = dev->uniforms(p);
	for (size_t i = 0; i < us.size(); i++) {
		const std::string n = old ? oldNames(us[i].name) : us[i].name;
		int at = int(i);
		if (n == "dgms_All") s->all = at;
		else if (n == "dgms_Turn") s->turn = at;
		else if (n == "dgms_Page") s->flat = at;
		else if (n == "love_ScreenSize") s->page = at;
		else if (n == "ConstantColor") s->tint = at;
		else if (n != "MainTex") s->names[n] = at;
	}
	return s;
}
Ref<Shader> plain; // the usual one
Ref<Picture> white, notThere;

// ---- drawing
Blend blendOf(const State &s)
{
	Blend b = s.blends ? s.blend : Blend{};
	b.mask = s.mask;
	if (s.blends) return b;
	b.srcRgb = b.srcA = Factor::one;
	switch (s.mode) {
	case Mode::alpha: b.dstRgb = b.dstA = Factor::oneMinusSrcAlpha; break;
	case Mode::subtract: b.rgb = b.a = Op::reverseSubtract; [[fallthrough]];
	case Mode::add: b.srcA = Factor::zero; b.dstRgb = b.dstA = Factor::one; break;
	case Mode::multiply: b.srcRgb = b.srcA = Factor::dstColour; break;
	case Mode::lighten: b.rgb = b.a = Op::max; b.dstRgb = b.dstA = Factor::one; break;
	case Mode::darken: b.rgb = b.a = Op::min; b.dstRgb = b.dstA = Factor::one; break;
	case Mode::screen: b.dstRgb = b.dstA = Factor::oneMinusSrcColour; break;
	default: break;
	}
	if (!s.premultiplied && b.srcRgb == Factor::one && s.mode != Mode::none && b.rgb != Op::max && b.rgb != Op::min) b.srcRgb = Factor::srcAlpha;
	return b;
}
Pipeline lastPipeline;
PipelineDesc lastDesc;
void ready(Shader &sh, const Layout &layout, Shape shape, Picture *main, const Mat &m, const float *tint)
{
	openPass();
	State &s = st();
	PipelineDesc d;
	d.program = sh.p;
	d.layout = layout;
	d.blend = blendOf(s);
	bool depth = bool(s.depthCanvas);
	d.depth = depth ? s.depth : Compare::always;
	d.depthWrite = depth && s.depthWrite;
	d.cull = s.cull;
	const bool turned = s.canvas && dev->caps().flipped; // the rows of a canvas lie the other way round
	d.frontClockwise = s.clockwise != turned;
	d.shape = shape;
	d.colour = s.canvas ? s.canvas->d.format : Format::rgba8;
	d.depthFormat = depth ? s.depthCanvas->d.format : Format::none;
	d.samples = uint8_t(s.canvas ? s.canvas->d.samples : 1);
	if (!lastPipeline || !(d == lastDesc)) {
		lastPipeline = dev->pipeline(d);
		lastDesc = d;
	}
	dev->use(lastPipeline);
	dev->scissor(s.cut ? &s.scissor : nullptr);

	const bool same = s.canvas || !dev->caps().flipped; // as the chip counts them
	float page[4] = {float(targetW()), float(targetH()), same ? 1.f : -1.f, same ? 0.f : float(targetH())};
	const bool over = dev->caps().old && turned; // there the matrix turns the rows of a canvas, else the end of the program does
	bool moved = !sh.told || memcmp(page, sh.screen, sizeof page), other = moved || !(m == sh.m);
	if (moved) {
		memcpy(sh.screen, page, sizeof page);
		if (sh.page >= 0) dev->uniform(sh.p, sh.page, page, 1);
	}
	if (other) {
		sh.m = m;
		float k = st().canvas ? 1 : screen.scale; // units of the window may be more than a px
		float sx = 2 * k / page[0], sy = -2 * k / page[1];
		const float up = over ? -1.f : 1.f;
		sy *= up;
		float flat[16] = {sx, 0, 0, 0, 0, sy, 0, 0, 0, 0, -0.1f, 0, -1, up, 0, 1};
		float turn[16] = {m.a, m.b, 0, 0, m.c, m.d, 0, 0, 0, 0, 1, 0, m.e, m.f, 0, 1};
		float all[16] = {m.a * sx, m.b * sy, 0, 0, m.c * sx, m.d * sy, 0, 0, 0, 0, -0.1f, 0, m.e * sx - 1, m.f * sy + up, 0, 1};
		if (sh.all >= 0) dev->uniform(sh.p, sh.all, all, 1);
		if (sh.turn >= 0) dev->uniform(sh.p, sh.turn, turn, 1);
		if (sh.flat >= 0 && moved) dev->uniform(sh.p, sh.flat, flat, 1);
	}
	if (sh.tint >= 0 && (!sh.told || memcmp(tint, sh.colour, sizeof sh.colour))) {
		memcpy(sh.colour, tint, sizeof sh.colour);
		dev->uniform(sh.p, sh.tint, tint, 1);
	}
	sh.told = true;
	dev->bind(0, main && main->t ? main->t : white->t);
	for (auto &x : sh.pictures) dev->bind(x.unit, x.what->t ? x.what->t : notThere->t);
}

std::vector<Vertex> corners;
std::vector<uint16_t> order;
Picture *gathered = nullptr;
Ref<Picture> gatheredRef;
const float WHITE[4] = {1, 1, 1, 1};
Layout flatLayout()
{
	Layout l;
	l.count = 3;
	l.at[0] = {0, 0, 2, Component::f32, 0};
	l.at[1] = {1, 0, 2, Component::f32, 8};
	l.at[2] = {2, 0, 4, Component::u8n, 16};
	l.stride[0] = sizeof(Vertex);
	return l;
}
Vertex *room(Picture *p, size_t n, size_t indices) // n corners that go with p; the order has to be added with them
{
	if (corners.size() + n > 60000 || (p != gathered && !corners.empty())) flush();
	if (p != gathered) {
		gathered = p;
		gatheredRef = Ref<Picture>(p);
	}
	size_t at = corners.size();
	corners.resize(at + n);
	order.reserve(order.size() + indices);
	return corners.data() + at;
}
void fan(const float *xy, size_t n) // of the usual colour
{
	if (n < 3) return;
	Rgba c = colour();
	const Mat m = tr().m;
	Vertex *v = room(nullptr, n, (n - 2) * 3);
	uint16_t at = uint16_t(v - corners.data());
	for (size_t i = 0; i < n; i++) {
		m.apply(xy[i * 2], xy[i * 2 + 1], v[i].x, v[i].y);
		v[i].u = v[i].v = 0;
		v[i].c = c;
	}
	for (size_t i = 2; i < n; i++) order.insert(order.end(), {at, uint16_t(at + i - 1), uint16_t(at + i)});
}
void strip(const std::vector<Vertex> &p, bool quads = false)
{
	if (p.size() < 3) return;
	const Mat m = tr().m;
	for (size_t from = 0; from + 2 < p.size();) {
		size_t n = std::min<size_t>(p.size() - from, 40000);
		Vertex *v = room(nullptr, n, n * 3);
		uint16_t at = uint16_t(v - corners.data());
		for (size_t i = 0; i < n; i++) {
			v[i] = p[from + i];
			m.apply(p[from + i].x, p[from + i].y, v[i].x, v[i].y);
		}
		if (quads)
			for (size_t i = 0; i + 3 < n; i += 4) order.insert(order.end(), {uint16_t(at + i), uint16_t(at + i + 1), uint16_t(at + i + 2), uint16_t(at + i + 2), uint16_t(at + i + 1), uint16_t(at + i + 3)});
		else
			for (size_t i = 0; i + 2 < n; i++) order.insert(order.end(), {uint16_t(at + i), uint16_t(at + i + 1 + (i & 1)), uint16_t(at + i + 2 - (i & 1))});
		if (from + n == p.size()) break;
		from += n - 2;
	}
}

// ---- shapes. How round things are cut and lines are joined follows LÖVE (Polyline.cpp and Graphics.cpp, zlib licence), so that pictures are the same
struct V2 {
	float x, y;
	V2 operator+(V2 o) const { return {x + o.x, y + o.y}; }
	V2 operator-(V2 o) const { return {x - o.x, y - o.y}; }
	V2 operator-() const { return {-x, -y}; }
	V2 operator*(float k) const { return {x * k, y * k}; }
	bool operator==(const V2 &) const = default;
	float length() const { return sqrtf(x * x + y * y); }
	V2 normal(float k) const { return {-y * k, x * k}; }
	V2 as(float k) const
	{
		float l = length();
		return l > 0 ? *this * (k / l) : *this;
	}
};
float cross(V2 a, V2 b) { return a.x * b.y - a.y * b.x; }
float dot(V2 a, V2 b) { return a.x * b.x + a.y * b.y; }

int pointsOf(float rx, float ry) { return std::max(int(sqrtf((rx + ry) / 2.0f * 20.0f * float(tr().scale))), 8); }

void polyline(const V2 *p, size_t count)
{
	State &s = st();
	float half = s.width * 0.5f, px = 1.0f / std::max(float(tr().scale), 0.000001f);
	bool soft = s.smooth;
	static std::vector<V2> at, normals;
	at.clear();
	normals.clear();
	if (soft) half -= px * 0.3f;
	bool loop = p[0] == p[count - 1];
	V2 seg = loop ? p[0] - p[count - 2] : p[1] - p[0];
	float len = seg.length();
	V2 nor = seg.normal(half / len);
	auto add = [&](V2 a, V2 n) {
		at.push_back(a);
		normals.push_back(n);
	};
	auto edge = [&](V2 a, V2 b) {
		V2 next = b - a;
		float l = next.length();
		if (s.join == 2) {
			add(a, nor);
			add(a, -nor);
			seg = next;
			len = l;
			nor = seg.normal(half / len);
			add(a, nor);
			add(a, -nor);
			return;
		}
		if (l == 0) return;
		V2 n = next.normal(half / l);
		float det = cross(seg, next);
		if (fabsf(det) / (len * l) < 0.05f) {
			add(a, nor);
			add(a, -nor);
			if (dot(seg, next) < 0) { // it turns back
				add(a, -nor);
				add(a, nor);
			}
		} else {
			V2 d = nor + seg * (cross(n - nor, next) / det);
			if (s.join == 0) {
				add(a, d);
				add(a, -d);
			} else if (det > 0) {
				add(a, d);
				add(a, -nor);
				add(a, d);
				add(a, -n);
			} else {
				add(a, nor);
				add(a, -d);
				add(a, n);
				add(a, -d);
			}
		}
		seg = next;
		nor = n;
		len = l;
	};
	V2 a, b = p[0];
	for (size_t i = 0; i + 1 < count; i++) {
		a = b;
		b = p[i + 1];
		edge(a, b);
	}
	a = b;
	b = loop ? p[1] : b + seg;
	edge(a, b);

	size_t n = normals.size();
	Rgba c = colour(), none = c & 0xffffff;
	static std::vector<Vertex> out;
	out.clear();
	static std::vector<V2> v;
	v.resize(n);
	for (size_t i = 0; i < n; i++) v[i] = at[i] + normals[i];
	auto put = [&](V2 q, Rgba k) { out.push_back({q.x, q.y, 0, 0, k}); };
	if (s.join == 2) {
		for (size_t i = 2; i + 3 < n; i += 4)
			for (size_t j = 0; j < 4; j++) put(v[i + j], c);
		if (soft)
			for (size_t i = 2; i + 3 < n; i += 4) {
				V2 u = (v[i] - v[i + 2]).as(px), t = (v[i] - v[i + 1]).as(px);
				V2 in[] = {v[i], v[i + 1], v[i + 3], v[i + 2]}, ex[] = {v[i] + u + t, v[i + 1] + u - t, v[i + 3] - u - t, v[i + 2] - u + t};
				for (int k = 0; k < 4; k++) {
					put(in[k], c);
					put(in[(k + 1) % 4], c);
					put(ex[k], none);
					put(ex[(k + 1) % 4], none);
				}
			}
		strip(out, true);
		return;
	}
	for (V2 q : v) put(q, c);
	if (soft) {
		size_t m = 2 * n + (loop ? 0 : 2);
		static std::vector<V2> o;
		o.assign(m, V2{0, 0});
		for (size_t i = 0; i + 1 < n; i += 2) {
			o[i] = v[i];
			o[i + 1] = v[i] + normals[i] * (px / normals[i].length());
			size_t k = n - i - 1;
			o[n + i] = v[k];
			o[n + i + 1] = v[k] + normals[k] * (px / normals[k].length());
		}
		if (!loop) {
			V2 d = (o[1] - o[3]).as(px);
			o[1] = o[1] + d;
			o[m - 3] = o[m - 3] + d;
			d = (o[n - 1] - o[n - 3]).as(px);
			o[n - 1] = o[n - 1] + d;
			o[n + 1] = o[n + 1] + d;
			o[m - 2] = o[0];
			o[m - 1] = o[1];
		}
		put(v[n - 1], c); // ends the line and begins its soft edge
		put(o[0], c);
		for (size_t i = 0; i < m; i++) put(o[i], i % 2 ? none : c);
	}
	strip(out);
}
bool filled(lua_State *L)
{
	const char *m = luaL_checkstring(L, 1);
	if (!strcmp(m, "fill")) return true;
	if (!strcmp(m, "line")) return false;
	fail("Invalid draw mode: %s", m);
}
void polygon(bool fill, const std::vector<V2> &p, bool whole = false) // closed: the last corner is the first one
{
	if (fill) fan(&p[0].x, p.size() - (whole ? 0 : 1));
	else polyline(p.data(), p.size());
}
void ellipse(bool fill, float x, float y, float a, float b, int points)
{
	points = std::max(points, 1);
	static std::vector<V2> p;
	p.clear();
	if (fill) p.push_back({x, y});
	float step = float(M_PI * 2) / float(points), phi = 0;
	size_t first = p.size();
	for (int i = 0; i < points; i++, phi += step) p.push_back({x + a * cosf(phi), y + b * sinf(phi)});
	p.push_back(p[first]);
	polygon(fill, p, true);
}

int rectangle(lua_State *L)
{
	bool fill = filled(L);
	float x = float(luaL_checknumber(L, 2)), y = float(luaL_checknumber(L, 3)), w = float(luaL_checknumber(L, 4)), h = float(luaL_checknumber(L, 5));
	float rx = float(number(L, 6, 0)), ry = float(number(L, 7, rx));
	if (rx <= 0 || ry <= 0) {
		if (fill) {
			float p[] = {x, y, x, y + h, x + w, y + h, x + w, y};
			fan(p, 4);
		} else {
			V2 p[] = {{x, y}, {x, y + h}, {x + w, y + h}, {x + w, y}, {x, y}};
			polyline(p, 5);
		}
		return 0;
	}
	int points = lua_isnoneornil(L, 8) ? pointsOf(std::min(rx, fabsf(w / 2)), std::min(ry, fabsf(h / 2))) : integer(L, 8);
	if (w >= 0.02f) rx = std::min(rx, w / 2 - 0.01f);
	if (h >= 0.02f) ry = std::min(ry, h / 2 - 0.01f);
	points = std::max(points / 4, 1);
	const float quarter = float(M_PI / 2);
	float step = quarter / (float(points) + 1);
	size_t n = size_t(points) + 2;
	static std::vector<V2> p;
	p.resize(n * 4 + 1);
	float phi = 0;
	for (size_t i = 0; i <= n; i++, phi += step) p[i] = {x + rx * (1 - cosf(phi)), y + ry * (1 - sinf(phi))};
	phi = quarter;
	for (size_t i = n; i <= 2 * n; i++, phi += step) p[i] = {x + w - rx * (1 + cosf(phi)), y + ry * (1 - sinf(phi))};
	phi = 2 * quarter;
	for (size_t i = 2 * n; i <= 3 * n; i++, phi += step) p[i] = {x + w - rx * (1 + cosf(phi)), y + h - ry * (1 + sinf(phi))};
	phi = 3 * quarter;
	for (size_t i = 3 * n; i <= 4 * n; i++, phi += step) p[i] = {x + rx * (1 - cosf(phi)), y + h - ry * (1 + sinf(phi))};
	p[4 * n] = p[0];
	polygon(fill, p);
	return 0;
}
int circle(lua_State *L)
{
	float r = float(luaL_checknumber(L, 4));
	ellipse(filled(L), float(luaL_checknumber(L, 2)), float(luaL_checknumber(L, 3)), r, r, lua_isnoneornil(L, 5) ? pointsOf(r, r) : integer(L, 5));
	return 0;
}
int ellipse(lua_State *L)
{
	float a = float(luaL_checknumber(L, 4)), b = float(number(L, 5, a));
	ellipse(filled(L), float(luaL_checknumber(L, 2)), float(luaL_checknumber(L, 3)), a, b, lua_isnoneornil(L, 6) ? pointsOf(a, b) : integer(L, 6));
	return 0;
}
int arc(lua_State *L)
{
	bool fill = filled(L);
	int at = 2;
	std::string how = "pie";
	if (lua_type(L, 2) == LUA_TSTRING) how = str(L, at++);
	float x = float(luaL_checknumber(L, at)), y = float(luaL_checknumber(L, at + 1)), r = float(luaL_checknumber(L, at + 2)), a1 = float(luaL_checknumber(L, at + 3)), a2 = float(luaL_checknumber(L, at + 4));
	const float round = float(2 * M_PI);
	int points;
	if (lua_isnoneornil(L, at + 5)) {
		float n = float(pointsOf(r, r)), a = fabsf(a1 - a2);
		if (a < round) n *= a / round;
		points = int(n + 0.5f);
	} else
		points = integer(L, at + 5);
	if (points <= 0 || a1 == a2) return 0;
	if (fabsf(a1 - a2) >= round) {
		ellipse(fill, x, y, r, r, points);
		return 0;
	}
	float step = (a2 - a1) / float(points);
	if (step == 0) return 0;
	if (!fill && how == "closed" && fabsf(a1 - a2) < float(M_PI / 45)) how = "open";
	if (fill && how == "open") how = "closed";
	static std::vector<V2> p;
	p.clear();
	if (how == "pie") p.push_back({x, y});
	float phi = a1;
	for (int i = 0; i <= points; i++, phi += step) p.push_back({x + r * cosf(phi), y + r * sinf(phi)});
	if (how == "pie") p.push_back({x, y});
	if (how == "closed") p.push_back(p[0]);
	if (how == "open") polyline(p.data(), p.size());
	else polygon(fill, p);
	return 0;
}
void readPoints(lua_State *L, int at, std::vector<V2> &p)
{
	p.clear();
	bool table = lua_istable(L, at);
	int n = table ? int(lua_objlen(L, at)) : lua_gettop(L) - at + 1;
	if (n % 2) fail("Number of vertex components must be a multiple of two");
	for (int i = 0; i < n; i += 2) {
		if (table) {
			lua_rawgeti(L, at, i + 1);
			lua_rawgeti(L, at, i + 2);
			p.push_back({float(luaL_checknumber(L, -2)), float(luaL_checknumber(L, -1))});
			lua_pop(L, 2);
		} else
			p.push_back({float(luaL_checknumber(L, at + i)), float(luaL_checknumber(L, at + i + 1))});
	}
}
int polygon(lua_State *L)
{
	static std::vector<V2> p;
	bool fill = filled(L);
	readPoints(L, 2, p);
	if (p.size() < 3) fail("Need at least three vertices to draw a polygon");
	p.push_back(p[0]);
	polygon(fill, p);
	return 0;
}
int line(lua_State *L)
{
	static std::vector<V2> p;
	readPoints(L, 1, p);
	if (p.size() < 2) fail("Need at least two vertices to draw a line");
	polyline(p.data(), p.size());
	return 0;
}
int points(lua_State *L)
{
	static std::vector<V2> p;
	readPoints(L, 1, p);
	float h = st().point / 2 / float(std::max(tr().scale, 1e-6));
	for (V2 q : p) {
		float v[] = {q.x - h, q.y - h, q.x - h, q.y + h, q.x + h, q.y + h, q.x + h, q.y - h};
		fan(v, 4);
	}
	return 0;
}

// ---- pictures
Format formatOf(const std::string &n)
{
	if (n == "normal" || n == "srgba8") return Format::rgba8;
	if (n == "hdr") return Format::rgba16f;
	for (size_t i = 0; i < size_t(Format::count); i++)
		if (n == info(Format(i)).name) return Format(i);
	return Format::none;
}
Filter filterOf(const char *s)
{
	if (!strcmp(s, "nearest")) return Filter::nearest;
	if (!strcmp(s, "linear")) return Filter::linear;
	fail("Invalid filter mode: %s", s);
}
bool flag(lua_State *L, int t, const char *key, bool otherwise = false)
{
	if (!lua_istable(L, t)) return otherwise;
	lua_getfield(L, t, key);
	bool r = lua_isnil(L, -1) ? otherwise : bool(lua_toboolean(L, -1));
	lua_pop(L, 1);
	return r;
}
int newImage(lua_State *L)
{
	bool mips = flag(L, 2, "mipmaps");
	if (!to<ImageData>(L, 1) && !to<CompressedData>(L, 1)) { // a file
		lua_getglobal(L, "love");
		lua_getfield(L, -1, "image");
		lua_getfield(L, -1, "isCompressed");
		std::string s = lua_type(L, 1) == LUA_TSTRING ? "" : bytesOf(L, 1).substr(0, 16);
		bool c = s.compare(0, 4, "DDS ") == 0 || s.compare(0, 4, "\xabKTX") == 0;
		lua_getfield(L, -2, c ? "newCompressedData" : "newImageData");
		lua_pushvalue(L, 1);
		lua_call(L, 1, 1);
		lua_replace(L, 1);
	}
	Ref<Picture> p(new Picture);
	p->sampler = usual;
	if (auto *c = to<CompressedData>(L, 1)) {
		p->d = {c->w, c->h, Format(c->format), int(c->levels.size()), 1, false, true};
		if (!dev->caps().sampled[size_t(p->d.format)]) fail("Cannot create image: %s is not supported here", info(p->d.format).name);
		p->t = dev->texture(p->d);
		for (size_t m = 0; m < c->levels.size(); m++) {
			auto &l = c->levels[m];
			dev->write(p->t, int(m), {0, 0, l.w, l.h}, c->bytes() + l.at, l.bytes);
		}
	} else {
		auto *d = check<ImageData>(L, 1, "ImageData");
		int n = 1;
		if (mips)
			for (int s = std::max(d->w, d->h); s > 1; s >>= 1) n++;
		p->d = {d->w, d->h, d->format, n, 1, false, true};
		if (std::max(d->w, d->h) > dev->caps().maxTexture) fail("Cannot create image: %d x %d px are too many here", d->w, d->h);
		p->t = dev->texture(p->d);
		dev->write(p->t, 0, {0, 0, d->w, d->h}, d->bytes(), d->size());
		if (mips) dev->mipmaps(p->t);
	}
	if (p->d.mips > 1) p->sampler.mip = Mip::linear;
	dev->sampler(p->t, p->sampler);
	push(L, p.get());
	return 1;
}
Ref<Picture> canvasOf(int w, int h, Format f, int samples, bool readable, bool mips)
{
	if (w <= 0 || h <= 0) fail("Cannot create canvas of %d x %d px", w, h);
	if (w > dev->caps().maxTexture || h > dev->caps().maxTexture) fail("Cannot create canvas: %d x %d px are too many here", w, h);
	if (!dev->caps().target[size_t(f)]) fail("Cannot create canvas: %s is not supported here", info(f).name);
	Ref<Picture> p(new Picture);
	p->canvas = true;
	int n = 1;
	if (mips)
		for (int s = std::max(w, h); s > 1; s >>= 1) n++;
	p->d = {w, h, f, n, std::max(1, std::min(samples, dev->caps().maxSamples)), true, readable};
	p->t = dev->texture(p->d);
	p->sampler = usual;
	if (mips) p->sampler.mip = Mip::linear;
	if (readable) dev->sampler(p->t, p->sampler);
	return p;
}
int newCanvas(lua_State *L)
{
	int w = lua_isnoneornil(L, 1) ? screen.w : integer(L, 1), h = lua_isnoneornil(L, 2) ? screen.h : integer(L, 2), samples = 0;
	Format f = Format::rgba8;
	bool mips = false, readable = true;
	double k = 1; // px for a unit
	if (lua_istable(L, 3)) {
		lua_getfield(L, 3, "format");
		if (!lua_isnil(L, -1)) f = formatOf(str(L, -1));
		if (f == Format::none) fail("Invalid pixel format: %s", lua_tostring(L, -1));
		lua_getfield(L, 3, "msaa");
		samples = int(number(L, -1, 0));
		lua_getfield(L, 3, "mipmaps");
		mips = lua_type(L, -1) == LUA_TSTRING && str(L, -1) != "none";
		readable = flag(L, 3, "readable", !info(f).depth);
		(void)k;
	}
	closePass();
	Ref<Picture> p = canvasOf(w, h, f, samples, readable, mips);
	if (!info(f).depth) {
		Pass s;
		s.colour = p->t;
		s.colours = Begin::clear;
		dev->begin(s);
		dev->end();
	}
	push(L, p.get());
	return 1;
}
Picture *picture(lua_State *L) { return check<Picture>(L, 1, "Texture"); }
int pWidth(lua_State *L) { return lua_pushinteger(L, picture(L)->d.w), 1; }
int pHeight(lua_State *L) { return lua_pushinteger(L, picture(L)->d.h), 1; }
int pDimensions(lua_State *L) { return lua_pushinteger(L, picture(L)->d.w), lua_pushinteger(L, picture(L)->d.h), 2; }
int pFormat(lua_State *L) { return lua_pushstring(L, info(picture(L)->d.format).name), 1; }
int pSetFilter(lua_State *L)
{
	Picture *p = picture(L);
	rhi::Sampler s = p->sampler;
	s.min = filterOf(luaL_checkstring(L, 2));
	s.mag = lua_isnoneornil(L, 3) ? s.min : filterOf(luaL_checkstring(L, 3));
	if (s == p->sampler) return 0;
	flush();
	p->sampler = s;
	if (p->t) dev->sampler(p->t, s);
	return 0;
}
int pGetFilter(lua_State *L)
{
	auto n = [](Filter f) { return f == Filter::linear ? "linear" : "nearest"; };
	Picture *p = picture(L);
	return lua_pushstring(L, n(p->sampler.min)), lua_pushstring(L, n(p->sampler.mag)), lua_pushnumber(L, 1), 3;
}
int pSetWrap(lua_State *L)
{
	static const char *const names[] = {"clamp", "repeat", "mirroredrepeat", nullptr};
	Picture *p = picture(L);
	rhi::Sampler s = p->sampler;
	s.u = Wrap(luaL_checkoption(L, 2, nullptr, names));
	s.v = lua_isnoneornil(L, 3) ? s.u : Wrap(luaL_checkoption(L, 3, nullptr, names));
	if (s == p->sampler) return 0;
	flush();
	p->sampler = s;
	if (p->t) dev->sampler(p->t, s);
	return 0;
}
int pSetMipFilter(lua_State *L)
{
	Picture *p = picture(L);
	if (p->d.mips <= 1) return 0;
	flush();
	p->sampler.mip = lua_isnoneornil(L, 2) ? Mip::none : filterOf(luaL_checkstring(L, 2)) == Filter::linear ? Mip::linear : Mip::nearest;
	if (p->t) dev->sampler(p->t, p->sampler);
	return 0;
}
int pMipCount(lua_State *L) { return lua_pushinteger(L, picture(L)->d.mips), 1; }
int pMsaa(lua_State *L) { return lua_pushinteger(L, picture(L)->d.samples > 1 ? picture(L)->d.samples : 0), 1; }
int pOne(lua_State *L) { return lua_pushnumber(L, 1), 1; }
int pMakeMips(lua_State *L)
{
	Picture *p = picture(L);
	closePass();
	if (p->d.mips > 1) dev->mipmaps(p->t);
	return 0;
}
int pReplace(lua_State *L) // data, slice, mip, x, y
{
	Picture *p = picture(L);
	auto *d = check<ImageData>(L, 2, "ImageData");
	flush();
	dev->write(p->t, int(number(L, 4, 1)) - 1, {int(number(L, 5, 0)), int(number(L, 6, 0)), d->w, d->h}, d->bytes(), d->size());
	return 0;
}
Ref<ImageData> readBack(Picture *p)
{
	closePass();
	Ref<ImageData> d = newPicture(p ? p->d.w : screen.w, p ? p->d.h : screen.h);
	dev->read(p ? p->t : rhi::Texture(), {0, 0, d->w, d->h}, d->b.data());
	return d;
}
int pNewImageData(lua_State *L) { return push(L, readBack(picture(L)).get()), 1; }
int isCanvas(lua_State *L) { return lua_pushboolean(L, picture(L)->canvas), 1; }

int newQuad(lua_State *L)
{
	Ref<Quad> q(new Quad);
	q->x = float(luaL_checknumber(L, 1));
	q->y = float(luaL_checknumber(L, 2));
	q->w = float(luaL_checknumber(L, 3));
	q->h = float(luaL_checknumber(L, 4));
	if (auto *p = to<Picture>(L, 5)) q->sw = float(p->d.w), q->sh = float(p->d.h);
	else q->sw = float(luaL_checknumber(L, 5)), q->sh = float(luaL_checknumber(L, 6));
	push(L, q.get());
	return 1;
}
Quad *quad(lua_State *L) { return check<Quad>(L, 1, "Quad"); }
int qViewport(lua_State *L)
{
	Quad *q = quad(L);
	return lua_pushnumber(L, q->x), lua_pushnumber(L, q->y), lua_pushnumber(L, q->w), lua_pushnumber(L, q->h), 4;
}
int qSetViewport(lua_State *L)
{
	Quad *q = quad(L);
	q->x = float(luaL_checknumber(L, 2));
	q->y = float(luaL_checknumber(L, 3));
	q->w = float(luaL_checknumber(L, 4));
	q->h = float(luaL_checknumber(L, 5));
	q->sw = float(number(L, 6, q->sw));
	q->sh = float(number(L, 7, q->sh));
	return 0;
}
int qTexture(lua_State *L) { return lua_pushnumber(L, quad(L)->sw), lua_pushnumber(L, quad(L)->sh), 2; }

void sprite(Vertex *v, const Mat &m, float w, float h, float u0, float v0, float u1, float v1, Rgba c)
{
	m.apply(0, 0, v[0].x, v[0].y);
	m.apply(0, h, v[1].x, v[1].y);
	m.apply(w, 0, v[2].x, v[2].y);
	m.apply(w, h, v[3].x, v[3].y);
	v[0].u = v[1].u = u0;
	v[2].u = v[3].u = u1;
	v[0].v = v[2].v = v0;
	v[1].v = v[3].v = v1;
	for (int i = 0; i < 4; i++) v[i].c = c;
}
void quadOrder(uint16_t at) { order.insert(order.end(), {at, uint16_t(at + 1), uint16_t(at + 2), uint16_t(at + 2), uint16_t(at + 1), uint16_t(at + 3)}); }

// ---- meshes
struct Kind0 {
	const char *name;
	Component c;
	int bytes;
};
bool component(std::string n, Component &c, int &size, int &bytes)
{
	size = 1;
	if (size_t v = n.find("vec"); v != std::string::npos) {
		size = n[v + 3] - '0';
		n.resize(v);
	}
	static const Kind0 all[] = {{"float", Component::f32, 4}, {"unorm8", Component::u8n, 1}, {"snorm8", Component::s8n, 1}, {"unorm16", Component::u16n, 2}, {"snorm16", Component::s16n, 2}, {"uint8", Component::u8, 1}, {"uint16", Component::u16, 2}, {"byte", Component::u8n, 1}};
	for (auto &k : all)
		if (n == k.name) {
			c = k.c;
			bytes = k.bytes;
			return true;
		}
	return false;
}
void readLayout(lua_State *L, int t, Layout &l)
{
	int n = int(lua_objlen(L, t)), other = 3;
	size_t at = 0;
	if (n > 8) fail("Too many vertex attributes");
	for (int i = 1; i <= n; i++) {
		lua_rawgeti(L, t, i);
		int e = lua_gettop(L);
		Attribute a;
		int bytes = 4, size = 1;
		std::string kind, name;
		lua_getfield(L, e, "format");
		if (lua_isnil(L, -1)) { // { name, kind, count }
			lua_rawgeti(L, e, 1);
			lua_rawgeti(L, e, 2);
			lua_rawgeti(L, e, 3);
			name = str(L, -3);
			if (!component(str(L, -2), a.kind, size, bytes)) fail("Invalid vertex attribute format: %s", lua_tostring(L, -2));
			if (!lua_isnil(L, -1)) size = integer(L, -1);
		} else {
			if (!component(str(L, -1), a.kind, size, bytes)) fail("Invalid vertex attribute format: %s", lua_tostring(L, -1));
			lua_getfield(L, e, "name");
			if (!lua_isnil(L, -1)) name = str(L, -1);
			lua_getfield(L, e, "location");
			a.location = lua_isnil(L, -1) ? uint8_t(255) : uint8_t(integer(L, -1));
		}
		if (!name.empty()) a.location = name == "VertexPosition" ? 0 : name == "VertexTexCoord" ? 1 : name == "VertexColor" ? 2 : dev->caps().old ? uint8_t(place(name)) : uint8_t(other++);
		a.size = uint8_t(size);
		a.offset = uint16_t(at);
		at += size_t(bytes * size);
		l.at[l.count++] = a;
		lua_settop(L, e - 1);
	}
	l.stride[0] = uint16_t((at + 3) / 4 * 4);
}
void putCorner(lua_State *L, Mesh &m, size_t i, int t, int first) // t: a table with the numbers, or 0: they are on the stack from `first` on
{
	uint8_t *p = m.bytes.data() + i * m.layout.stride[0];
	int at = 1;
	for (int k = 0; k < m.layout.count; k++) {
		const Attribute &a = m.layout.at[k];
		for (int j = 0; j < a.size; j++, at++) {
			double v;
			double none = a.location == 2 ? 1 : 0;
			if (t) {
				lua_rawgeti(L, t, at);
				v = number(L, -1, none);
				lua_pop(L, 1);
			} else
				v = number(L, first + at - 1, none);
			uint8_t *to = p + a.offset;
			auto limit = [](double x, double lo) { return std::min(1.0, std::max(lo, x)); };
			switch (a.kind) {
			case Component::f32: { float f = float(v); memcpy(to + j * 4, &f, 4); break; }
			case Component::u8n: to[j] = uint8_t(limit(v, 0) * 255 + 0.5); break;
			case Component::s8n: to[j] = uint8_t(int8_t(limit(v, -1) * 127)); break;
			case Component::u16n: { uint16_t f = uint16_t(limit(v, 0) * 65535 + 0.5); memcpy(to + j * 2, &f, 2); break; }
			case Component::s16n: { int16_t f = int16_t(limit(v, -1) * 32767); memcpy(to + j * 2, &f, 2); break; }
			case Component::u8: to[j] = uint8_t(v); break;
			case Component::u16: { uint16_t f = uint16_t(v); memcpy(to + j * 2, &f, 2); break; }
			}
		}
	}
	m.dirtyFrom = std::min(m.dirtyFrom, i);
	m.dirtyTo = std::max(m.dirtyTo, i + 1);
}
const char *const SHAPES[] = {"triangles", "strip", "fan", "points", nullptr};
int newMesh(lua_State *L) // [format,] corners or how many or data, shape, usage
{
	Ref<Mesh> m(new Mesh);
	int at = 1;
	bool own = lua_istable(L, 1) && !lua_isnoneornil(L, 2) && lua_type(L, 2) != LUA_TSTRING;
	if (own) {
		readLayout(L, 1, m->layout);
		at = 2;
	} else
		m->layout = flatLayout();
	static const char *const usages[] = {"static", "dynamic", "stream", nullptr};
	m->shape = Shape(luaL_checkoption(L, at + 1, "fan", SHAPES));
	m->usage = Usage(luaL_checkoption(L, at + 2, "dynamic", usages));
	size_t stride = m->layout.stride[0];
	if (Data *d = to<Data>(L, at)) {
		m->count = d->size() / stride;
		m->vertices = dev->buffer(Kind::vertex, m->usage, d->size(), d->bytes());
		if (m->usage != Usage::fixed) m->bytes.assign(d->bytes(), d->bytes() + d->size());
	} else {
		bool list = lua_istable(L, at);
		m->count = list ? lua_objlen(L, at) : size_t(luaL_checknumber(L, at));
		if (!m->count) fail("Invalid number of vertices (0).");
		m->bytes.resize(m->count * stride);
		if (list)
			for (size_t i = 0; i < m->count; i++) {
				lua_rawgeti(L, at, int(i + 1));
				putCorner(L, *m, i, lua_gettop(L), 0);
				lua_pop(L, 1);
			}
		else if (!own)
			for (size_t i = 0; i < m->count; i++) memset(&m->bytes[i * stride + 16], 255, 4);
		m->vertices = dev->buffer(Kind::vertex, m->usage, m->bytes.size(), m->bytes.data());
		m->dirtyFrom = ~size_t(0);
		m->dirtyTo = 0;
	}
	push(L, m.get());
	return 1;
}
Mesh *mesh(lua_State *L) { return check<Mesh>(L, 1, "Mesh"); }
int mSetVertices(lua_State *L) // corners or data, first, count
{
	Mesh *m = mesh(L);
	size_t first = size_t(number(L, 3, 1)) - 1, stride = m->layout.stride[0];
	if (m->bytes.empty()) m->bytes.resize(m->count * stride);
	if (Data *d = to<Data>(L, 2)) {
		size_t n = std::min(d->size() / stride, m->count - std::min(first, m->count));
		if (!lua_isnoneornil(L, 4)) n = std::min(n, size_t(integer(L, 4)));
		memcpy(m->bytes.data() + first * stride, d->bytes(), n * stride);
		m->dirtyFrom = std::min(m->dirtyFrom, first);
		m->dirtyTo = std::max(m->dirtyTo, first + n);
		return 0;
	}
	luaL_checktype(L, 2, LUA_TTABLE);
	size_t n = lua_objlen(L, 2);
	if (!lua_isnoneornil(L, 4)) n = std::min(n, size_t(integer(L, 4)));
	if (first + n > m->count) fail("Too many vertices (expected at most %d, got %d)", int(m->count - first), int(n));
	for (size_t i = 0; i < n; i++) {
		lua_rawgeti(L, 2, int(i + 1));
		putCorner(L, *m, first + i, lua_gettop(L), 0);
		lua_pop(L, 1);
	}
	return 0;
}
int mSetVertex(lua_State *L)
{
	Mesh *m = mesh(L);
	size_t i = size_t(integer(L, 2)) - 1;
	if (i >= m->count) fail("Invalid vertex index: %d", int(i + 1));
	if (m->bytes.empty()) m->bytes.resize(m->count * m->layout.stride[0]);
	putCorner(L, *m, i, lua_istable(L, 3) ? 3 : 0, 3);
	return 0;
}
int mSetVertexMap(lua_State *L)
{
	Mesh *m = mesh(L);
	flush();
	dev->drop(m->indices);
	m->indices = {};
	m->mapped = false;
	if (lua_isnoneornil(L, 2)) return 0;
	if (Data *d = to<Data>(L, 2)) {
		std::string kind = str(L, 3);
		m->wide = kind == "uint32" || kind == "index32";
		m->indexCount = d->size() / (m->wide ? 4 : 2);
		m->indices = dev->buffer(Kind::index, Usage::fixed, d->size(), d->bytes());
		m->mapped = true;
		return 0;
	}
	bool table = lua_istable(L, 2);
	size_t n = table ? lua_objlen(L, 2) : size_t(lua_gettop(L) - 1);
	std::vector<uint32_t> wide(n);
	for (size_t i = 0; i < n; i++) {
		if (table) lua_rawgeti(L, 2, int(i + 1));
		else lua_pushvalue(L, int(i) + 2);
		double v = luaL_checknumber(L, -1);
		lua_pop(L, 1);
		if (v < 1 || v > double(m->count)) fail("Invalid vertex map value: %d", int(v));
		wide[i] = uint32_t(v) - 1;
	}
	m->wide = m->count > 65535;
	std::vector<uint16_t> small(wide.begin(), wide.end());
	m->indexCount = n;
	m->indices = m->wide ? dev->buffer(Kind::index, Usage::fixed, n * 4, wide.data()) : dev->buffer(Kind::index, Usage::fixed, n * 2, small.data());
	m->mapped = true;
	return 0;
}
int mSetTexture(lua_State *L) { return mesh(L)->texture = Ref<Picture>(lua_isnoneornil(L, 2) ? nullptr : check<Picture>(L, 2, "Texture")), 0; }
int mGetTexture(lua_State *L) { return push(L, mesh(L)->texture.get()), 1; }
int mSetDrawRange(lua_State *L)
{
	Mesh *m = mesh(L);
	m->from = lua_isnoneornil(L, 2) ? 0 : integer(L, 2) - 1;
	m->most = lua_isnoneornil(L, 2) ? -1 : integer(L, 3);
	return 0;
}
int mSetDrawMode(lua_State *L) { return mesh(L)->shape = Shape(luaL_checkoption(L, 2, nullptr, SHAPES)), 0; }
int mCount(lua_State *L) { return lua_pushnumber(L, double(mesh(L)->count)), 1; }
int mFlush(lua_State *) { return 0; }

Shader &shaderNow() { return st().shader ? *st().shader : *plain; }
void draw(Mesh &m, const Mat &local, int times)
{
	flush();
	if (m.dirtyTo > m.dirtyFrom) {
		size_t s = m.layout.stride[0];
		dev->write(m.vertices, m.dirtyFrom * s, m.bytes.data() + m.dirtyFrom * s, (m.dirtyTo - m.dirtyFrom) * s);
		m.dirtyFrom = ~size_t(0);
		m.dirtyTo = 0;
		if (m.usage == Usage::fixed) std::vector<uint8_t>().swap(m.bytes);
	}
	int all = int(m.mapped ? m.indexCount : m.count), from = std::min(std::max(0, m.from), all), n = m.most < 0 ? all - from : std::min(m.most, all - from);
	if (n <= 0) return;
	ready(shaderNow(), m.layout, m.shape, m.texture.get(), tr().m * local, st().colour);
	dev->vertices(0, m.vertices, 0);
	if (m.mapped) {
		dev->indices(m.indices, 0, m.wide);
		dev->drawIndexed(from, n, times);
	} else
		dev->draw(from, n, times);
}

int newSpriteBatch(lua_State *L)
{
	Ref<SpriteBatch> b(new SpriteBatch);
	b->texture = Ref<Picture>(picture(L));
	b->v.reserve(size_t(number(L, 2, 1000)) * 4);
	push(L, b.get());
	return 1;
}
SpriteBatch *batch(lua_State *L) { return check<SpriteBatch>(L, 1, "SpriteBatch"); }
int bPut(lua_State *L, size_t i, int at)
{
	SpriteBatch *b = batch(L);
	Quad *q = to<Quad>(L, at);
	Mat m = matrixAt(L, q ? at + 1 : at);
	float w = float(b->texture->d.w), h = float(b->texture->d.h);
	if (q) sprite(&b->v[i * 4], m, q->w, q->h, q->x / q->sw, q->y / q->sh, (q->x + q->w) / q->sw, (q->y + q->h) / q->sh, b->tint);
	else sprite(&b->v[i * 4], m, w, h, 0, 0, 1, 1, b->tint);
	b->dirty = true;
	return lua_pushnumber(L, double(i + 1)), 1;
}
int bAdd(lua_State *L)
{
	SpriteBatch *b = batch(L);
	b->v.resize(b->v.size() + 4);
	return bPut(L, b->v.size() / 4 - 1, 2);
}
int bSet(lua_State *L)
{
	size_t i = size_t(integer(L, 2)) - 1;
	if (i >= batch(L)->v.size() / 4) fail("Invalid sprite index: %d", int(i + 1));
	return bPut(L, i, 3), 0;
}
int bClear(lua_State *L) { return batch(L)->v.clear(), batch(L)->dirty = true, 0; }
int bCount(lua_State *L) { return lua_pushnumber(L, double(batch(L)->v.size() / 4)), 1; }
int bColour(lua_State *L)
{
	float c[4] = {1, 1, 1, 1};
	for (int i = 0; i < 4; i++) c[i] = float(number(L, 2 + i, 1));
	return batch(L)->tint = packed(c), 0;
}
void draw(SpriteBatch &b, const Mat &local)
{
	flush();
	size_t n = b.v.size() / 4;
	if (!n) return;
	if (b.dirty) {
		if (n > b.room) {
			dev->drop(b.vertices);
			dev->drop(b.indices);
			b.room = n;
			std::vector<uint32_t> o;
			for (uint32_t i = 0; i < n * 4; i += 4) o.insert(o.end(), {i, i + 1, i + 2, i + 2, i + 1, i + 3});
			b.vertices = dev->buffer(Kind::vertex, Usage::changing, n * 4 * sizeof(Vertex), b.v.data());
			b.indices = dev->buffer(Kind::index, Usage::fixed, o.size() * 4, o.data());
		} else
			dev->write(b.vertices, 0, b.v.data(), n * 4 * sizeof(Vertex));
		b.dirty = false;
	}
	ready(shaderNow(), flatLayout(), Shape::triangles, b.texture.get(), tr().m * local, st().colour);
	dev->vertices(0, b.vertices, 0);
	dev->indices(b.indices, 0, true);
	dev->drawIndexed(0, int(n * 6));
}

} // namespace

bool drawText(Thing *t, const Mat &m); // font.cpp

namespace {
int draw(lua_State *L) // what, [part,] where
{
	Thing *t = thing(L, 1);
	if (auto *p = dynamic_cast<Picture *>(t)) {
		Quad *q = to<Quad>(L, 2);
		Mat m = tr().m * matrixAt(L, q ? 3 : 2);
		Vertex *v = room(p, 4, 6);
		uint16_t at = uint16_t(v - corners.data());
		if (q) sprite(v, m, q->w, q->h, q->x / q->sw, q->y / q->sh, (q->x + q->w) / q->sw, (q->y + q->h) / q->sh, colour());
		else sprite(v, m, float(p->d.w), float(p->d.h), 0, 0, 1, 1, colour());
		quadOrder(at);
		return 0;
	}
	Mat m = matrixAt(L, 2);
	if (auto *x = dynamic_cast<Mesh *>(t)) draw(*x, m, 1);
	else if (auto *b = dynamic_cast<SpriteBatch *>(t)) draw(*b, m);
	else if (!t || !drawText(t, m)) return luaL_error(L, "bad argument #1 to 'draw' (Drawable expected, got %s)", luaL_typename(L, 1));
	return 0;
}
int drawInstanced(lua_State *L)
{
	draw(*mesh(L), matrixAt(L, 3), integer(L, 2));
	return 0;
}

// ---- programs for Lua
int newShader(lua_State *L)
{
	auto text = [&](int at) {
		if (lua_isnoneornil(L, at)) return std::string();
		std::string s = bytesOf(L, at), f;
		if (s.find('\n') == std::string::npos && s.size() < 256 && s.find('{') == std::string::npos && readFile(s, f)) return f;
		return s;
	};
	flush();
	push(L, build(text(1), text(2)).get());
	return 1;
}
Shader *shader(lua_State *L) { return check<Shader>(L, 1, "Shader"); }
int sHas(lua_State *L) { return lua_pushboolean(L, shader(L)->names.count(str(L, 2)) > 0), 1; }
int sSend(lua_State *L)
{
	Shader *s = shader(L);
	auto it = s->names.find(str(L, 2));
	if (it == s->names.end()) fail("Shader uniform '%s' does not exist.\nA common error is to define but not use the variable.", lua_tostring(L, 2));
	const Uniform &u = dev->uniforms(s->p)[size_t(it->second)];
	if (st().shader.get() == s) flush();
	if (u.type == Uniform::texture) {
		auto *p = check<Picture>(L, 3, "Texture");
		for (auto &x : s->pictures)
			if (x.unit == u.unit) return x.what = Ref<Picture>(p), 0;
		s->pictures.push_back({u.unit, Ref<Picture>(p)});
		return 0;
	}
	int per = u.floats(), n = std::min(lua_gettop(L) - 2, u.count);
	static std::vector<float> v;
	v.assign(size_t(per * std::max(n, 1)), 0);
	if (Data *d = to<Data>(L, 3)) {
		n = std::min(int(d->size() / 4) / per, u.count);
		dev->uniform(s->p, it->second, reinterpret_cast<float *>(d->bytes()), n);
		return 0;
	}
	for (int i = 0; i < n; i++) {
		int at = 3 + i;
		float *to = &v[size_t(i * per)];
		if (lua_type(L, at) == LUA_TBOOLEAN) to[0] = lua_toboolean(L, at) ? 1.f : 0.f;
		else if (!lua_istable(L, at)) to[0] = float(luaL_checknumber(L, at));
		else {
			lua_rawgeti(L, at, 1);
			bool rows = lua_istable(L, -1);
			lua_pop(L, 1);
			int side = u.type == Uniform::m4 ? 4 : u.type == Uniform::m3 ? 3 : 0;
			for (int k = 0; k < per; k++) {
				if (rows) {
					lua_rawgeti(L, at, k / side + 1);
					lua_rawgeti(L, -1, k % side + 1);
					lua_remove(L, -2);
				} else
					lua_rawgeti(L, at, k + 1);
				// Lua gives matrices row by row
				to[side ? k % side * side + k / side : k] = float(luaL_checknumber(L, -1));
				lua_pop(L, 1);
			}
		}
	}
	dev->uniform(s->p, it->second, v.data(), n);
	return 0;
}
int sWarnings(lua_State *L) { return lua_pushliteral(L, ""), 1; }

// ---- the state
int setColour(lua_State *L)
{
	float *c = st().colour;
	if (lua_istable(L, 1)) {
		for (int i = 0; i < 4; i++) {
			lua_rawgeti(L, 1, i + 1);
			c[i] = float(i == 3 ? number(L, -1, 1) : luaL_checknumber(L, -1));
			lua_pop(L, 1);
		}
	} else
		for (int i = 0; i < 4; i++) c[i] = float(i == 3 ? number(L, 4, 1) : luaL_checknumber(L, i + 1));
	return 0;
}
int getColour(lua_State *L)
{
	for (float v : st().colour) lua_pushnumber(L, v);
	return 4;
}
int setGround(lua_State *L)
{
	for (int i = 0; i < 4; i++) st().ground[i] = float(number(L, i + 1, i == 3));
	return 0;
}
int getGround(lua_State *L)
{
	for (float v : st().ground) lua_pushnumber(L, v);
	return 4;
}
int setBlendMode(lua_State *L)
{
	Mode m = Mode(luaL_checkoption(L, 1, nullptr, MODES));
	static const char *const how[] = {"alphamultiply", "premultiplied", nullptr};
	bool p = luaL_checkoption(L, 2, "alphamultiply", how);
	if (!p && (m == Mode::multiply || m == Mode::lighten || m == Mode::darken)) fail("The '%s' blend mode must be used with premultiplied alpha.", lua_tostring(L, 1));
	if (m == st().mode && p == st().premultiplied && !st().blends) return 0;
	flush();
	st().blends = false;
	st().mode = m;
	st().premultiplied = p;
	return 0;
}
int setBlendState(lua_State *L) // operation, source and what is there; or each of them for the colour and for alpha
{
	static const char *const ops[] = {"add", "reversesubtract", "min", "max", nullptr};
	static const char *const factors[] = {"zero", "one", "srcalpha", "oneminussrcalpha", "dstcolor", "oneminussrccolor", nullptr};
	bool two = lua_gettop(L) >= 6;
	auto op = [&](int i) { return Op(luaL_checkoption(L, i, nullptr, ops)); };
	auto factor = [&](int i) { return Factor(luaL_checkoption(L, i, nullptr, factors)); };
	Blend b;
	b.rgb = op(1);
	b.a = op(two ? 2 : 1);
	b.srcRgb = factor(two ? 3 : 2);
	b.srcA = factor(two ? 4 : 2);
	b.dstRgb = factor(two ? 5 : 3);
	b.dstA = factor(two ? 6 : 3);
	flush();
	st().blends = true;
	st().blend = b;
	return 0;
}
int getBlendMode(lua_State *L) { return lua_pushstring(L, MODES[int(st().mode)]), lua_pushstring(L, st().premultiplied ? "premultiplied" : "alphamultiply"), 2; }
int setLineWidth(lua_State *L) { return st().width = float(luaL_checknumber(L, 1)), 0; }
int getLineWidth(lua_State *L) { return lua_pushnumber(L, st().width), 1; }
const char *const STYLES[] = {"rough", "smooth", nullptr}, *const JOINS[] = {"miter", "bevel", "none", nullptr};
int setLineStyle(lua_State *L) { return st().smooth = luaL_checkoption(L, 1, nullptr, STYLES), 0; }
int getLineStyle(lua_State *L) { return lua_pushstring(L, STYLES[st().smooth]), 1; }
int setLineJoin(lua_State *L) { return st().join = luaL_checkoption(L, 1, nullptr, JOINS), 0; }
int getLineJoin(lua_State *L) { return lua_pushstring(L, JOINS[st().join]), 1; }
int setPointSize(lua_State *L) { return st().point = float(luaL_checknumber(L, 1)), 0; }
int setShader(lua_State *L)
{
	Shader *s = lua_isnoneornil(L, 1) ? nullptr : shader(L);
	if (s == st().shader.get()) return 0;
	flush();
	st().shader = Ref<Shader>(s);
	return 0;
}
int getShader(lua_State *L) { return push(L, st().shader.get()), 1; }
void cut(bool on, Rect r)
{
	State &s = st();
	if (on == s.cut && (!on || r == s.scissor)) return;
	flush();
	s.cut = on;
	s.scissor = r;
}
Rect rectAt(lua_State *L)
{
	double k = st().canvas ? 1 : screen.scale;
	Rect r{int(luaL_checknumber(L, 1) * k), int(luaL_checknumber(L, 2) * k), int(luaL_checknumber(L, 3) * k), int(luaL_checknumber(L, 4) * k)};
	if (r.w < 0 || r.h < 0) fail("Can't set scissor with negative width and/or height.");
	return r;
}
int setScissor(lua_State *L) { return lua_isnoneornil(L, 1) ? cut(false, {}) : cut(true, rectAt(L)), 0; }
int intersectScissor(lua_State *L)
{
	Rect r = rectAt(L), o = st().scissor;
	if (st().cut) {
		int x = std::max(r.x, o.x), y = std::max(r.y, o.y);
		r = {x, y, std::max(0, std::min(r.x + r.w, o.x + o.w) - x), std::max(0, std::min(r.y + r.h, o.y + o.h) - y)};
	}
	return cut(true, r), 0;
}
int getScissor(lua_State *L)
{
	if (!st().cut) return 0;
	Rect r = st().scissor;
	double k = st().canvas ? 1 : 1 / screen.scale;
	for (int v : {r.x, r.y, r.w, r.h}) lua_pushnumber(L, v * k);
	return 4;
}
int setDepthMode(lua_State *L)
{
	Compare c = lua_isnoneornil(L, 1) ? Compare::always : Compare(luaL_checkoption(L, 1, nullptr, COMPARES));
	bool w = !lua_isnoneornil(L, 1) && lua_toboolean(L, 2);
	if (c == st().depth && w == st().depthWrite) return 0;
	flush();
	st().depth = c;
	st().depthWrite = w;
	return 0;
}
int getDepthMode(lua_State *L) { return lua_pushstring(L, COMPARES[int(st().depth)]), lua_pushboolean(L, st().depthWrite), 2; }
int setCull(lua_State *L)
{
	static const char *const all[] = {"none", "back", "front", nullptr};
	Cull c = Cull(luaL_checkoption(L, 1, nullptr, all));
	if (c == st().cull) return 0;
	flush();
	st().cull = c;
	return 0;
}
int setWinding(lua_State *L)
{
	static const char *const all[] = {"ccw", "cw", nullptr};
	flush();
	return st().clockwise = luaL_checkoption(L, 1, nullptr, all), 0;
}
int setColourMask(lua_State *L)
{
	uint8_t m = 15;
	if (!lua_isnone(L, 1)) {
		m = 0;
		for (int i = 0; i < 4; i++) m |= uint8_t(lua_toboolean(L, i + 1) << i);
	}
	if (m == st().mask) return 0;
	flush();
	st().mask = m;
	return 0;
}
void aim(Ref<Picture> c, Ref<Picture> d, bool spare)
{
	State &s = st();
	if (c.get() == s.canvas.get() && d.get() == s.depthCanvas.get()) return;
	closePass();
	s.canvas = std::move(c);
	s.depthCanvas = std::move(d);
	if (spare) {
		wantDepth = Begin::clear;
		wantFar = 1;
	}
}
Ref<Picture> spareDepth(Picture &c)
{
	for (auto &p : spareDepths)
		if (p->d.w == c.d.w && p->d.h == c.d.h && p->d.samples == c.d.samples) return p;
	if (spareDepths.size() >= 4) spareDepths.erase(spareDepths.begin());
	spareDepths.push_back(canvasOf(c.d.w, c.d.h, Format::depth24s8, c.d.samples, false, false));
	return spareDepths.back();
}
int setCanvas(lua_State *L)
{
	if (lua_isnoneornil(L, 1)) return aim({}, {}, false), 0;
	if (!lua_istable(L, 1)) return aim(Ref<Picture>(picture(L)), {}, false), 0;
	lua_rawgeti(L, 1, 1);
	if (lua_istable(L, -1)) lua_rawgeti(L, -1, 1);
	Ref<Picture> c(check<Picture>(L, lua_gettop(L), "Texture")), d;
	lua_getfield(L, 1, "depthstencil");
	bool spare = false;
	if (lua_istable(L, -1)) lua_rawgeti(L, -1, 1);
	if (!lua_isnil(L, -1)) d = Ref<Picture>(check<Picture>(L, lua_gettop(L), "Texture"));
	else if (flag(L, 1, "depth") || flag(L, 1, "stencil")) d = spareDepth(*c), spare = true;
	aim(std::move(c), std::move(d), spare);
	return 0;
}
int getCanvas(lua_State *L) { return push(L, st().canvas.get()), 1; }
int clear(lua_State *L) // colour, stencil, depth
{
	float c[4] = {0, 0, 0, 0};
	bool what = true, far = true;
	float z = 1;
	if (lua_type(L, 1) == LUA_TBOOLEAN) {
		what = lua_toboolean(L, 1);
		if (lua_type(L, 3) == LUA_TNUMBER) z = float(lua_tonumber(L, 3));
		else far = lua_isnone(L, 3) || lua_toboolean(L, 3);
	} else if (lua_istable(L, 1)) {
		for (int i = 0; i < 4; i++) {
			lua_rawgeti(L, 1, i + 1);
			c[i] = float(number(L, -1, i == 3));
			lua_pop(L, 1);
		}
	} else if (!lua_isnone(L, 1)) {
		for (int i = 0; i < 4; i++) c[i] = float(number(L, i + 1, i == 3));
		if (lua_type(L, 6) == LUA_TNUMBER) z = float(lua_tonumber(L, 6));
	}
	State &s = st();
	if (s.cut) { // only a part of it
		State before = s;
		Turn turn = tr();
		flush();
		s.shader = {};
		s.mode = Mode::none;
		tr().m = Mat();
		memcpy(s.colour, c, sizeof c);
		if (far && s.depthCanvas) s.depth = Compare::always, s.depthWrite = true;
		if (!what) s.mask = 0;
		float w = float(targetW()), h = float(targetH()), p[] = {0, 0, 0, h, w, h, w, 0};
		fan(p, 4);
		flush();
		s = before;
		tr() = turn;
		return 0;
	}
	if (corners.size()) flush();
	if (passOpen) {
		dev->end();
		passOpen = false;
	}
	if (what) {
		wantColour = Begin::clear;
		memcpy(wantClear, c, sizeof c);
	}
	if (far && s.depthCanvas) {
		wantDepth = Begin::clear;
		wantFar = z;
	}
	return 0;
}
int discard(lua_State *) { return 0; }
void restore(const State &old) // what differs has to be drawn before
{
	flush();
	State &s = st();
	bool same = s.canvas.get() == old.canvas.get() && s.depthCanvas.get() == old.depthCanvas.get();
	if (!same) closePass();
	State copy = old;
	s = std::move(copy);
}
int pushState(lua_State *L)
{
	static const char *const all[] = {"transform", "all", nullptr};
	bool whole = luaL_checkoption(L, 1, "transform", all);
	if (turns.size() > 128) fail("Maximum stack depth reached (more pushes than pops?)");
	Turn t = tr();
	t.all = whole;
	turns.push_back(t);
	if (whole) states.push_back(State(st()));
	return 0;
}
int popState(lua_State *)
{
	if (turns.size() < 2) fail("Minimum stack depth reached (more pops than pushes?)");
	if (tr().all) {
		restore(states[states.size() - 2]);
		states.pop_back();
	}
	turns.pop_back();
	return 0;
}
int reset(lua_State *)
{
	restore(State());
	tr().m = Mat();
	tr().scale = 1;
	return 0;
}
int origin(lua_State *) { return tr().m = Mat(), tr().scale = 1, 0; }
int translate(lua_State *L)
{
	Mat m;
	m.e = float(luaL_checknumber(L, 1));
	m.f = float(luaL_checknumber(L, 2));
	return tr().m = tr().m * m, 0;
}
int scale(lua_State *L)
{
	Mat m;
	m.a = float(luaL_checknumber(L, 1));
	m.d = float(number(L, 2, m.a));
	tr().m = tr().m * m;
	tr().scale *= (fabs(double(m.a)) + fabs(double(m.d))) / 2;
	return 0;
}
int rotate(lua_State *L) { return tr().m = tr().m * Mat::of(0, 0, float(luaL_checknumber(L, 1)), 1, 1, 0, 0, 0, 0), 0; }
int shear(lua_State *L)
{
	Mat m;
	m.c = float(luaL_checknumber(L, 1));
	m.b = float(luaL_checknumber(L, 2));
	return tr().m = tr().m * m, 0;
}
void rescale()
{
	const Mat &m = tr().m;
	tr().scale = (sqrt(double(m.a * m.a + m.b * m.b)) + sqrt(double(m.c * m.c + m.d * m.d))) / 2;
}
int applyTransform(lua_State *L) { return tr().m = tr().m * matrixAt(L, 1), rescale(), 0; }
int replaceTransform(lua_State *L) { return tr().m = matrixAt(L, 1), rescale(), 0; }
int transformPoint(lua_State *L)
{
	float x, y;
	tr().m.apply(float(luaL_checknumber(L, 1)), float(luaL_checknumber(L, 2)), x, y);
	return lua_pushnumber(L, x), lua_pushnumber(L, y), 2;
}
int inverseTransformPoint(lua_State *L)
{
	const Mat &m = tr().m;
	float x = float(luaL_checknumber(L, 1)) - m.e, y = float(luaL_checknumber(L, 2)) - m.f, det = m.a * m.d - m.b * m.c;
	return lua_pushnumber(L, (m.d * x - m.c * y) / det), lua_pushnumber(L, (m.a * y - m.b * x) / det), 2;
}

int setDefaultFilter(lua_State *L)
{
	usual.min = filterOf(luaL_checkstring(L, 1));
	usual.mag = lua_isnoneornil(L, 2) ? usual.min : filterOf(luaL_checkstring(L, 2));
	return 0;
}
int getDefaultFilter(lua_State *L)
{
	auto n = [](Filter f) { return f == Filter::linear ? "linear" : "nearest"; };
	return lua_pushstring(L, n(usual.min)), lua_pushstring(L, n(usual.mag)), lua_pushnumber(L, 1), 3;
}
int yes(lua_State *L) { return lua_pushboolean(L, 1), 1; }
int getWidth(lua_State *L) { return lua_pushnumber(L, std::floor(double(screen.w) / double(screen.scale))), 1; }
int getHeight(lua_State *L) { return lua_pushnumber(L, std::floor(double(screen.h) / double(screen.scale))), 1; }
int getDimensions(lua_State *L) { return getWidth(L) + getHeight(L); }
int getPixelWidth(lua_State *L) { return lua_pushinteger(L, screen.w), 1; }
int getPixelHeight(lua_State *L) { return lua_pushinteger(L, screen.h), 1; }
int getPixelDimensions(lua_State *L) { return getPixelWidth(L) + getPixelHeight(L); }
int getDPIScale(lua_State *L) { return lua_pushnumber(L, screen.scale), 1; }
int getRendererInfo(lua_State *L)
{
	const Caps &c = dev->caps();
	return push(L, c.api), push(L, c.version), push(L, c.vendor), push(L, c.device), 4;
}
int getStats(lua_State *L)
{
	Stats s = dev->stats();
	if (lua_istable(L, 1)) lua_pushvalue(L, 1);
	else lua_createtable(L, 0, 10);
	auto put = [&](const char *k, double v) { lua_pushnumber(L, v), lua_setfield(L, -2, k); };
	put("drawcalls", s.draws + (corners.empty() ? 0 : 1));
	put("drawcallsbatched", 0);
	put("canvasswitches", s.passes);
	put("shaderswitches", s.programs);
	put("textures", s.textures);
	put("fonts", 0);
	put("buffers", s.buffers);
	put("texturememory", double(s.textureBytes));
	put("buffermemory", double(s.bufferBytes));
	return 1;
}
int getSupported(lua_State *L)
{
	const Caps &c = dev->caps();
	int major = 0, minor = 0;
	const char *v = c.version.c_str();
	while (*v && !(*v >= '0' && *v <= '9')) v++;
	sscanf(v, "%d.%d", &major, &minor);
	bool four = c.es ? major * 10 + minor >= 31 : major * 10 + minor >= 43;
	lua_newtable(L);
	for (const char *k : {"glsl3", "fullnpot", "shaderderivatives", "instancing", "multicanvasformats", "pixelshaderhighp", "clampzero", "lighten"}) lua_pushboolean(L, !c.old || (strcmp(k, "glsl3") && strcmp(k, "instancing"))), lua_setfield(L, -2, k);
	return lua_pushboolean(L, four && !c.old), lua_setfield(L, -2, "glsl4"), 1;
}
int getSystemLimits(lua_State *L)
{
	lua_newtable(L);
	lua_pushinteger(L, dev->caps().maxTexture);
	lua_setfield(L, -2, "texturesize");
	lua_pushinteger(L, dev->caps().maxSamples);
	return lua_setfield(L, -2, "texturemsaa"), 1;
}
int getTextureFormats(lua_State *L)
{
	bool canvas = flag(L, 1, "canvas");
	lua_newtable(L);
	for (size_t i = 1; i < size_t(Format::count); i++) {
		lua_pushboolean(L, canvas ? dev->caps().target[i] : dev->caps().sampled[i]);
		lua_setfield(L, -2, info(Format(i)).name);
	}
	return 1;
}
struct Shot {
	std::string file;
	int f = LUA_NOREF;
};
std::vector<Shot> shots;
int captureScreenshot(lua_State *L)
{
	Shot s;
	if (lua_isfunction(L, 1)) {
		lua_pushvalue(L, 1);
		s.f = luaL_ref(L, LUA_REGISTRYINDEX);
	} else
		s.file = str(L, 1);
	shots.push_back(s);
	return 0;
}
int present(lua_State *L)
{
	if (st().canvas) fail("present cannot be called while a Canvas is active.");
	saveScreenshot(L);
	love::present();
	return 0;
}
int readback(lua_State *L) { return pNewImageData(L); }
int flushBatch(lua_State *) { return flush(), 0; }
} // namespace

// ---- for the others
Picture::~Picture()
{
	if (dev && t) dev->drop(t);
}
rhi::Device &device() { return *dev; }
rhi::Sampler usualSampler() { return usual; }
Rgba colour() { return packed(st().colour); }
Mat transform() { return tr().m; }
Font *getFont() { return st().font.get(); }

Ref<Picture> newPictureOf(const void *px, int w, int h, Format f, const rhi::Sampler &s, bool grows)
{
	Ref<Picture> p(new Picture);
	p->d = {w, h, f, 1, 1, false, true, grows};
	p->sampler = s;
	p->t = dev->texture(p->d);
	if (px) dev->write(p->t, 0, {0, 0, w, h}, px, bytesOf(f, w, h));
	dev->sampler(p->t, s);
	return p;
}
void flush()
{
	if (corners.empty()) {
		order.clear();
		return;
	}
	ready(shaderNow(), flatLayout(), Shape::triangles, gathered, Mat(), WHITE);
	size_t v = 0, i = 0;
	rhi::Buffer a = dev->stream(Kind::vertex, corners.data(), corners.size() * sizeof(Vertex), sizeof(Vertex), v); // before its place is asked for
	// The corners always begin at the same place, as moving it costs three calls for each draw: rather the order says where these are
	if (size_t before = v / sizeof(Vertex); before + corners.size() <= 65535) {
		for (uint16_t &o : order) o = uint16_t(o + before);
		v = 0;
	}
	dev->vertices(0, a, v);
	rhi::Buffer b = dev->stream(Kind::index, order.data(), order.size() * 2, 4, i);
	dev->indices(b, i, false);
	dev->drawIndexed(0, int(order.size()));
	corners.clear();
	order.clear();
	gathered = nullptr;
	gatheredRef = {};
}
void drawTextured(Picture *p, const Vertex *from, size_t count, const Mat &local)
{
	Mat m = tr().m * local;
	for (size_t at = 0; at < count;) {
		size_t n = std::min<size_t>(count - at, 40000);
		Vertex *v = room(p, n, n / 4 * 6);
		uint16_t base = uint16_t(v - corners.data());
		for (size_t i = 0; i < n; i++) {
			v[i] = from[at + i];
			m.apply(from[at + i].x, from[at + i].y, v[i].x, v[i].y);
		}
		for (size_t i = 0; i < n; i += 4) quadOrder(uint16_t(base + i));
		at += n;
	}
}
void saveScreenshot(lua_State *L)
{
	if (shots.empty()) return;
	Ref<ImageData> d = readBack(nullptr);
	for (size_t i = 3; i < d->b.size(); i += 4) d->b[i] = 255; // the window has no alpha
	auto all = std::move(shots);
	shots.clear();
	for (Shot &s : all) {
		if (s.f != LUA_NOREF) {
			lua_rawgeti(L, LUA_REGISTRYINDEX, s.f);
			luaL_unref(L, LUA_REGISTRYINDEX, s.f);
			push(L, d.get());
			lua_call(L, 1, 0);
		} else if (!writeFile(s.file, png(*d), false))
			fprintf(stderr, "could not write %s\n", s.file.c_str());
	}
}
void endPicture()
{
	closePass();
	openPass(); // so that an empty picture is one, too
	dev->present();
	passOpen = false;
}
void startGraphics(std::unique_ptr<Device> d)
{
	dev = std::move(d);
	uint32_t one = ~0u;
	white = newPictureOf(&one, 1, 1, Format::rgba8, rhi::Sampler());
	uint32_t none = 0;
	notThere = newPictureOf(&none, 1, 1, Format::rgba8, rhi::Sampler());
	plain = build("", "");
}
void closeGraphics()
{
	if (!dev) return;
	states.assign(1, State());
	white = notThere = {};
	plain = {};
	gatheredRef = {};
	spareDepths.clear();
	dev.reset();
}
void setFont(Font *f) { st().font = Ref<Font>(f); }
namespace {
int setFontOf(lua_State *L)
{
	setFont(fontNow(L));
	return 0;
}
} // namespace

Mat matrixAt(lua_State *L, int at)
{
	if (auto *t = to<Transform>(L, at)) return t->m;
	float sx = float(number(L, at + 3, 1));
	return Mat::of(float(number(L, at, 0)), float(number(L, at + 1, 0)), float(number(L, at + 2, 0)), sx, float(number(L, at + 4, sx)), float(number(L, at + 5, 0)), float(number(L, at + 6, 0)), float(number(L, at + 7, 0)), float(number(L, at + 8, 0)));
}

void openGraphics(lua_State *L)
{
	static const luaL_Reg all[] = {
#define F(name, f) {name, safe<f>},
		F("rectangle", rectangle) F("circle", circle) F("ellipse", ellipse) F("arc", arc) F("polygon", polygon) F("line", line) F("points", points)
		F("newImage", newImage) F("newTexture", newImage) F("newCanvas", newCanvas) F("newQuad", newQuad) F("newMesh", newMesh) F("newSpriteBatch", newSpriteBatch) F("newShader", newShader)
		F("draw", draw) F("drawInstanced", drawInstanced) F("setColor", setColour) F("getColor", getColour) F("setBackgroundColor", setGround) F("getBackgroundColor", getGround)
		F("setBlendMode", setBlendMode) F("setBlendState", setBlendState) F("getBlendMode", getBlendMode) F("setLineWidth", setLineWidth) F("getLineWidth", getLineWidth) F("setLineStyle", setLineStyle)
		F("getLineStyle", getLineStyle) F("setLineJoin", setLineJoin) F("getLineJoin", getLineJoin) F("setPointSize", setPointSize) F("setShader", setShader) F("getShader", getShader)
		F("setScissor", setScissor) F("intersectScissor", intersectScissor) F("getScissor", getScissor) F("setDepthMode", setDepthMode) F("getDepthMode", getDepthMode)
		F("setMeshCullMode", setCull) F("setFrontFaceWinding", setWinding) F("setColorMask", setColourMask) F("setCanvas", setCanvas) F("getCanvas", getCanvas) F("clear", clear)
		F("discard", discard) F("push", pushState) F("pop", popState) F("reset", reset) F("origin", origin) F("translate", translate) F("scale", scale) F("rotate", rotate) F("shear", shear)
		F("applyTransform", applyTransform) F("replaceTransform", replaceTransform) F("transformPoint", transformPoint) F("inverseTransformPoint", inverseTransformPoint)
		F("setDefaultFilter", setDefaultFilter) F("getDefaultFilter", getDefaultFilter) F("isActive", yes) F("isCreated", yes) F("getWidth", getWidth) F("getHeight", getHeight)
		F("getDimensions", getDimensions) F("getPixelWidth", getPixelWidth) F("getPixelHeight", getPixelHeight) F("getPixelDimensions", getPixelDimensions) F("getDPIScale", getDPIScale)
		F("getRendererInfo", getRendererInfo) F("getStats", getStats) F("getSupported", getSupported) F("getSystemLimits", getSystemLimits) F("getTextureFormats", getTextureFormats)
		F("captureScreenshot", captureScreenshot) F("present", present) F("readbackTexture", readback) F("flushBatch", flushBatch) F("setFont", setFontOf)
		{nullptr, nullptr}};
	part(L, "graphics", all);
	static const luaL_Reg p[] = {F("getWidth", pWidth) F("getHeight", pHeight) F("getDimensions", pDimensions) F("getPixelWidth", pWidth) F("getPixelHeight", pHeight) F("getPixelDimensions", pDimensions) F("getFormat", pFormat) F("setFilter", pSetFilter) F("getFilter", pGetFilter) F("setWrap", pSetWrap) F("setMipmapFilter", pSetMipFilter) F("getMipmapCount", pMipCount) F("getMSAA", pMsaa) F("getDPIScale", pOne) F("generateMipmaps", pMakeMips) F("replacePixels", pReplace) F("newImageData", pNewImageData) F("isCanvas", isCanvas) F("isReadable", yes) {nullptr, nullptr}};
	methods(L, "Texture", p);
	static const luaL_Reg q[] = {F("getViewport", qViewport) F("setViewport", qSetViewport) F("getTextureDimensions", qTexture) {nullptr, nullptr}};
	methods(L, "Quad", q);
	static const luaL_Reg m[] = {F("setVertices", mSetVertices) F("setVertex", mSetVertex) F("setVertexMap", mSetVertexMap) F("setTexture", mSetTexture) F("getTexture", mGetTexture) F("setDrawRange", mSetDrawRange) F("setDrawMode", mSetDrawMode) F("getVertexCount", mCount) F("flush", mFlush) {nullptr, nullptr}};
	methods(L, "Mesh", m);
	static const luaL_Reg b[] = {F("add", bAdd) F("set", bSet) F("clear", bClear) F("getCount", bCount) F("setColor", bColour) F("flush", mFlush) {nullptr, nullptr}};
	methods(L, "SpriteBatch", b);
	static const luaL_Reg s[] = {F("send", sSend) F("sendColor", sSend) F("hasUniform", sHas) F("getWarnings", sWarnings) {nullptr, nullptr}};
	methods(L, "Shader", s);
#undef F
	openText(L);
}

} // namespace dgms::love
