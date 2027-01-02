// Letters: FreeType makes them, they lie together on a page, and a text is quads of it. The places of the letters follow LÖVE.
#include "love/graphics.h"
#include <algorithm>
#include <ft2build.h>
#include FT_FREETYPE_H
#include FT_ADVANCES_H
#include FT_GLYPH_H
#include FT_TRUETYPE_TABLES_H
#include FT_TRUETYPE_TAGS_H

namespace dgms::love {
bool drawText(Thing *t, const Mat &m);

namespace {
FT_Library library()
{
	static FT_Library l = [] {
		FT_Library x = nullptr;
		if (FT_Init_FreeType(&x)) fail("FreeType cannot be started");
		return x;
	}();
	return l;
}

// The distances of pairs of letters out of the table GPOS: feature `kern`, lookups of kind 2, also those behind kind 9
class Pairs {
	std::vector<uint8_t> t;
	std::vector<std::vector<size_t>> lookups; // places of their parts
	uint32_t u16(size_t at) const { return at + 2 <= t.size() ? uint32_t(t[at]) << 8 | t[at + 1] : 0; }
	uint32_t u32(size_t at) const { return u16(at) << 16 | u16(at + 2); }
	int covered(size_t at, uint32_t g) const // which one of those that are covered, -1: none
	{
		uint32_t kind = u16(at), n = u16(at + 2), lo = 0, hi = n, size = kind == 1 ? 2 : 6;
		while (lo < hi) {
			uint32_t mid = (lo + hi) / 2;
			size_t e = at + 4 + mid * size;
			if (kind == 1 ? u16(e) < g : u16(e + 2) < g) lo = mid + 1;
			else hi = mid;
		}
		size_t e = at + 4 + lo * size;
		if (lo >= n) return -1;
		if (kind == 1) return u16(e) == g ? int(lo) : -1;
		return u16(e) <= g ? int(u16(e + 4) + g - u16(e)) : -1;
	}
	uint32_t classOf(size_t at, uint32_t g) const
	{
		if (u16(at) == 1) {
			uint32_t first = u16(at + 2);
			return g >= first && g - first < u16(at + 4) ? u16(at + 6 + (g - first) * 2) : 0;
		}
		for (uint32_t i = 0, n = u16(at + 2); i < n; i++) {
			size_t e = at + 4 + i * 6;
			if (g >= u16(e) && g <= u16(e + 2)) return u16(e + 4);
		}
		return 0;
	}
	static size_t length(uint32_t format) { return size_t(__builtin_popcount(format)) * 2; }
	int advance(size_t at, uint32_t format) const { return format & 4 ? int16_t(u16(at + length(format & 3))) : 0; }
	bool look(size_t s, uint32_t a, uint32_t b, int &out) const
	{
		int i = covered(s + u16(s + 2), a);
		if (i < 0) return false;
		uint32_t f1 = u16(s + 4), f2 = u16(s + 6);
		size_t size = length(f1) + length(f2);
		if (u16(s) == 1) {
			size_t set = s + u16(s + 10 + size_t(i) * 2);
			uint32_t lo = 0, n = u16(set), hi = n;
			while (lo < hi) {
				uint32_t mid = (lo + hi) / 2;
				u16(set + 2 + mid * (2 + size)) < b ? lo = mid + 1 : hi = mid;
			}
			size_t e = set + 2 + lo * (2 + size);
			if (lo >= n || u16(e) != b) return false;
			return out += advance(e + 2, f1), true;
		}
		uint32_t c1 = classOf(s + u16(s + 8), a), c2 = classOf(s + u16(s + 10), b), n1 = u16(s + 12), n2 = u16(s + 14);
		if (c1 >= n1 || c2 >= n2) return false;
		return out += advance(s + 16 + (c1 * n2 + c2) * size, f1), true;
	}

public:
	explicit Pairs(FT_Face face)
	{
		FT_ULong n = 0;
		if (FT_Load_Sfnt_Table(face, TTAG_GPOS, 0, nullptr, &n) || n < 10) return;
		t.resize(n);
		if (FT_Load_Sfnt_Table(face, TTAG_GPOS, 0, t.data(), &n)) {
			t.clear();
			return;
		}
		size_t scripts = u16(4), features = u16(6), all = u16(8), script = 0;
		for (uint32_t want : {0x6c61746eu, 0x44464c54u}) // latn, DFLT
			for (uint32_t i = 0; i < u16(scripts) && !script; i++)
				if (u32(scripts + 2 + i * 6) == want) script = scripts + u16(scripts + 6 + i * 6);
		if (!script || !u16(script)) return;
		size_t language = script + u16(script);
		std::vector<uint32_t> used;
		for (uint32_t i = 0; i < u16(language + 4); i++) {
			size_t f = features + 2 + u16(language + 6 + i * 2) * 6;
			if (u32(f) != 0x6b65726e) continue; // kern
			size_t at = features + u16(f + 4);
			for (uint32_t k = 0; k < u16(at + 2); k++) used.push_back(u16(at + 4 + k * 2));
		}
		std::sort(used.begin(), used.end());
		used.erase(std::unique(used.begin(), used.end()), used.end());
		for (uint32_t i : used) {
			size_t l = all + u16(all + 2 + i * 2);
			std::vector<size_t> parts;
			for (uint32_t k = 0; k < u16(l + 4); k++) {
				size_t s = l + u16(l + 6 + k * 2);
				uint32_t kind = u16(l);
				if (kind == 9) kind = u16(s + 2), s += u32(s + 4);
				if (kind == 2) parts.push_back(s);
			}
			lookups.push_back(std::move(parts));
		}
	}
	bool any() const { return !lookups.empty(); }
	int of(uint32_t a, uint32_t b) const // in units of the font
	{
		int sum = 0;
		for (auto &l : lookups)
			for (size_t s : l)
				if (look(s, a, b, sum)) break; // the first part that knows the pair decides
		return sum;
	}
};
enum Hinting { normal, light, mono, none };
const char *const HINTS[] = {"normal", "light", "mono", "none", nullptr};

struct TrueType : Raster {
	Ref<Data> file;
	FT_Face face = nullptr;
	Hinting hint;
	std::unique_ptr<Pairs> pairs;
	TrueType(Ref<Data> d, float size, Hinting h, float k) : file(std::move(d)), hint(h)
	{
		dpi = k;
		if (FT_New_Memory_Face(library(), file->bytes(), FT_Long(file->size()), 0, &face)) fail("TrueType Font loading error: not a font");
		pairs = std::make_unique<Pairs>(face);
		FT_F26Dot6 px = FT_F26Dot6(floorf(size * k * 64 + 0.5f)); // parts of a px count, too
		if (px <= 0 || FT_Set_Char_Size(face, px, px, 72, 72)) fail("Invalid TrueType font size: %f", double(size));
		const FT_Size_Metrics &m = face->size->metrics;
		height = int(m.height >> 6);
		ascent = int(m.ascender >> 6);
		descent = int(m.descender >> 6);
	}
	~TrueType() override { FT_Done_Face(face); }
	bool has(uint32_t c) const override { return FT_Get_Char_Index(face, c) != 0; }
	FT_Pos units(FT_UInt i) const // of the font, before anything is rounded
	{
		FT_Fixed a = 0;
		FT_Get_Advance(face, i, FT_LOAD_NO_SCALE, &a);
		return a;
	}
	Image image(uint32_t c) override
	{
		static const FT_Int32 how[] = {FT_LOAD_TARGET_NORMAL, FT_LOAD_TARGET_LIGHT, FT_LOAD_TARGET_MONO, FT_LOAD_NO_HINTING};
		Image i;
		FT_Glyph g;
		if (FT_Load_Glyph(face, FT_Get_Char_Index(face, c), FT_LOAD_DEFAULT | how[hint]) || FT_Get_Glyph(face->glyph, &g)) fail("TrueType Font glyph error");
		if (FT_Glyph_To_Bitmap(&g, hint == mono ? FT_RENDER_MODE_MONO : FT_RENDER_MODE_NORMAL, nullptr, 1)) fail("TrueType Font glyph error");
		auto *b = reinterpret_cast<FT_BitmapGlyph>(g);
		i.w = int(b->bitmap.width);
		i.h = int(b->bitmap.rows);
		i.left = b->left;
		i.top = b->top;
		i.advance = float(FT_MulFix(units(FT_Get_Char_Index(face, c)), face->size->metrics.x_scale)) / 64;
		i.px.resize(size_t(i.w) * size_t(i.h));
		for (int y = 0; y < i.h; y++) {
			const uint8_t *p = b->bitmap.buffer + y * b->bitmap.pitch;
			uint8_t *to = i.px.data() + size_t(y) * size_t(i.w);
			for (int x = 0; x < i.w; x++) to[x] = b->bitmap.pixel_mode == FT_PIXEL_MODE_MONO ? (p[x / 8] & (1 << (7 - x % 8)) ? 255 : 0) : p[x];
		}
		FT_Done_Glyph(g);
		return i;
	}
	float kerning(uint32_t a, uint32_t b) override
	{
		if (pairs->any()) return float(FT_MulFix(pairs->of(FT_Get_Char_Index(face, a), FT_Get_Char_Index(face, b)), face->size->metrics.x_scale)) / 64;
		FT_Vector k{};
		FT_Get_Kerning(face, FT_Get_Char_Index(face, a), FT_Get_Char_Index(face, b), FT_KERNING_UNFITTED, &k);
		return float(k.x) / 64;
	}
};
struct Pixels : Raster { // letters beside each other in one picture, apart by the colour of its first px
	Ref<ImageData> d;
	struct Place {
		int x, w;
	};
	std::unordered_map<uint32_t, Place> at;
	int extra;
	Pixels(ImageData *from, const std::vector<uint32_t> &names, int space) : d(from), extra(space)
	{
		letters = false;
		height = d->h;
		auto px = [&](int x) { uint32_t v; memcpy(&v, &d->b[size_t(x) * 4], 4); return v; };
		uint32_t gap = px(0);
		int end = 0;
		for (uint32_t c : names) {
			int start = end;
			while (start < d->w && px(start) == gap) start++;
			end = start;
			while (end < d->w && px(end) != gap) end++;
			if (start >= end) break;
			at[c] = {start, end - start};
		}
	}
	bool has(uint32_t c) const override { return at.count(c) > 0; }
	Image image(uint32_t c) override
	{
		Image i;
		auto p = at.find(c);
		if (p == at.end()) return i;
		i.coloured = true;
		i.w = p->second.w;
		i.h = d->h;
		i.advance = float(i.w + extra);
		i.px.resize(size_t(i.w) * size_t(i.h) * 4);
		for (int y = 0; y < i.h; y++) memcpy(&i.px[size_t(y * i.w) * 4], &d->b[size_t(y * d->w + p->second.x) * 4], size_t(i.w) * 4);
		uint32_t gap;
		memcpy(&gap, d->b.data(), 4);
		for (size_t k = 0; k < i.px.size(); k += 4)
			if (!memcmp(&i.px[k], &gap, 4)) memset(&i.px[k], 0, 4);
		return i;
	}
};

void codes(const char *s, size_t n, std::vector<uint32_t> &out)
{
	for (size_t i = 0; i < n;) {
		uint8_t c = uint8_t(s[i]);
		int more = c < 0x80 ? 0 : c >> 5 == 6 ? 1 : c >> 4 == 14 ? 2 : c >> 3 == 30 ? 3 : -1;
		if (more < 0 || i + size_t(more) >= n + 0 + (more == 0)) fail("UTF-8 decoding error: Invalid UTF-8");
		uint32_t v = more == 0 ? c : c & (0x3fu >> more);
		for (int k = 1; k <= more; k++) {
			uint8_t d = uint8_t(s[i + size_t(k)]);
			if (d >> 6 != 2) fail("UTF-8 decoding error: Invalid UTF-8");
			v = v << 6 | (d & 63);
		}
		out.push_back(v);
		i += size_t(more) + 1;
	}
}
void utf8(uint32_t c, std::string &s)
{
	if (c < 0x80) s += char(c);
	else if (c < 0x800) s += char(0xc0 | c >> 6), s += char(0x80 | (c & 63));
	else if (c < 0x10000) s += char(0xe0 | c >> 12), s += char(0x80 | (c >> 6 & 63)), s += char(0x80 | (c & 63));
	else s += char(0xf0 | c >> 18), s += char(0x80 | (c >> 12 & 63)), s += char(0x80 | (c >> 6 & 63)), s += char(0x80 | (c & 63));
}

struct Text { // letters, and the colours that begin at some of them
	std::vector<uint32_t> c;
	struct Tint {
		size_t at;
		float v[4];
	};
	std::vector<Tint> tints;
};
void readText(lua_State *L, int at, Text &t)
{
	t.c.clear();
	t.tints.clear();
	if (!lua_istable(L, at)) {
		size_t n;
		const char *s = luaL_checklstring(L, at, &n);
		codes(s, n, t.c);
		return;
	}
	Text::Tint now{0, {1, 1, 1, 1}};
	int n = int(lua_objlen(L, at));
	for (int i = 1; i <= n; i++) {
		lua_rawgeti(L, at, i);
		if (lua_istable(L, -1)) {
			for (int k = 0; k < 4; k++) {
				lua_rawgeti(L, -1, k + 1);
				now.v[k] = std::min(1.f, std::max(0.f, float(number(L, -1, 1))));
				lua_pop(L, 1);
			}
		} else {
			size_t len;
			const char *s = luaL_checklstring(L, -1, &len);
			now.at = t.c.size();
			if (len) t.tints.push_back(now);
			codes(s, len, t.c);
		}
		lua_pop(L, 1);
	}
}

struct Line {
	size_t from, to; // letters of the text
	float width;
};
void wrap(Font &f, const Text &t, float limit, std::vector<Line> &lines)
{
	lines.clear();
	const auto &c = t.c;
	size_t from = 0, i = 0, space = ~size_t(0);
	float width = 0, before = 0, trailing = 0;
	uint32_t last = 0;
	auto anew = [&](size_t at) {
		from = at;
		width = before = trailing = 0;
		last = 0;
		space = ~size_t(0);
	};
	while (i < c.size()) {
		uint32_t g = c[i];
		if (g == '\n') {
			lines.push_back({from, i, width - trailing});
			anew(++i);
			continue;
		}
		if (g == '\r') {
			i++;
			continue;
		}
		float w = f.glyph(g).advance + f.kern(last, g), next = width + w;
		if (g != ' ' && next > limit) {
			if (i == from) {
				lines.push_back({from, from, 0}); // not even one letter fits
				anew(++i);
			} else if (space != ~size_t(0)) {
				lines.push_back({from, space + 1, before});
				anew(i = space + 1);
			} else {
				lines.push_back({from, i, width});
				anew(i);
			}
			continue;
		}
		if (last != ' ' && g == ' ') before = width;
		width = next;
		last = g;
		if (g == ' ') {
			space = i;
			trailing += w;
		} else
			trailing = 0;
		i++;
	}
	lines.push_back({from, c.size(), width - trailing});
}

struct Run { // of one page
	Picture *page;
	std::vector<Vertex> v;
};
Rgba times(const float *t, Rgba c)
{
	Rgba out = 0;
	for (int i = 0; i < 4; i++) out |= uint32_t(float(c >> (8 * i) & 255) * t[i] + 0.5f) << (8 * i);
	return out;
}
void lay(Font &f, const Text &t, size_t from, size_t to, float x0, float y0, float extra, Rgba c, std::vector<Run> &out, float *wide = nullptr)
{
	float dx = x0, dy = y0, most = 0, base = f.baseline();
	uint32_t last = 0;
	size_t tint = 0;
	Rgba now = c;
	for (size_t i = from; i < to; i++) {
		while (tint < t.tints.size() && t.tints[tint].at <= i) now = times(t.tints[tint++].v, c);
		uint32_t g = t.c[i];
		if (g == '\n') {
			most = std::max(most, dx);
			dy += floorf(f.height() * f.lineHeight + 0.5f);
			dx = x0;
			last = 0;
			continue;
		}
		if (g == '\r') continue;
		const Glyph &l = f.glyph(g);
		dx += f.kern(last, g);
		if (l.page) {
			Run *r = nullptr;
			for (Run &o : out)
				if (o.page == l.page) r = &o;
			if (!r) {
				out.push_back({l.page, {}});
				r = &out.back();
			}
			float y = dy + base, x = f.whole(dx); // the letters stand on whole px, the pen between them
			r->v.push_back({x + l.x0, y + l.y0, l.u0, l.v0, now});
			r->v.push_back({x + l.x0, y + l.y1, l.u0, l.v1, now});
			r->v.push_back({x + l.x1, y + l.y0, l.u1, l.v0, now});
			r->v.push_back({x + l.x1, y + l.y1, l.u1, l.v1, now});
		}
		dx += l.advance;
		if (g == ' ' && extra != 0) dx = floorf(dx + extra);
		last = g;
	}
	if (wide) *wide = std::max(most, dx) - x0;
}
void prepare(Font &f, const Text &t) // all letters lie on their pages before the first one is used
{
	int turn;
	do {
		turn = f.turn;
		for (uint32_t c : t.c)
			if (c != '\n' && c != '\r') f.glyph(c);
	} while (turn != f.turn);
}
enum Align { left, center, right, justify };
const char *const ALIGNS[] = {"left", "center", "right", "justify", nullptr};
void layWrapped(Font &f, const Text &t, float limit, Align a, float x, float y0, Rgba c, std::vector<Run> &out)
{
	static std::vector<Line> lines;
	wrap(f, t, std::max(0.f, limit), lines);
	float y = 0;
	for (const Line &l : lines) {
		float dx = 0, extra = 0;
		if (a == right) dx = floorf(limit - l.width);
		if (a == center) dx = floorf((limit - l.width) / 2);
		if (a == justify) {
			float n = float(std::count(t.c.begin() + long(l.from), t.c.begin() + long(l.to), ' '));
			if (l.width < limit && n >= 1) extra = (limit - l.width) / n;
		}
		lay(f, t, l.from, l.to, x + dx, y0 + floorf(y), extra, c, out);
		y += f.height() * f.lineHeight;
	}
}
void show(const std::vector<Run> &all, const Mat &m)
{
	for (const Run &r : all) drawTextured(r.page, r.v.data(), r.v.size(), m);
}

struct TextBatch : Thing {
	Ref<Font> font;
	std::vector<Run> runs;
	int turn = 0;
	const char *type() const override { return "TextBatch"; }
	bool is(const char *n) const override { return Thing::is(n) || !strcmp(n, "Text") || !strcmp(n, "Drawable"); }
	struct Part {
		Text t;
		Mat m;
		float limit;
		Align a;
	};
	std::vector<Part> parts;
	void add(const Part &p)
	{
		prepare(*font, p.t);
		std::vector<Run> more;
		if (p.limit >= 0) layWrapped(*font, p.t, p.limit, p.a, 0, 0, ~0u, more);
		else lay(*font, p.t, 0, p.t.c.size(), 0, 0, 0, ~0u, more);
		for (Run &r : more) {
			Run *to = nullptr;
			for (Run &o : runs)
				if (o.page == r.page) to = &o;
			if (!to) {
				runs.push_back({r.page, {}});
				to = &runs.back();
			}
			for (Vertex v : r.v) {
				p.m.apply(v.x, v.y, v.x, v.y);
				to->v.push_back(v);
			}
		}
	}
	void fresh() // the pages of the font may have been made anew
	{
		while (turn != font->turn) {
			turn = font->turn;
			runs.clear();
			for (const Part &p : parts) add(p);
		}
	}
};

Font *self(lua_State *L) { return check<Font>(L, 1, "Font"); }
Ref<Data> fontFile(lua_State *L, int at)
{
	if (Data *d = to<Data>(L, at)) return Ref<Data>(d);
	std::string name = str(L, at), s;
	if (!readFile(name, s)) fail("Could not open file %s. Does not exist.", name.c_str());
	auto *f = new FileData;
	Ref<Data> r(f);
	f->name = name;
	f->b.assign(s.begin(), s.end());
	return r;
}
Ref<Data> usualFile()
{
	static Ref<Data> file; // that of the game: there is none in the program
	if (!file) {
		std::string s;
		if (!readFile("assets/fonts/NotoSans-Regular.ttf", s)) fail("there is no usual font here");
		auto *f = new FileData;
		file = Ref<Data>(f);
		f->b.assign(s.begin(), s.end());
	}
	return file;
}
Ref<Raster> trueType(lua_State *L) // [file,] size, hinting, dpi
{
	int at = 1;
	Ref<Data> f;
	if (lua_type(L, 1) == LUA_TNUMBER || lua_isnoneornil(L, 1)) f = usualFile();
	else f = fontFile(L, 1), at = 2;
	float size = float(number(L, at, 13));
	Hinting h = Hinting(luaL_checkoption(L, at + 1, "normal", HINTS));
	return Ref<Raster>(new TrueType(f, size, h, float(number(L, at + 2, screen.scale))));
}
Ref<Font> fontOf(Ref<Raster> r)
{
	Ref<Font> f(new Font);
	f->sampler = usualSampler();
	f->sampler.mip = rhi::Mip::none;
	while (float(r->height) * 0.8f * float(r->height) * 30 > float(f->pageW * f->pageH) && f->pageW < 2048) f->pageW == f->pageH ? f->pageW *= 2 : f->pageH *= 2;
	f->from.push_back(std::move(r));
	return f;
}
int newFont(lua_State *L)
{
	if (auto *r = to<Raster>(L, 1)) return push(L, fontOf(Ref<Raster>(r)).get()), 1;
	return push(L, fontOf(trueType(L)).get()), 1;
}
int newTrueTypeRasterizer(lua_State *L) { return push(L, trueType(L).get()), 1; }
int newImageFont(lua_State *L)
{
	std::vector<uint32_t> names;
	size_t n;
	const char *s = luaL_checklstring(L, 2, &n);
	codes(s, n, names);
	return push(L, fontOf(Ref<Raster>(new Pixels(check<ImageData>(L, 1, "ImageData"), names, int(number(L, 3, 0))))).get()), 1;
}

int getWidth(lua_State *L)
{
	Font &f = *self(L);
	static Text t;
	if (lua_type(L, 2) == LUA_TNUMBER) lua_tostring(L, 2);
	readText(L, 2, t);
	float most = 0, w = 0;
	uint32_t last = 0;
	for (uint32_t c : t.c) {
		if (c == '\n') {
			most = std::max(most, w);
			w = 0;
			last = 0;
			continue;
		}
		if (c == '\r') continue;
		w += f.glyph(c).advance + f.kern(last, c);
		last = c;
	}
	return lua_pushnumber(L, f.whole(std::max(most, w))), 1;
}
int getWrap(lua_State *L)
{
	Font &f = *self(L);
	static Text t;
	static std::vector<Line> lines;
	readText(L, 2, t);
	wrap(f, t, float(luaL_checknumber(L, 3)), lines);
	float most = 0;
	for (const Line &l : lines) most = std::max(most, l.width);
	lua_pushnumber(L, most);
	lua_createtable(L, int(lines.size()), 0);
	std::string s;
	for (size_t i = 0; i < lines.size(); i++) {
		s.clear();
		for (size_t k = lines[i].from; k < lines[i].to; k++)
			if (t.c[k] != '\r') utf8(t.c[k], s);
		push(L, s);
		lua_rawseti(L, -2, int(i + 1));
	}
	return 2;
}
int getHeight(lua_State *L) { return lua_pushnumber(L, self(L)->height()), 1; }
float unit(Font &f, int v) { return truncf(float(v) / f.from[0]->dpi); }
int getAscent(lua_State *L) { return lua_pushnumber(L, unit(*self(L), self(L)->from[0]->ascent)), 1; }
int getDescent(lua_State *L) { return lua_pushnumber(L, unit(*self(L), self(L)->from[0]->descent)), 1; }
int getBaseline(lua_State *L) { return lua_pushnumber(L, self(L)->baseline()), 1; }
int setLineHeight(lua_State *L) { return self(L)->lineHeight = float(luaL_checknumber(L, 2)), 0; }
int getLineHeight(lua_State *L) { return lua_pushnumber(L, self(L)->lineHeight), 1; }
int getDPIScale(lua_State *L) { return lua_pushnumber(L, self(L)->from[0]->dpi), 1; }
int getKerning(lua_State *L)
{
	std::vector<uint32_t> a, b;
	std::string x = str(L, 2), y = str(L, 3);
	codes(x.data(), x.size(), a);
	codes(y.data(), y.size(), b);
	return lua_pushnumber(L, a.empty() || b.empty() ? 0 : self(L)->kern(a[0], b[0])), 1;
}
int hasGlyphs(lua_State *L)
{
	Font &f = *self(L);
	bool all = lua_gettop(L) > 1;
	for (int i = 2; i <= lua_gettop(L); i++) {
		std::vector<uint32_t> c;
		if (lua_type(L, i) == LUA_TNUMBER) c.push_back(uint32_t(lua_tonumber(L, i)));
		else {
			std::string s = str(L, i);
			codes(s.data(), s.size(), c);
			if (s.empty()) all = false;
		}
		for (uint32_t g : c) {
			bool one = false;
			for (auto &r : f.from) one |= r->has(g);
			all &= one;
		}
	}
	return lua_pushboolean(L, all), 1;
}
int setFallbacks(lua_State *L)
{
	Font &f = *self(L);
	std::vector<Ref<Raster>> all{f.from[0]};
	for (int i = 2; i <= lua_gettop(L); i++) all.push_back(check<Font>(L, i, "Font")->from[0]);
	flush();
	f.from = std::move(all);
	f.glyphs.clear();
	f.kerns.clear();
	f.turn++;
	return 0;
}
rhi::Filter filterOf(lua_State *L, int at) { static const char *const n[] = {"nearest", "linear", nullptr}; return rhi::Filter(luaL_checkoption(L, at, nullptr, n)); }
int setFilter(lua_State *L)
{
	Font &f = *self(L);
	flush();
	f.sampler.min = filterOf(L, 2);
	f.sampler.mag = lua_isnoneornil(L, 3) ? f.sampler.min : filterOf(L, 3);
	for (auto &p : f.pages) {
		p->sampler = f.sampler;
		device().sampler(p->t, f.sampler);
	}
	return 0;
}
int getFilter(lua_State *L)
{
	auto n = [](rhi::Filter f) { return f == rhi::Filter::linear ? "linear" : "nearest"; };
	return lua_pushstring(L, n(self(L)->sampler.min)), lua_pushstring(L, n(self(L)->sampler.mag)), 2;
}

int print(lua_State *L) // text, [font,] where
{
	static Text t;
	static std::vector<Run> runs;
	Ref<Font> f(to<Font>(L, 2));
	int at = f ? 3 : 2;
	if (!f) f = Ref<Font>(fontNow(nullptr));
	if (!lua_istable(L, 1) && lua_isnoneornil(L, 1)) luaL_checkstring(L, 1);
	readText(L, 1, t);
	prepare(*f, t);
	runs.clear();
	lay(*f, t, 0, t.c.size(), 0, 0, 0, colour(), runs);
	show(runs, matrixAt(L, at));
	return 0;
}
int printf(lua_State *L) // text, [font,] x, y, limit, align, r, sx, sy, ... or text, [font,] transform, limit, align
{
	static Text t;
	static std::vector<Run> runs;
	Ref<Font> f(to<Font>(L, 2));
	int at = f ? 3 : 2;
	if (!f) f = Ref<Font>(fontNow(nullptr));
	readText(L, 1, t);
	prepare(*f, t);
	Mat m;
	float limit;
	Align a;
	if (auto *w = to<Transform>(L, at)) {
		m = w->m;
		limit = float(luaL_checknumber(L, at + 1));
		a = Align(luaL_checkoption(L, at + 2, "left", ALIGNS));
	} else {
		limit = float(luaL_checknumber(L, at + 2));
		a = Align(luaL_checkoption(L, at + 3, "left", ALIGNS));
		float sx = float(number(L, at + 5, 1));
		m = Mat::of(float(luaL_checknumber(L, at)), float(luaL_checknumber(L, at + 1)), float(number(L, at + 4, 0)), sx, float(number(L, at + 6, sx)), float(number(L, at + 7, 0)), float(number(L, at + 8, 0)), float(number(L, at + 9, 0)), float(number(L, at + 10, 0)));
	}
	runs.clear();
	layWrapped(*f, t, limit, a, 0, 0, colour(), runs);
	show(runs, m);
	return 0;
}
int getFont_(lua_State *L) { return push(L, fontNow(nullptr)), 1; }

int newTextBatch(lua_State *L)
{
	Ref<TextBatch> b(new TextBatch);
	b->font = Ref<Font>(self(L));
	b->turn = b->font->turn;
	if (!lua_isnoneornil(L, 2)) {
		TextBatch::Part p{{}, {}, -1, left};
		readText(L, 2, p.t);
		b->add(p);
		b->parts.push_back(std::move(p));
		b->fresh();
	}
	return push(L, b.get()), 1;
}
TextBatch *batch(lua_State *L) { return check<TextBatch>(L, 1, "TextBatch"); }
int tAdd(lua_State *L)
{
	TextBatch *b = batch(L);
	b->fresh();
	TextBatch::Part p{{}, matrixAt(L, 3), -1, left};
	readText(L, 2, p.t);
	b->add(p);
	b->parts.push_back(std::move(p));
	b->fresh();
	return lua_pushnumber(L, double(b->parts.size())), 1;
}
int tAddf(lua_State *L) // text, limit, align, where
{
	TextBatch *b = batch(L);
	b->fresh();
	TextBatch::Part p{{}, matrixAt(L, 5), float(luaL_checknumber(L, 3)), Align(luaL_checkoption(L, 4, "left", ALIGNS))};
	readText(L, 2, p.t);
	b->add(p);
	b->parts.push_back(std::move(p));
	b->fresh();
	return lua_pushnumber(L, double(b->parts.size())), 1;
}
int tClear(lua_State *L) { return batch(L)->parts.clear(), batch(L)->runs.clear(), 0; }
int tFont(lua_State *L) { return push(L, batch(L)->font.get()), 1; }

Raster *raster(lua_State *L) { return check<Raster>(L, 1, "Rasterizer"); }
int rHas(lua_State *L)
{
	std::vector<uint32_t> c;
	std::string s = str(L, 2);
	codes(s.data(), s.size(), c);
	bool all = !c.empty();
	for (uint32_t g : c) all &= raster(L)->has(g);
	return lua_pushboolean(L, all), 1;
}
int rHeight(lua_State *L) { return lua_pushinteger(L, raster(L)->height), 1; }
int rAscent(lua_State *L) { return lua_pushinteger(L, raster(L)->ascent), 1; }
int rDescent(lua_State *L) { return lua_pushinteger(L, raster(L)->descent), 1; }
struct GlyphData : ByteData {
	Raster::Image i;
	const char *type() const override { return "GlyphData"; }
};
int rGlyph(lua_State *L)
{
	std::vector<uint32_t> c;
	if (lua_type(L, 2) == LUA_TNUMBER) c.push_back(uint32_t(lua_tonumber(L, 2)));
	else {
		std::string s = str(L, 2);
		codes(s.data(), s.size(), c);
	}
	if (c.empty()) fail("no letter given");
	Ref<GlyphData> g(new GlyphData);
	g->i = raster(L)->image(c[0]);
	g->b = g->i.px; // one byte for each px, how much of it is covered
	return push(L, g.get()), 1;
}
GlyphData *glyphOf(lua_State *L) { return check<GlyphData>(L, 1, "GlyphData"); }
int gWidth(lua_State *L) { return lua_pushinteger(L, glyphOf(L)->i.w), 1; }
int gHeight(lua_State *L) { return lua_pushinteger(L, glyphOf(L)->i.h), 1; }
int gBearing(lua_State *L) { return lua_pushinteger(L, glyphOf(L)->i.left), lua_pushinteger(L, glyphOf(L)->i.top), 2; }
int gAdvance(lua_State *L) { return lua_pushnumber(L, floorf(glyphOf(L)->i.advance + 0.5f)), 1; }
int gString(lua_State *L)
{
	auto *g = glyphOf(L);
	return lua_pushlstring(L, reinterpret_cast<char *>(g->b.data()), g->b.size()), 1;
}
} // namespace

float Font::whole(float x) const { return floorf(x * from[0]->dpi + 0.5f) * (1 / from[0]->dpi); }
float Font::height() const { return floorf(float(from[0]->height) / from[0]->dpi + 0.5f); }
float Font::baseline() const
{
	if (!from[0]->letters) return 0;
	float a = float(from[0]->ascent) / from[0]->dpi;
	return a != 0 ? a : floorf(height() / 1.25f + 0.5f);
}
float Font::kern(uint32_t a, uint32_t b)
{
	if (!a) return 0;
	uint64_t key = uint64_t(a) << 32 | b;
	auto it = kerns.find(key);
	if (it != kerns.end()) return it->second;
	float k = 0;
	for (auto &r : from)
		if (r->has(a) && r->has(b)) {
			k = r->kerning(a, b) / r->dpi;
			break;
		}
	return kerns[key] = k;
}
static constexpr int GAP = 2; // between letters on a page: their soft edges do not meet
void Font::page()
{
	flush();
	bool larger = false;
	if (!pages.empty() && pageW < std::min(4096, device().caps().maxTexture)) {
		pageW == pageH ? pageW *= 2 : pageH *= 2;
		pages.pop_back();
		larger = true;
	}
	std::vector<uint8_t> px(size_t(pageW * pageH) * 4, 0);
	if (from[0]->letters)
		for (size_t i = 0; i < px.size(); i += 4) px[i] = px[i + 1] = px[i + 2] = 255;
	pages.push_back(newPictureOf(px.data(), pageW, pageH, rhi::Format::rgba8, sampler, true));
	penX = penY = row = GAP;
	if (larger) {
		turn++;
		glyphs.clear();
	}
}
const Glyph &Font::glyph(uint32_t c)
{
	auto it = glyphs.find(c);
	if (it != glyphs.end()) return it->second;
	Raster *r = from[0].get();
	uint32_t as = c;
	for (auto &o : from)
		if (o->has(c)) {
			r = o.get();
			break;
		}
	bool tab = c == 9 && !from[0]->has(9);
	if (tab) as = 32;
	Raster::Image i = r->image(as);
	Glyph g;
	g.advance = i.advance * (tab ? 4.f : 1.f) / r->dpi;
	if (i.w > 0 && i.h > 0 && !tab) {
		if (pages.empty()) page();
		for (;;) {
			if (penX + i.w + GAP > pageW) {
				penX = GAP;
				penY += row;
				row = GAP;
			}
			if (penY + i.h + GAP <= pageH && i.w + 2 * GAP <= pageW) break;
			if (pageW >= 4096 && penX == GAP && penY == GAP) fail("a letter is too large");
			page();
		}
		std::vector<uint8_t> px;
		if (!i.coloured) {
			px.resize(i.px.size() * 4, 255);
			for (size_t k = 0; k < i.px.size(); k++) px[k * 4 + 3] = i.px[k];
		}
		flush();
		Picture *p = pages.back().get();
		device().write(p->t, 0, {penX, penY, i.w, i.h}, i.coloured ? i.px.data() : px.data(), size_t(i.w * i.h) * 4);
		g.page = p;
		float k = r->dpi, W = float(pageW), H = float(pageH);
		// one px more all around, which is empty: so the edges are soft where the letters are turned or made larger
		g.x0 = float(i.left - 1) / k;
		g.x1 = float(i.left + i.w + 1) / k;
		g.y0 = float(-i.top - 1) / k;
		g.y1 = float(-i.top + i.h + 1) / k;
		// In 65535ths, as LÖVE keeps them: where a px of the window lies just between two of the page, that decides which one it shows
		auto fine = [](int at, float of) { return floorf(float(at) / of * 65535.f + 0.5f) / 65535.f; };
		g.u0 = fine(penX - 1, W);
		g.u1 = fine(penX + i.w + 1, W);
		g.v0 = fine(penY - 1, H);
		g.v1 = fine(penY + i.h + 1, H);
		penX += i.w + GAP;
		row = std::max(row, i.h + GAP);
	}
	return glyphs[c] = g;
}

bool drawText(Thing *t, const Mat &m)
{
	auto *b = dynamic_cast<TextBatch *>(t);
	if (!b) return false;
	b->fresh();
	Rgba c = colour();
	if (c == ~0u) {
		show(b->runs, m);
		return true;
	}
	static std::vector<Vertex> v;
	for (const Run &r : b->runs) {
		v = r.v;
		for (Vertex &x : v) {
			float k[4] = {float(x.c & 255) / 255, float(x.c >> 8 & 255) / 255, float(x.c >> 16 & 255) / 255, float(x.c >> 24) / 255};
			x.c = times(k, c);
		}
		drawTextured(r.page, v.data(), v.size(), m);
	}
	return true;
}
Font *fontNow(lua_State *L) // L: the one that is given first
{
	if (L) return check<Font>(L, 1, "Font");
	if (!getFont()) setFont(fontOf(Ref<Raster>(new TrueType(usualFile(), 13, normal, screen.scale))).get());
	return getFont();
}

void openText(lua_State *) {}
void openFont(lua_State *L)
{
	static const luaL_Reg all[] = {{"newFont", safe<newFont>}, {"newImageFont", safe<newImageFont>}, {"print", safe<print>}, {"printf", safe<love::printf>}, {"getFont", safe<getFont_>}, {"newTextBatch", safe<newTextBatch>}, {"newText", safe<newTextBatch>}, {nullptr, nullptr}};
	part(L, "graphics", all);
	static const luaL_Reg r[] = {{"newTrueTypeRasterizer", safe<newTrueTypeRasterizer>}, {"newRasterizer", safe<newTrueTypeRasterizer>}, {nullptr, nullptr}};
	part(L, "font", r);
	static const luaL_Reg f[] = {{"getWidth", safe<getWidth>}, {"getHeight", safe<getHeight>}, {"getWrap", safe<getWrap>}, {"getAscent", safe<getAscent>}, {"getDescent", safe<getDescent>}, {"getBaseline", safe<getBaseline>}, {"setLineHeight", safe<setLineHeight>}, {"getLineHeight", safe<getLineHeight>}, {"getDPIScale", safe<getDPIScale>}, {"getKerning", safe<getKerning>}, {"hasGlyphs", safe<hasGlyphs>}, {"setFallbacks", safe<setFallbacks>}, {"setFilter", safe<setFilter>}, {"getFilter", safe<getFilter>}, {nullptr, nullptr}};
	methods(L, "Font", f);
	static const luaL_Reg t[] = {{"add", safe<tAdd>}, {"addf", safe<tAddf>}, {"clear", safe<tClear>}, {"getFont", safe<tFont>}, {nullptr, nullptr}};
	methods(L, "TextBatch", t);
	static const luaL_Reg s[] = {{"hasGlyphs", safe<rHas>}, {"getHeight", safe<rHeight>}, {"getAscent", safe<rAscent>}, {"getDescent", safe<rDescent>}, {"getGlyphData", safe<rGlyph>}, {nullptr, nullptr}};
	methods(L, "Rasterizer", s);
	static const luaL_Reg g[] = {{"getWidth", safe<gWidth>}, {"getHeight", safe<gHeight>}, {"getBearing", safe<gBearing>}, {"getAdvance", safe<gAdvance>}, {"getString", safe<gString>}, {nullptr, nullptr}};
	methods(L, "GlyphData", g);
}

} // namespace dgms::love
