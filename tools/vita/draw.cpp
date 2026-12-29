// Drawing that is much work in Lua, done with LÖVE's own classes: text (src/core/batch.lua) and the sprites of the field (src/gfx.lua). The Lua
// code beside each call does the same on the other systems; whoever changes one has to change the other.
//   require("dgms.draw").outlined(text, x, y, around, far, edge, alpha, font, color, strong)   like B.outlined
//   .label(text, x, y, font, top, bottom, edge, cut)                      like Skin.fancy: an outline, and two colours one above the other
//   .print(text, x, y, turn, sx, sy, ox, oy)                              like love.graphics.print, on whole px of the screen
//   .fallback(f)                                                          f draws what print() can't
//   .scale(k)                                                             px of the screen for one of the view, for those that follow
//   .line(text, x, y, font, color, edge, alpha, far)                      like P.print of src/ui/paint.lua
//   .set .fill .bar .put .outline .halo .shaded .band .disc .sector .part like those of src/ui/paint.lua; part: src/ui/parts.lua
//   .strip(image, w, h, count, anims, below) -> s; .sprite(s, anim, ticks, x, y, alpha, picture, bare)    like G.fieldSprite
#include <math.h>
#include <string.h>
#include <string>
#include <unordered_map>
#include <vector>
#include "common/runtime.h"
#include "modules/graphics/Graphics.h"
#include "modules/graphics/Font.h"
#include "modules/graphics/Quad.h"
#include "modules/graphics/Texture.h"

using namespace love;
using namespace love::graphics;

