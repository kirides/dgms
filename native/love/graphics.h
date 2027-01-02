// What the parts of love.graphics share
#pragma once
#include "love/api.h"
#include "rhi/rhi.h"
#include <cmath>
#include <unordered_map>

namespace dgms::love {

struct Mat { // x' = a x + c y + e, y' = b x + d y + f
	float a = 1, b = 0, c = 0, d = 1, e = 0, f = 0;
	void apply(float x, float y, float &u, float &v) const
	{
		u = a * x + c * y + e;
		v = b * x + d * y + f;
	}
	Mat operator*(const Mat &o) const { return {a * o.a + c * o.b, b * o.a + d * o.b, a * o.c + c * o.d, b * o.c + d * o.d, a * o.e + c * o.f + e, b * o.e + d * o.f + f}; }
	bool operator==(const Mat &) const = default;
	static Mat of(float x, float y, float r, float sx, float sy, float ox, float oy, float kx, float ky)
	{
		float c = r == 0 ? 1 : cosf(r), s = r == 0 ? 0 : sinf(r);
		Mat m;
		m.a = c * sx - ky * s * sy;
		m.b = s * sx + ky * c * sy;
		m.c = kx * c * sx - s * sy;
		m.d = kx * s * sx + c * sy;
		m.e = x - ox * m.a - oy * m.c;
		m.f = y - ox * m.b - oy * m.d;
		return m;
	}
};
struct Transform : Thing {
	Mat m;
	const char *type() const override { return "Transform"; }
};
Mat matrixAt(lua_State *L, int at); // x, y, r, sx, sy, ox, oy, kx, ky, or a Transform

using Rgba = uint32_t; // r in the lowest byte
struct Vertex {
	float x, y, u, v;
	Rgba c;
};

struct Picture : Thing { // an image or a canvas
	rhi::Texture t;
	rhi::TextureDesc d;
	rhi::Sampler sampler;
	bool canvas = false;
	const char *type() const override { return "Texture"; }
	bool is(const char *n) const override { return Thing::is(n) || !strcmp(n, "Drawable") || !strcmp(n, canvas ? "Canvas" : "Image"); }
	~Picture() override;
};
Ref<Picture> newPictureOf(const void *px, int w, int h, rhi::Format f, const rhi::Sampler &s, bool grows = false);

struct Glyph {
	Picture *page = nullptr;
	float x0 = 0, y0 = 0, x1 = 0, y1 = 0, u0 = 0, v0 = 0, u1 = 0, v1 = 0; // from the pen, y from the line it stands on
	float advance = 0;
	int turn = 0; // of the page it lies in
};
struct Raster : Thing { // makes letters out of a file or a picture
	int height = 0, ascent = 0, descent = 0;
	float dpi = 1;
	bool letters = true; // false: rows of a picture, which begin at their upper edge
	struct Image {
		int w = 0, h = 0, left = 0, top = 0;
		float advance = 0; // px
		std::vector<uint8_t> px; // rgba, or only alpha
		bool coloured = false;
	};
	virtual bool has(uint32_t c) const = 0;
	virtual Image image(uint32_t c) = 0;
	virtual float kerning(uint32_t, uint32_t) { return 0; }
	const char *type() const override { return "Rasterizer"; }
};
struct Font : Thing {
	std::vector<Ref<Raster>> from; // the first one is its own, the others help out
	std::vector<Ref<Picture>> pages;
	int pageW = 128, pageH = 128, penX = 2, penY = 2, row = 2, turn = 0;
	rhi::Sampler sampler;
	float lineHeight = 1;
	std::unordered_map<uint32_t, Glyph> glyphs;
	std::unordered_map<uint64_t, float> kerns;
	const char *type() const override { return "Font"; }
	const Glyph &glyph(uint32_t c);
	float kern(uint32_t a, uint32_t b);
	float whole(float x) const; // to px
	float height() const;
	float baseline() const;
	void page();
};
std::string oldVertex(const std::string &code), oldPixel(const std::string &code, bool own); // glsl100.cpp
rhi::Device &device();
rhi::Sampler usualSampler();
void drawTextured(Picture *p, const Vertex *v, size_t count, const Mat &m); // corners of quads, four each: upper left, lower left, upper right, lower right
void flush();
Rgba colour();
Mat transform();
Font *fontNow(lua_State *L);
void setFont(Font *f);
Font *getFont();
void openText(lua_State *L);

} // namespace dgms::love
