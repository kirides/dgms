// The module utf8 of Lua 5.3, which LÖVE brings along and LuaJIT does not
#include "love/api.h"

namespace dgms::love {
namespace {
int decode(const uint8_t *s, const uint8_t *end, uint32_t &c) // how many bytes, 0: not valid
{
	if (s >= end) return 0;
	if (*s < 0x80) return c = *s, 1;
	int n = *s >> 5 == 6 ? 2 : *s >> 4 == 14 ? 3 : *s >> 3 == 30 ? 4 : 0;
	if (!n || end - s < n) return 0;
	c = *s & (0x7fu >> n);
	for (int i = 1; i < n; i++) {
		if (s[i] >> 6 != 2) return 0;
		c = c << 6 | (s[i] & 63);
	}
	static const uint32_t least[] = {0, 0, 0x80, 0x800, 0x10000};
	return c < least[n] || c > 0x10ffff || (c >= 0xd800 && c < 0xe000) ? 0 : n;
}
ptrdiff_t place(lua_State *L, int at, ptrdiff_t otherwise, size_t n)
{
	ptrdiff_t i = ptrdiff_t(luaL_optnumber(L, at, double(otherwise)));
	return i >= 0 ? i : size_t(-i) > n ? 0 : ptrdiff_t(n) + i + 1;
}
int len(lua_State *L)
{
	size_t n;
	auto *s = reinterpret_cast<const uint8_t *>(luaL_checklstring(L, 1, &n));
	ptrdiff_t i = place(L, 2, 1, n), j = place(L, 3, -1, n), count = 0;
	luaL_argcheck(L, 1 <= i && i - 1 <= ptrdiff_t(n), 2, "initial position out of string");
	luaL_argcheck(L, j <= ptrdiff_t(n), 3, "final position out of string");
	for (i--; i < j; count++) {
		uint32_t c;
		int k = decode(s + i, s + n, c);
		if (!k) return lua_pushnil(L), lua_pushnumber(L, double(i + 1)), 2;
		i += k;
	}
	return lua_pushnumber(L, double(count)), 1;
}
int codepoint(lua_State *L)
{
	size_t n;
	auto *s = reinterpret_cast<const uint8_t *>(luaL_checklstring(L, 1, &n));
	ptrdiff_t i = place(L, 2, 1, n), j = place(L, 3, i, n);
	luaL_argcheck(L, i >= 1, 2, "out of range");
	luaL_argcheck(L, j <= ptrdiff_t(n), 3, "out of range");
	int out = 0;
	for (i--; i < j; out++) {
		uint32_t c;
		int k = decode(s + i, s + n, c);
		if (!k) return luaL_error(L, "invalid UTF-8 code");
		luaL_checkstack(L, 1, "string slice too long");
		lua_pushnumber(L, c);
		i += k;
	}
	return out;
}
int chars(lua_State *L)
{
	luaL_Buffer b;
	int n = lua_gettop(L);
	luaL_buffinit(L, &b);
	for (int i = 1; i <= n; i++) {
		double v = luaL_checknumber(L, i);
		luaL_argcheck(L, v >= 0 && v <= 0x10ffff, i, "value out of range");
		uint32_t c = uint32_t(v);
		if (c < 0x80) luaL_addchar(&b, char(c));
		else {
			int more = c < 0x800 ? 1 : c < 0x10000 ? 2 : 3;
			luaL_addchar(&b, char((0xf00u >> more & 0xff) | c >> (6 * more)));
			while (more-- > 0) luaL_addchar(&b, char(0x80 | (c >> (6 * more) & 63)));
		}
	}
	return luaL_pushresult(&b), 1;
}
int offset(lua_State *L)
{
	size_t size;
	auto *s = reinterpret_cast<const uint8_t *>(luaL_checklstring(L, 1, &size));
	auto inside = [&](ptrdiff_t i) { return i < ptrdiff_t(size) && s[i] >> 6 == 2; };
	ptrdiff_t n = ptrdiff_t(luaL_checknumber(L, 2)), len = ptrdiff_t(size), i = place(L, 3, n >= 0 ? 1 : len + 1, size) - 1;
	luaL_argcheck(L, 0 <= i && i <= len, 3, "position out of range");
	if (n == 0) {
		while (i > 0 && inside(i)) i--;
		return lua_pushnumber(L, double(i + 1)), 1;
	}
	if (inside(i)) return luaL_error(L, "initial position is a continuation byte");
	if (n < 0) {
		while (n < 0 && i > 0) {
			do i--;
			while (i > 0 && inside(i));
			n++;
		}
	} else {
		n--;
		while (n > 0 && i < len) {
			do i++;
			while (inside(i));
			n--;
		}
	}
	n == 0 ? lua_pushnumber(L, double(i + 1)) : lua_pushnil(L);
	return 1;
}
int step(lua_State *L)
{
	size_t n;
	auto *s = reinterpret_cast<const uint8_t *>(luaL_checklstring(L, 1, &n));
	size_t i = size_t(lua_tonumber(L, 2));
	if (i > 0)
		do i++;
		while (i <= n && s[i - 1] >> 6 == 2);
	else i = 1;
	if (i > n) return 0;
	uint32_t c;
	if (!decode(s + i - 1, s + n, c)) return luaL_error(L, "invalid UTF-8 code");
	return lua_pushnumber(L, double(i)), lua_pushnumber(L, c), 2;
}
int codes(lua_State *L)
{
	luaL_checkstring(L, 1);
	return lua_pushcfunction(L, step), lua_pushvalue(L, 1), lua_pushnumber(L, 0), 3;
}
} // namespace

int openUtf8(lua_State *L)
{
	static const luaL_Reg all[] = {{"len", len}, {"codepoint", codepoint}, {"char", chars}, {"offset", offset}, {"codes", codes}, {nullptr, nullptr}};
	lua_newtable(L);
	for (const luaL_Reg *r = all; r->name; r++) lua_pushcfunction(L, r->func), lua_setfield(L, -2, r->name);
	lua_pushlstring(L, "[\0-\x7F\xC2-\xF4][\x80-\xBF]*", 14);
	return lua_setfield(L, -2, "charpattern"), 1;
}
} // namespace dgms::love