namespace {

// The Vita has LÖVE 11, the app for Android LÖVE 12 (DGMS_LOVE12, see tools/native/library.sh), where some things have other names
#ifdef DGMS_LOVE12
typedef love::font::ColoredCodepoints Letters;
typedef love::font::ColoredString Words;
typedef Graphics::BatchedDrawCommand Request;
typedef Graphics::BatchedVertexData Room;
typedef CommonFormat Format;
typedef TriangleIndexMode Order;
const Order ORDER_QUADS = TRIANGLEINDEX_QUADS, ORDER_FAN = TRIANGLEINDEX_FAN, ORDER_STRIP = TRIANGLEINDEX_STRIP;
Room request(Graphics *gfx, const Request &d) { return gfx->requestBatchedDraw(d); }
Format flatFormat(bool flat) { return getSinglePositionFormat(flat); }
bool onCanvas(Graphics *gfx) { return gfx->isRenderTargetActive(); }
void decode(const std::string &text, Letters &to) { love::font::getCodepointsFromString(text, to.cps); }
void blend(Graphics *gfx, bool multiplied) { gfx->setBlendMode(BLEND_ALPHA, multiplied ? BLENDALPHA_PREMULTIPLIED : BLENDALPHA_MULTIPLY); }
std::vector<Font::DrawCommand> cornersOf(Font *font, const Letters &letters, const Colorf &color, std::vector<Font::GlyphVertex> &to, Vector2 at)
{
	return font->generateVertices(letters, Range(), color, to, 0, at);
}
#else
typedef Font::ColoredCodepoints Letters;
typedef Font::ColoredString Words;
typedef Graphics::StreamDrawCommand Request;
typedef Graphics::StreamVertexData Room;
typedef vertex::CommonFormat Format;
typedef vertex::TriangleIndexMode Order;
const Order ORDER_QUADS = Order::QUADS, ORDER_FAN = Order::FAN, ORDER_STRIP = Order::STRIP;
Room request(Graphics *gfx, const Request &d) { return gfx->requestStreamDraw(d); }
Format flatFormat(bool flat) { return vertex::getSinglePositionFormat(flat); }
bool onCanvas(Graphics *gfx) { return gfx->isCanvasActive(); }
void decode(const std::string &text, Letters &to) { Font::getCodepointsFromString(text, to.cps); }
void blend(Graphics *gfx, bool multiplied)
{
	gfx->setBlendMode(Graphics::BLEND_ALPHA, multiplied ? Graphics::BLENDALPHA_PREMULTIPLIED : Graphics::BLENDALPHA_MULTIPLY);
}
std::vector<Font::DrawCommand> cornersOf(Font *font, const Letters &letters, const Colorf &color, std::vector<Font::GlyphVertex> &to, Vector2 at)
{
	return font->generateVertices(letters, color, to, 0, at);
}
#endif

Graphics *lg() { return Module::getInstance<Graphics>(Module::M_GRAPHICS); }

// Text -------------------------------------------------------------------------------------------------------------------------------------------

struct Points { std::vector<double> at; }; // around: x, y, x, y, ...

// A text as it was drawn: the corners of all its letters, with their colours, so that it only has to be moved to its place
struct Look
{
	const Points *around;
	Color32 inner, edge, upper;
	double k, zoom, partX, partY;
	int cut; // px of the screen below the beginning, where the upper colour ends; NOCUT: there is none
	uint32 version; // of the letters in the font's picture
	std::vector<Font::GlyphVertex> corners;
	std::vector<Font::DrawCommand> commands;
};

struct Looks
{
	StrongRef<Font> font;
	size_t count = 0;
	std::unordered_map<std::string, std::vector<Look>> of;
};

const int NOCUT = -100000;
const size_t KEPT = 300, LOOKS = 8, FONTS = 24; // looks per font, looks per text (it can move or fade), fonts
std::unordered_map<Font *, Looks> cache;
std::unordered_map<const void *, Points> rings; // by Lua table; those stay referenced, so no other table gets their address
const Points NONE;

const Points *ring(lua_State *L, int i)
{
	auto found = rings.find(lua_topointer(L, i));
	if (found != rings.end())
		return &found->second;
	Points &p = rings[lua_topointer(L, i)];
	int n = (int) lua_objlen(L, i);
	for (int k = 1; k <= n; k++)
	{
		lua_rawgeti(L, i, k);
		p.at.push_back(lua_tonumber(L, -1));
		lua_pop(L, 1);
	}
	lua_pushvalue(L, i);
	luaL_ref(L, LUA_REGISTRYINDEX);
	return &p;
}

Colorf clamped(double r, double g, double b, double a)
{
	auto c = [](double v) { return (float) (v < 0 ? 0 : v > 1 ? 1 : v); };
	return Colorf(c(r), c(g), c(b), c(a));
}

Looks &looksOf(Font *font)
{
	auto found = cache.find(font);
	if (found != cache.end())
		return found->second;
	if (cache.size() >= FONTS) // after some changes of size: those that nobody else has any more
		for (auto i = cache.begin(); i != cache.end();)
			i = i->first->getReferenceCount() == 1 ? cache.erase(i) : std::next(i);
	Looks &l = cache[font];
	l.font.set(font);
	return l;
}

void layer(Look &l, Font *font, const Letters &letters, const Colorf &color, float x, float y)
{
	for (const Font::DrawCommand &c : cornersOf(font, letters, color, l.corners, Vector2(x, y)))
	{
		if (!l.commands.empty() && l.commands.back().texture == c.texture)
			l.commands.back().vertexcount += c.vertexcount;
		else
			l.commands.push_back(c);
	}
}

// The letters once more in another colour, but only what lies above the cut. That is between two px, so each px stays as it was
void upper(Look &l, Font *font, const Letters &letters, const Colorf &color)
{
	size_t first = l.corners.size();
	layer(l, font, letters, color, 0, 0);
	float cut = (float) (l.cut / l.zoom);
	for (size_t i = first; i + 3 < l.corners.size(); i += 4)
	{
		Font::GlyphVertex *v = &l.corners[i];
		float y0 = v[0].y, y1 = v[0].y;
		double t0 = v[0].t, t1 = v[0].t;
		for (int k = 1; k < 4; k++)
		{
			if (v[k].y < y0) y0 = v[k].y, t0 = v[k].t;
			if (v[k].y > y1) y1 = v[k].y, t1 = v[k].t;
		}
		if (y1 <= cut || y1 <= y0)
			continue;
		float to = std::max(cut, y0);
		uint16 t = (uint16) (t0 + (t1 - t0) * (to - y0) / (y1 - y0) + 0.5);
		for (int k = 0; k < 4; k++)
			if (v[k].y == y1)
				v[k].y = to, v[k].t = t;
	}
}

void make(Look &l, Font *font, const std::string &text, const Colorf &inner, const Colorf &edge, const Colorf &top)
{
	Letters letters;
	decode(text, letters);
	// a letter that is new to the font may move all others in its picture: then once more
	for (int again = 0; again < 3; again++)
	{
		l.version = font->getTextureCacheID();
		l.corners.clear();
		l.commands.clear();
		const std::vector<double> &at = l.around->at;
		for (size_t i = 0; i + 1 < at.size(); i += 2)
			layer(l, font, letters, edge, (float) (floor(l.partX + at[i] * l.k + 0.5) / l.k), (float) (floor(l.partY + at[i + 1] * l.k + 0.5) / l.k));
		layer(l, font, letters, inner, 0, 0);
		if (l.cut != NOCUT)
			upper(l, font, letters, top);
		if (l.version == font->getTextureCacheID())
			break;
	}
}

bool same(const Color32 &a, const Color32 &b) { return !memcmp(&a, &b, sizeof(a)); }

// Only where the picture is neither turned nor stretched; false: it is
bool text(Graphics *gfx, const char *s, size_t size, double x, double y, const Points *around, const Colorf &edge, double cut = NAN,
	const Colorf &top = Colorf())
{
	Font *font = gfx->getFont();
	const float *m = gfx->getTransform().getElements();
	double k = m[0];
	if (!font || k <= 0 || fabs(m[1]) > 1e-4 || fabs(m[4]) > 1e-4 || fabs(m[5] - k) > 1e-4)
		return false;
	double scale = k, px = (float) (k * x + m[12]), py = (float) (k * y + m[13]);
	k = floor(k * 1024 + 0.5) / 1024;
	double X = floor(px + 0.5), Y = floor(py + 0.5);
	double partX = around->at.empty() ? 0 : px - X, partY = around->at.empty() ? 0 : py - Y;
	Colorf inner = gfx->getColor();
	Color32 a = toColor32(inner), b = toColor32(edge), c = toColor32(top);
	int rows = cut == cut ? (int) (floor((float) (scale * cut + m[13]) + 0.5) - Y) : NOCUT;

	static std::string key;
	key.assign(s, size);
	Looks &all = looksOf(font);
	std::vector<Look> *looks = &all.of[key];
	Look *l = nullptr;
	for (Look &o : *looks)
		if (o.around == around && o.k == k && same(o.inner, a) && same(o.edge, b) && same(o.upper, c) && o.cut == rows && o.zoom == scale &&
			 fabs(o.partX - partX) < 1e-3 && fabs(o.partY - partY) < 1e-3)
			l = &o;
	if (!l)
	{
		if (all.count >= KEPT)
		{
			all.of.clear();
			all.count = 0;
			looks = &all.of[key];
		}
		else if (looks->size() >= LOOKS)
		{
			all.count -= looks->size();
			looks->clear();
		}
		looks->push_back(Look {around, a, b, c, k, scale, partX, partY, rows, 0});
		all.count++;
		l = &looks->back();
		make(*l, font, key, inner, edge, top);
	}
	else if (l->version != font->getTextureCacheID())
		make(*l, font, key, inner, edge, top);

	for (const Font::DrawCommand &c : l->commands)
	{
		Request d;
		d.formats[0] = Font::vertexFormat;
		d.indexMode = ORDER_QUADS;
		d.vertexCount = c.vertexcount;
		d.texture = c.texture;
		Font::GlyphVertex *to = (Font::GlyphVertex *) request(gfx, d).stream[0];
		const Font::GlyphVertex *from = &l->corners[c.startvertex];
		const float zoom = (float) scale, left = (float) X, top = (float) Y;
		for (int i = 0; i < c.vertexcount; i++)
		{
			to[i] = from[i];
			to[i].x = from[i].x * zoom + left;
			to[i].y = from[i].y * zoom + top;
		}
	}
	return true;
}

// One text as LÖVE draws it, but beginning on a whole px
void once(Graphics *gfx, const std::vector<Words> &s, double x, double y, float turn = 0, float sx = 1, float sy = 1, float ox = 0,
	float oy = 0)
{
	Vector2 p = gfx->transformPoint(Vector2((float) x, (float) y));
	p = gfx->inverseTransformPoint(Vector2((float) floor(p.x + 0.5), (float) floor(p.y + 0.5)));
	gfx->print(s, Matrix4(p.x, p.y, turn, sx, sy, ox, oy, 0, 0));
}

int other = LUA_NOREF; // the function of fallback()

int print(lua_State *L)
{
	int n = lua_gettop(L), kind = lua_type(L, 1);
	bool simple = (kind == LUA_TSTRING || kind == LUA_TNUMBER) && n <= 8;
	for (int i = 2; simple && i <= n; i++)
		simple = lua_type(L, i) == LUA_TNUMBER || lua_isnil(L, i);
	if (!simple)
	{
		if (other == LUA_NOREF)
			return luaL_error(L, "text expected");
		lua_rawgeti(L, LUA_REGISTRYINDEX, other);
		lua_insert(L, 1);
		lua_call(L, n, 0);
		return 0;
	}
	size_t size;
	const char *s = lua_tolstring(L, 1, &size);
	double x = luaL_optnumber(L, 2, 0), y = luaL_optnumber(L, 3, 0);
	float turn = luaL_optnumber(L, 4, 0), sx = luaL_optnumber(L, 5, 1), sy = luaL_optnumber(L, 6, sx);
	float ox = luaL_optnumber(L, 7, 0), oy = luaL_optnumber(L, 8, 0);
	luax_catchexcept(L, [&]() {
		Graphics *gfx = lg();
		if (turn == 0 && sx == 1 && sy == 1 && ox == 0 && oy == 0 && text(gfx, s, size, x, y, &NONE, Colorf()))
			return;
		once(gfx, {{std::string(s, size), Colorf(1, 1, 1, 1)}}, x, y, turn, sx, sy, ox, oy);
	});
	return 0;
}

Colorf color(lua_State *L, int i, double strong)
{
	double c[4];
	luaL_checktype(L, i, LUA_TTABLE);
	for (int k = 0; k < 4; k++)
	{
		lua_rawgeti(L, i, k + 1);
		c[k] = luaL_optnumber(L, -1, 1);
		lua_pop(L, 1);
	}
	return clamped(c[0], c[1], c[2], c[3] * strong);
}

// The text at place 1, as a string
const char *words(lua_State *L, size_t *size)
{
	if (!lua_isstring(L, 1))
	{
		lua_getglobal(L, "tostring");
		lua_pushvalue(L, 1);
		lua_call(L, 1, 1);
		lua_replace(L, 1);
	}
	return luaL_checklstring(L, 1, size);
}

int outlined(lua_State *L)
{
	size_t size;
	const char *s = words(L, &size);
	double x = luaL_checknumber(L, 2), y = luaL_checknumber(L, 3);
	luaL_checktype(L, 4, LUA_TTABLE);
	const Points *around = ring(L, 4);
	Colorf edge = color(L, 6, luaL_optnumber(L, 7, 1)), inner = color(L, 9, luaL_optnumber(L, 10, 1));
	Font *font = luax_checktype<Font>(L, 8);
	luax_catchexcept(L, [&]() {
		Graphics *gfx = lg();
		gfx->setFont(font);
		gfx->setColor(inner);
		if (text(gfx, s, size, x, y, around, edge))
			return;
		std::vector<Words> one = {{std::string(s, size), Colorf(1, 1, 1, 1)}};
		gfx->setColor(edge);
		for (size_t i = 0; i + 1 < around->at.size(); i += 2)
			once(gfx, one, x + around->at[i], y + around->at[i + 1]);
		gfx->setColor(inner);
		once(gfx, one, x, y);
	});
	return 0;
}

// -> false: it is turned or stretched, so src/ui/skin.lua draws it in parts
int label(lua_State *L)
{
	static const Points AROUND = {{-1, -1, -1, 0, -1, 1, 0, -1, 0, 1, 1, -1, 1, 0, 1, 1}};
	size_t size;
	const char *s = words(L, &size);
	double x = luaL_checknumber(L, 2), y = luaL_checknumber(L, 3), cut = luaL_checknumber(L, 8);
	Font *font = luax_checktype<Font>(L, 4);
	Colorf top = color(L, 5, 1), bottom = color(L, 6, 1), edge = color(L, 7, 1);
	bool done = false;
	luax_catchexcept(L, [&]() {
		Graphics *gfx = lg();
		gfx->setFont(font);
		gfx->setColor(bottom);
		done = text(gfx, s, size, x, y, &AROUND, edge, cut, top);
		gfx->setColor(top);
	});
	lua_pushboolean(L, done);
	return 1;
}

int fallback(lua_State *L)
{
	luaL_checktype(L, 1, LUA_TFUNCTION);
	luaL_unref(L, LUA_REGISTRYINDEX, other);
	lua_settop(L, 1);
	other = luaL_ref(L, LUA_REGISTRYINDEX);
	return 0;
}

// Sprites ----------------------------------------------------------------------------------------------------------------------------------------

struct Frame { int picture, ticks; float ax, ay; bool flip; };
struct Anim { std::vector<Frame> frames; int ticks; };

struct Strip
{
	StrongRef<Texture> image;
	std::vector<StrongRef<Quad>> quads; // the pictures, one below the other
	std::unordered_map<int, Anim> anims;
	Strip *below; // its shadow
	int ref;      // keeps that
	int w, h;
};

const char *STRIP = "dgms.strip";

float field(lua_State *L, const char *name)
{
	lua_getfield(L, -1, name);
	float v = (float) lua_tonumber(L, -1);
	lua_pop(L, 1);
	return v;
}

int strip(lua_State *L)
{
	Texture *image = luax_checktype<Texture>(L, 1);
	int w = luaL_checkinteger(L, 2), h = luaL_checkinteger(L, 3), count = luaL_checkinteger(L, 4);
	luaL_checktype(L, 5, LUA_TTABLE);
	Strip *below = lua_isnoneornil(L, 6) ? nullptr : *(Strip **) luaL_checkudata(L, 6, STRIP);
	Strip **box = (Strip **) lua_newuserdata(L, sizeof(Strip *));
	Strip *s = *box = new Strip;
	luaL_getmetatable(L, STRIP);
	lua_setmetatable(L, -2);
	s->image.set(image);
	s->w = w, s->h = h, s->below = below, s->ref = LUA_NOREF;
	if (below)
	{
		lua_pushvalue(L, 6);
		s->ref = luaL_ref(L, LUA_REGISTRYINDEX);
	}
	for (int i = 0; i < count; i++)
	{
		Quad::Viewport v = {0, (double) i * h, (double) w, (double) h};
		s->quads.emplace_back(lg()->newQuad(v, w, (double) h * count), Acquire::NORETAIN);
	}
	lua_pushnil(L);
	while (lua_next(L, 5))
	{
		if (lua_type(L, -2) == LUA_TNUMBER && lua_istable(L, -1) && lua_objlen(L, -1) > 0)
		{
			Anim &a = s->anims[(int) lua_tointeger(L, -2)];
			a.ticks = 0;
			int n = (int) lua_objlen(L, -1);
			for (int i = 1; i <= n; i++)
			{
				lua_rawgeti(L, -1, i);
				Frame f;
				f.picture = (int) field(L, "frame");
				f.ticks = std::max(1, (int) field(L, "ticks"));
				f.ax = field(L, "ax"), f.ay = field(L, "ay");
				lua_getfield(L, -1, "flip");
				f.flip = lua_toboolean(L, -1);
				lua_pop(L, 2);
				a.ticks += f.ticks;
				a.frames.push_back(f);
			}
		}
		lua_pop(L, 1);
	}
	return 1;
}

int stripGone(lua_State *L)
{
	Strip **box = (Strip **) luaL_checkudata(L, 1, STRIP);
	if (*box)
		luaL_unref(L, LUA_REGISTRYINDEX, (*box)->ref);
	delete *box;
	*box = nullptr;
	return 0;
}

void show(Graphics *gfx, const Strip *s, int anim, double ticks, float x, float y, float alpha, int picture, bool bare)
{
	auto a = s->anims.find(anim);
	if (a == s->anims.end())
		a = s->anims.find(0);
	if (a == s->anims.end())
		return;
	if (s->below && !bare)
		show(gfx, s->below, 0, 0, x, y, alpha, -1, false);
	ticks = floor(ticks);
	int left = (int) (ticks - floor(ticks / a->second.ticks) * a->second.ticks);
	const Frame *f = &a->second.frames[0];
	for (const Frame &o : a->second.frames)
		if ((left -= o.ticks) < 0)
		{
			f = &o;
			break;
		}
	int n = picture >= 0 && picture < (int) s->quads.size() ? picture : f->picture;
	if (n < 0 || n >= (int) s->quads.size())
		return;
	gfx->setColor(Colorf(1, 1, 1, alpha));
	x -= f->ax, y -= f->ay;
	if (!onCanvas(gfx)) // nothing of it on the screen
	{
		Vector2 p = gfx->transformPoint(Vector2(x, y)), q = gfx->transformPoint(Vector2(x + s->w, y + s->h));
		if (std::max(p.x, q.x) < 0 || std::max(p.y, q.y) < 0 || std::min(p.x, q.x) > gfx->getPixelWidth()
			|| std::min(p.y, q.y) > gfx->getPixelHeight())
			if (gfx->getTransform().getElements()[1] == 0) // not turned
				return;
	}
	gfx->draw(s->image.get(), s->quads[n].get(), Matrix4(x + (f->flip ? s->w : 0), y, 0, f->flip ? -1 : 1, 1, 0, 0, 0, 0));
}

int sprite(lua_State *L)
{
	Strip *s = *(Strip **) luaL_checkudata(L, 1, STRIP);
	int anim = (int) luaL_checknumber(L, 2);
	double ticks = luaL_checknumber(L, 3);
	float x = luaL_checknumber(L, 4), y = luaL_checknumber(L, 5);
	float alpha = lua_toboolean(L, 6) ? luaL_checknumber(L, 6) : 1;
	int picture = lua_toboolean(L, 7) ? (int) luaL_checknumber(L, 7) : -1;
	bool bare = lua_toboolean(L, 8);
	luax_catchexcept(L, [&]() { show(lg(), s, anim, ticks, x, y, alpha, picture, bare); });
	return 0;
}

// Boxes and panels -------------------------------------------------------------------------------------------------------------------------------

double density = 1; // px of the screen for one of the view

int scaled(lua_State *L)
{
	density = luaL_checknumber(L, 1);
	return 0;
}

double whole(double v) { return floor(v * density + 0.5) / density; }
double orOne(lua_State *L, int i) { return lua_toboolean(L, i) ? luaL_checknumber(L, i) : 1; }

int line(lua_State *L)
{
	static std::unordered_map<double, Points> around;
	size_t size;
	const char *s = words(L, &size);
	double x = whole(luaL_checknumber(L, 2)), y = whole(luaL_checknumber(L, 3)), alpha = orOne(L, 7);
	double far = lua_toboolean(L, 8) ? luaL_checknumber(L, 8) : 1.2;
	Font *font = luax_checktype<Font>(L, 4);
	Colorf inner = color(L, 5, alpha), edge;
	const Points *at = &NONE;
	if (lua_toboolean(L, 6))
	{
		edge = color(L, 6, alpha * alpha);
		Points &p = around[far];
		if (p.at.empty())
			for (int i = 0; i < 8; i++)
				p.at.push_back(cos(i * 2 * LOVE_M_PI / 8) * far), p.at.push_back(sin(i * 2 * LOVE_M_PI / 8) * far);
		at = &p;
	}
	luax_catchexcept(L, [&]() {
		Graphics *gfx = lg();
		gfx->setFont(font);
		gfx->setColor(inner);
		if (text(gfx, s, size, x, y, at, edge))
			return;
		std::vector<Words> one = {{std::string(s, size), Colorf(1, 1, 1, 1)}};
		gfx->setColor(edge);
		for (size_t i = 0; i + 1 < at->at.size(); i += 2)
			once(gfx, one, x + at->at[i], y + at->at[i + 1]);
		gfx->setColor(inner);
		once(gfx, one, x, y);
	});
	return 0;
}

int set(lua_State *L)
{
	lg()->setColor(color(L, 1, orOne(L, 2)));
	return 0;
}

int fill(lua_State *L)
{
	float x = luaL_checknumber(L, 1), y = luaL_checknumber(L, 2), w = luaL_checknumber(L, 3), h = luaL_checknumber(L, 4);
	Colorf c = color(L, 5, orOne(L, 6));
	luax_catchexcept(L, [&]() {
		lg()->setColor(c);
		lg()->rectangle(Graphics::DRAW_FILL, x, y, w, h);
	});
	return 0;
}

int bar(lua_State *L)
{
	double x = luaL_checknumber(L, 1), y = luaL_checknumber(L, 2), w = luaL_checknumber(L, 3), h = luaL_checknumber(L, 4);
	double part = std::min(1.0, std::max(0.0, (double) luaL_checknumber(L, 5)));
	Colorf c = color(L, 6, 1), ground = color(L, 7, 1);
	luaL_checktype(L, 8, LUA_TTABLE);
	lua_rawgeti(L, 8, 1);
	lua_rawgeti(L, 8, 2);
	double strong = luaL_checknumber(L, -2), share = luaL_checknumber(L, -1);
	luax_catchexcept(L, [&]() {
		Graphics *gfx = lg();
		gfx->setColor(ground);
		gfx->rectangle(Graphics::DRAW_FILL, x - 1, y - 1, w + 2, h + 2);
		gfx->setColor(c);
		gfx->rectangle(Graphics::DRAW_FILL, x, y, w * part, h);
		gfx->setColor(clamped(1, 1, 1, strong));
		gfx->rectangle(Graphics::DRAW_FILL, x, y, w * part, h * share);
	});
	return 0;
}

// A picture of colours that are multiplied already, with its middle at x, y
int put(lua_State *L)
{
	Texture *image = luax_checktype<Texture>(L, 1);
	double x = luaL_checknumber(L, 2), y = luaL_checknumber(L, 3), size = orOne(L, 6);
	bool turned = lua_toboolean(L, 4);
	double turn = turned ? luaL_checknumber(L, 4) : 0;
	float a = orOne(L, 5);
	double k = size / density, w = image->getWidth() / 2.0, h = image->getHeight() / 2.0;
	if (!turned && size == 1)
		x = whole(x - w * k) + w * k, y = whole(y - h * k) + h * k;
	luax_catchexcept(L, [&]() {
		Graphics *gfx = lg();
		gfx->setColor(Colorf(a, a, a, a));
		blend(gfx, true);
		gfx->draw(image, Matrix4(x, y, turn, k, k, w, h, 0, 0));
		blend(gfx, false);
	});
	return 0;
}

// A picture whose upper left corner is x, y, on a whole px
int part(lua_State *L)
{
	Texture *image = luax_checktype<Texture>(L, 1);
	double x = whole(luaL_checknumber(L, 2)), y = whole(luaL_checknumber(L, 3));
	float a = orOne(L, 4);
	luax_catchexcept(L, [&]() {
		lg()->setColor(Colorf(1, 1, 1, a));
		lg()->draw(image, Matrix4(x, y, 0, 1, 1, 0, 0, 0, 0));
	});
	return 0;
}

std::vector<Vector2> corners;
std::vector<Color32> shades;

// The points of the list { x, y, x, y, ... } at place i
void points(lua_State *L, int i)
{
	luaL_checktype(L, i, LUA_TTABLE);
	int n = (int) lua_objlen(L, i) / 2;
	if (n < 3)
		luaL_error(L, "Need at least three points");
	corners.resize(n);
	for (int k = 0; k < n; k++)
	{
		lua_rawgeti(L, i, 2 * k + 1);
		lua_rawgeti(L, i, 2 * k + 2);
		corners[k] = Vector2((float) luaL_checknumber(L, -2), (float) luaL_checknumber(L, -1));
		lua_pop(L, 2);
	}
}

int outline(lua_State *L)
{
	points(L, 1);
	float width = luaL_checknumber(L, 2);
	Colorf c = color(L, 3, orOne(L, 4));
	corners.push_back(corners[0]);
	luax_catchexcept(L, [&]() {
		lg()->setColor(c);
		lg()->setLineWidth(width);
		lg()->polygon(Graphics::DRAW_LINE, corners.data(), corners.size());
	});
	return 0;
}

int halo(lua_State *L)
{
	points(L, 1);
	int rings = (int) luaL_checknumber(L, 2);
	double step = luaL_checknumber(L, 3), base = luaL_optnumber(L, 6, 0);
	Colorf c = color(L, 4, orOne(L, 5));
	corners.push_back(corners[0]);
	luax_catchexcept(L, [&]() {
		lg()->setColor(c);
		for (int i = rings; i > 0; i--)
		{
			lg()->setLineWidth((float) (base + i * step));
			lg()->polygon(Graphics::DRAW_LINE, corners.data(), corners.size());
		}
	});
	return 0;
}

struct Shade { double c[4]; };

Shade shade(lua_State *L, int i)
{
	Shade s;
	luaL_checktype(L, i, LUA_TTABLE);
	for (int k = 0; k < 4; k++)
	{
		lua_rawgeti(L, i, k + 1);
		s.c[k] = luaL_optnumber(L, -1, 1);
		lua_pop(L, 1);
	}
	return s;
}

// As a mesh of LÖVE keeps it: cut off, not rounded
Color32 between(const Shade &a, const Shade &b, double k)
{
	unsigned char v[4];
	for (int i = 0; i < 4; i++)
		v[i] = (unsigned char) (std::min(1.0, std::max(0.0, a.c[i] + (b.c[i] - a.c[i]) * k)) * 255.0);
	return Color32(v[0], v[1], v[2], v[3]);
}

// corners and shades, the way a mesh of LÖVE shows them, but together with what is drawn before and after
void flush(lua_State *L, Order mode)
{
	luax_catchexcept(L, [&]() {
		Graphics *gfx = lg();
		gfx->setColor(Colorf(1, 1, 1, 1));
		const Matrix4 &t = gfx->getTransform();
		bool flat = t.isAffine2DTransform();
		Request d;
		d.formats[0] = flatFormat(flat);
		d.formats[1] = Format::RGBAub;
		d.indexMode = mode;
		d.vertexCount = (int) corners.size();
		Room to = request(gfx, d);
		if (flat)
			t.transformXY((Vector2 *) to.stream[0], corners.data(), d.vertexCount);
		else
			t.transformXY0((Vector3 *) to.stream[0], corners.data(), d.vertexCount);
		memcpy(to.stream[1], shades.data(), sizeof(Color32) * shades.size());
	});
}

// Colours the corners from one side to the other
void across(const Shade &from, const Shade &to, bool sideways)
{
	double low = 1e9, high = -1e9;
	for (const Vector2 &p : corners)
	{
		double v = sideways ? p.x : p.y;
		low = std::min(low, v), high = std::max(high, v);
	}
	shades.clear();
	for (const Vector2 &p : corners)
		shades.push_back(between(from, to, ((sideways ? p.x : p.y) - low) / std::max(0.01, high - low)));
}

int shaded(lua_State *L)
{
	points(L, 1);
	across(shade(L, 2), shade(L, 3), lua_toboolean(L, 4));
	flush(L, ORDER_FAN);
	return 0;
}

int band(lua_State *L)
{
	float x = luaL_checknumber(L, 1), y = luaL_checknumber(L, 2);
	float r = luaL_checknumber(L, 1) + luaL_checknumber(L, 3), b = luaL_checknumber(L, 2) + luaL_checknumber(L, 4);
	corners.assign({Vector2(x, y), Vector2(r, y), Vector2(r, b), Vector2(x, b)});
	across(shade(L, 5), shade(L, 6), lua_toboolean(L, 7));
	flush(L, ORDER_FAN);
	return 0;
}

int disc(lua_State *L)
{
	double r = luaL_checknumber(L, 1);
	Shade inner = shade(L, 2), outer = shade(L, 3);
	corners.assign(1, Vector2(0, 0));
	shades.assign(1, between(inner, inner, 0));
	Color32 edge = between(outer, outer, 0);
	for (int i = 0; i <= 72; i++)
	{
		double a = i / 72.0 * 2 * LOVE_M_PI;
		corners.push_back(Vector2((float) (cos(a) * r), (float) (sin(a) * r)));
		shades.push_back(edge);
	}
	flush(L, ORDER_FAN);
	return 0;
}

int sector(lua_State *L)
{
	double r1 = luaL_checknumber(L, 1), r2 = luaL_checknumber(L, 2), a = luaL_checknumber(L, 3), b = luaL_checknumber(L, 4);
	Shade inner = shade(L, 5), outer = shade(L, 6);
	Color32 c1 = between(inner, inner, 0), c2 = between(outer, outer, 0);
	int n = std::max(4, (int) ceil((b - a) * r2 / 2));
	corners.clear();
	shades.clear();
	for (int i = 0; i <= n; i++)
	{
		double t = a + (b - a) * i / n, c = cos(t), s = sin(t);
		corners.push_back(Vector2((float) (c * r1), (float) (s * r1)));
		corners.push_back(Vector2((float) (c * r2), (float) (s * r2)));
		shades.push_back(c1);
		shades.push_back(c2);
	}
	flush(L, ORDER_STRIP);
	return 0;
}

} // namespace

