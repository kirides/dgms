// love.image: pictures in memory. Reads PNG and what else stb_image knows, and the containers of compressed ones: DDS and KTX
#include "love/api.h"
#include "rhi/rhi.h"
#include <algorithm>
#include <cmath>
#include <zlib.h>
#define STB_IMAGE_IMPLEMENTATION
#define STB_IMAGE_STATIC
#define STBI_NO_STDIO
#define STBI_ONLY_PNG
#define STBI_ONLY_JPEG
#define STBI_ONLY_BMP
#define STBI_ONLY_TGA
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Weverything"
#include "stb_image.h"
#pragma clang diagnostic pop

namespace dgms::love {

Ref<ImageData> newPicture(int w, int h, rhi::Format f)
{
	if (w <= 0 || h <= 0) fail("Invalid image size.");
	Ref<ImageData> d(new ImageData);
	d->w = w;
	d->h = h;
	d->format = f;
	d->b.resize(rhi::bytesOf(f, w, h));
	return d;
}

std::string png(ImageData &d)
{
	if (d.format != rhi::Format::rgba8) fail("no PNG of this format");
	std::string rows, out("\x89PNG\r\n\x1a\n", 8);
	rows.reserve(d.b.size() + size_t(d.h));
	for (int y = 0; y < d.h; y++) {
		rows += '\0';
		rows.append(reinterpret_cast<char *>(d.b.data()) + size_t(y) * size_t(d.w) * 4, size_t(d.w) * 4);
	}
	uLongf n = compressBound(uLong(rows.size()));
	std::string packed(n, 0);
	compress2(reinterpret_cast<Bytef *>(packed.data()), &n, reinterpret_cast<const Bytef *>(rows.data()), uLong(rows.size()), 6);
	packed.resize(n);
	auto be = [](uint32_t v) { return std::string{char(v >> 24), char(v >> 16), char(v >> 8), char(v)}; };
	auto piece = [&](const std::string &name, const std::string &body) {
		std::string all = name + body;
		out += be(uint32_t(body.size())) + all + be(uint32_t(crc32(0, reinterpret_cast<const Bytef *>(all.data()), uInt(all.size()))));
	};
	piece("IHDR", be(uint32_t(d.w)) + be(uint32_t(d.h)) + std::string("\x08\x06\0\0\0", 5));
	piece("IDAT", packed);
	piece("IEND", "");
	return out;
}

namespace {
using rhi::Format;

size_t channels(const ImageData &d) { return d.format == Format::r8 ? 1 : d.format == Format::rg8 ? 2 : 0; }
void put(ImageData &d, int x, int y, double r, double g, double b, double a)
{
	auto n = [](double v, int most) { return uint32_t(std::min(1.0, std::max(0.0, v)) * most + 0.5); };
	size_t at = size_t(y) * size_t(d.w) + size_t(x);
	if (size_t few = channels(d)) {
		double c[] = {r, g};
		for (size_t i = 0; i < few; i++) d.b[at * few + i] = uint8_t(n(c[i], 255));
	} else if (d.format == Format::rgb5a1) {
		uint16_t v = uint16_t(n(r, 31) << 11 | n(g, 31) << 6 | n(b, 31) << 1 | n(a, 1));
		memcpy(&d.b[at * 2], &v, 2);
	} else {
		uint8_t *p = &d.b[at * 4];
		p[0] = uint8_t(n(r, 255));
		p[1] = uint8_t(n(g, 255));
		p[2] = uint8_t(n(b, 255));
		p[3] = uint8_t(n(a, 255));
	}
}
void take(ImageData &d, int x, int y, double *c)
{
	size_t at = size_t(y) * size_t(d.w) + size_t(x);
	if (size_t few = channels(d)) {
		c[1] = c[2] = 0;
		c[3] = 1;
		for (size_t i = 0; i < few; i++) c[i] = d.b[at * few + i] / 255.0;
	} else if (d.format == Format::rgb5a1) {
		uint16_t v;
		memcpy(&v, &d.b[at * 2], 2);
		c[0] = (v >> 11) / 31.0;
		c[1] = (v >> 6 & 31) / 31.0;
		c[2] = (v >> 1 & 31) / 31.0;
		c[3] = v & 1;
	} else
		for (int i = 0; i < 4; i++) c[i] = d.b[at * 4 + size_t(i)] / 255.0;
}

int newImageData(lua_State *L) // w, h, format, bytes; or a file
{
	if (lua_type(L, 1) == LUA_TNUMBER) {
		std::string format = luaL_optstring(L, 3, "rgba8");
		Format f = Format::none;
		for (Format k : {Format::rgba8, Format::rgb5a1, Format::r8, Format::rg8})
			if (format == rhi::info(k).name) f = k;
		if (f == Format::none) fail("pictures in memory are rgba8, rgb5a1, r8 or rg8, not %s", format.c_str());
		Ref<ImageData> d = newPicture(integer(L, 1), integer(L, 2), f);
		if (!lua_isnoneornil(L, 4)) {
			size_t n;
			const void *from;
			if (Data *o = to<Data>(L, 4)) from = o->bytes(), n = o->size();
			else from = luaL_checklstring(L, 4, &n);
			if (n < d->b.size()) fail("The size of the raw data does not match the size of the ImageData");
			memcpy(d->b.data(), from, d->b.size());
		}
		push(L, d.get());
		return 1;
	}
	std::string s;
	if (lua_type(L, 1) == LUA_TSTRING) {
		if (!readFile(str(L, 1), s)) fail("Could not open file %s. Does not exist.", lua_tostring(L, 1));
	} else
		s = bytesOf(L, 1);
	int w, h, n;
	stbi_uc *px = stbi_load_from_memory(reinterpret_cast<const stbi_uc *>(s.data()), int(s.size()), &w, &h, &n, 4);
	if (!px) fail("Could not decode image: %s", stbi_failure_reason());
	Ref<ImageData> d = newPicture(w, h);
	memcpy(d->b.data(), px, d->b.size());
	stbi_image_free(px);
	push(L, d.get());
	return 1;
}

uint32_t u32(const uint8_t *p) { return uint32_t(p[0]) | uint32_t(p[1]) << 8 | uint32_t(p[2]) << 16 | uint32_t(p[3]) << 24; }
int newCompressedData(lua_State *L)
{
	Ref<CompressedData> c(new CompressedData);
	if (Data *d = to<Data>(L, 1)) c->from = Ref<Data>(d);
	else {
		std::string s;
		if (!readFile(str(L, 1), s)) fail("Could not open file %s. Does not exist.", lua_tostring(L, 1));
		auto *f = new FileData;
		f->b.assign(s.begin(), s.end());
		c->from = Ref<Data>(f);
	}
	const uint8_t *p = c->from->bytes();
	size_t n = c->from->size(), at = 0;
	Format f = Format::none;
	int mips = 1;
	bool ktx = false;
	if (n >= 128 && !memcmp(p, "DDS ", 4)) {
		c->h = int(u32(p + 12));
		c->w = int(u32(p + 16));
		if (u32(p + 8) & 0x20000) mips = std::max(1, int(u32(p + 28)));
		at = 128;
		if (!memcmp(p + 84, "DXT1", 4)) f = Format::bc1;
		else if (!memcmp(p + 84, "DXT5", 4)) f = Format::bc3;
		else if (!memcmp(p + 84, "DX10", 4) && n >= 148) {
			uint32_t kind = u32(p + 128);
			f = kind == 71 || kind == 72 ? Format::bc1 : kind == 77 || kind == 78 ? Format::bc3 : kind == 98 || kind == 99 ? Format::bc7 : Format::none;
			at = 148;
		}
	} else if (n >= 64 && !memcmp(p, "\xabKTX 11\xbb", 8)) {
		ktx = true;
		switch (u32(p + 28)) {
		case 0x83f0: case 0x83f1: f = Format::bc1; break;
		case 0x83f3: f = Format::bc3; break;
		case 0x8e8c: f = Format::bc7; break;
		case 0x8d64: f = Format::etc1; break;
		case 0x9274: f = Format::etc2; break;
		case 0x9278: f = Format::etc2a; break;
		case 0x93b0: f = Format::astc4x4; break;
		case 0x93b4: f = Format::astc6x6; break;
		case 0x93b7: f = Format::astc8x8; break;
		}
		c->w = int(u32(p + 36));
		c->h = int(u32(p + 40));
		mips = std::max(1, int(u32(p + 56)));
		at = 64 + u32(p + 60);
	}
	if (f == Format::none) fail("Could not parse compressed data: Unknown format.");
	c->format = int(f);
	for (int m = 0; m < mips; m++) {
		int w = std::max(1, c->w >> m), h = std::max(1, c->h >> m);
		if (ktx) at += 4;
		size_t need = rhi::bytesOf(f, w, h);
		if (at + need > n) fail("Could not parse compressed data: it ends too early.");
		c->levels.push_back({at, need, w, h});
		at += ktx ? (need + 3) / 4 * 4 : need;
	}
	push(L, c.get());
	return 1;
}
int isCompressed(lua_State *L)
{
	std::string s = bytesOf(L, 1);
	lua_pushboolean(L, s.compare(0, 4, "DDS ") == 0 || s.compare(0, 7, "\xabKTX 11") == 0);
	return 1;
}

ImageData *self(lua_State *L) { return check<ImageData>(L, 1, "ImageData"); }
int width(lua_State *L)
{
	auto *c = to<CompressedData>(L, 1);
	return lua_pushinteger(L, c ? c->w : self(L)->w), 1;
}
int height(lua_State *L)
{
	auto *c = to<CompressedData>(L, 1);
	return lua_pushinteger(L, c ? c->h : self(L)->h), 1;
}
int dimensions(lua_State *L)
{
	width(L);
	height(L);
	return 2;
}
int format(lua_State *L)
{
	auto *c = to<CompressedData>(L, 1);
	return lua_pushstring(L, c ? rhi::info(Format(c->format)).name : rhi::info(self(L)->format).name), 1;
}
void at(ImageData *d, int x, int y)
{
	if (x < 0 || y < 0 || x >= d->w || y >= d->h) fail("Attempt to get out-of-range pixel!");
}
int getPixel(lua_State *L)
{
	ImageData *d = self(L);
	int x = integer(L, 2), y = integer(L, 3);
	at(d, x, y);
	double c[4];
	take(*d, x, y, c);
	for (double v : c) lua_pushnumber(L, v);
	return 4;
}
int setPixel(lua_State *L)
{
	ImageData *d = self(L);
	int x = integer(L, 2), y = integer(L, 3);
	at(d, x, y);
	double c[4] = {0, 0, 0, 1};
	for (int i = 0; i < 4; i++) {
		if (lua_istable(L, 4)) {
			lua_rawgeti(L, 4, i + 1);
			c[i] = number(L, -1, i == 3 ? 1 : 0);
			lua_pop(L, 1);
		} else
			c[i] = number(L, 4 + i, i == 3 ? 1 : 0);
	}
	put(*d, x, y, c[0], c[1], c[2], c[3]);
	return 0;
}
int mapPixel(lua_State *L) // f, x, y, w, h
{
	ImageData *d = self(L);
	int x0 = int(number(L, 3, 0)), y0 = int(number(L, 4, 0)), w = int(number(L, 5, d->w)), h = int(number(L, 6, d->h));
	at(d, x0, y0);
	at(d, x0 + w - 1, y0 + h - 1);
	for (int y = y0; y < y0 + h; y++)
		for (int x = x0; x < x0 + w; x++) {
			double c[4];
			take(*d, x, y, c);
			lua_pushvalue(L, 2);
			lua_pushinteger(L, x);
			lua_pushinteger(L, y);
			for (double v : c) lua_pushnumber(L, v);
			lua_call(L, 6, 4);
			put(*d, x, y, luaL_checknumber(L, -4), luaL_checknumber(L, -3), luaL_checknumber(L, -2), number(L, -1, 1));
			lua_pop(L, 4);
		}
	return 0;
}
int paste(lua_State *L) // from, dx, dy, sx, sy, w, h
{
	ImageData *d = self(L), *s = check<ImageData>(L, 2, "ImageData");
	int dx = integer(L, 3), dy = integer(L, 4), sx = int(number(L, 5, 0)), sy = int(number(L, 6, 0)), w = int(number(L, 7, s->w)), h = int(number(L, 8, s->h));
	if (sx < 0) dx -= sx, w += sx, sx = 0;
	if (sy < 0) dy -= sy, h += sy, sy = 0;
	if (dx < 0) sx -= dx, w += dx, dx = 0;
	if (dy < 0) sy -= dy, h += dy, dy = 0;
	w = std::min({w, s->w - sx, d->w - dx});
	h = std::min({h, s->h - sy, d->h - dy});
	if (w <= 0) return 0;
	for (int y = 0; y < h; y++) {
		if (d->format == s->format) {
			size_t n = rhi::info(d->format).bytes;
			memmove(&d->b[(size_t(dy + y) * size_t(d->w) + size_t(dx)) * n], &s->b[(size_t(sy + y) * size_t(s->w) + size_t(sx)) * n], size_t(w) * n);
		} else
			for (int x = 0; x < w; x++) {
				double c[4];
				take(*s, sx + x, sy + y, c);
				put(*d, dx + x, dy + y, c[0], c[1], c[2], c[3]);
			}
	}
	return 0;
}
int encode(lua_State *L) // "png", name
{
	Ref<FileData> f(new FileData);
	std::string s = png(*self(L));
	f->name = luaL_optstring(L, 3, "image.png");
	f->b.assign(s.begin(), s.end());
	if (!lua_isnoneornil(L, 3) && !writeFile(f->name, s, false)) fail("Could not write to %s", f->name.c_str());
	push(L, f.get());
	return 1;
}
int mipmapCount(lua_State *L) { return lua_pushinteger(L, int(check<CompressedData>(L, 1, "CompressedImageData")->levels.size())), 1; }

} // namespace

void openImage(lua_State *L)
{
	static const luaL_Reg all[] = {{"newImageData", safe<newImageData>}, {"newCompressedData", safe<newCompressedData>}, {"isCompressed", safe<isCompressed>}, {nullptr, nullptr}};
	part(L, "image", all);
	static const luaL_Reg of[] = {{"getWidth", width}, {"getHeight", height}, {"getDimensions", dimensions}, {"getFormat", format}, {"getPixel", safe<getPixel>}, {"setPixel", safe<setPixel>}, {"mapPixel", safe<mapPixel>}, {"paste", safe<paste>}, {"encode", safe<encode>}, {nullptr, nullptr}};
	methods(L, "ImageData", of);
	static const luaL_Reg c[] = {{"getWidth", width}, {"getHeight", height}, {"getDimensions", dimensions}, {"getFormat", format}, {"getMipmapCount", mipmapCount}, {nullptr, nullptr}};
	methods(L, "CompressedImageData", c);
}

} // namespace dgms::love