// The game starts anew inside the program ("restart"), with a new Lua and new pictures: nothing of the old ones may stay
static int over(lua_State *)
{
	cache.clear();
	rings.clear();
	other = LUA_NOREF;
	return 0;
}

extern "C" int luaopen_dgms_draw(lua_State *L)
{
	lua_newuserdata(L, 1); // younger than LÖVE's modules, so it goes before them
	lua_newtable(L);
	lua_pushcfunction(L, over);
	lua_setfield(L, -2, "__gc");
	lua_setmetatable(L, -2);
	luaL_ref(L, LUA_REGISTRYINDEX);
	luaL_newmetatable(L, STRIP);
	lua_pushcfunction(L, stripGone);
	lua_setfield(L, -2, "__gc");
	lua_pop(L, 1);
	static const luaL_Reg functions[] = {
		{"outlined", outlined}, {"label", label}, {"print", print}, {"fallback", fallback}, {"strip", strip}, {"sprite", sprite},
		{"scale", scaled}, {"line", line}, {"set", set}, {"fill", fill}, {"bar", bar}, {"put", put}, {"part", part}, {"outline", outline},
		{"halo", halo}, {"shaded", shaded}, {"band", band}, {"disc", disc}, {"sector", sector}, {nullptr, nullptr}};
	lua_newtable(L);
	luaL_setfuncs(L, functions, 0);
	lua_pushinteger(L, 3); // src/core/cdraw.lua asks for it
	lua_setfield(L, -2, "version");
	return 1;
}
