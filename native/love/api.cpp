#include "love/api.h"
#include <cstdarg>
#include <cstdio>
#include <typeinfo>

namespace dgms::love {

void fail(const char *format, ...)
{
	char text[1024];
	va_list a;
	va_start(a, format);
	vsnprintf(text, sizeof text, format, a);
	va_end(a);
	throw Error(text);
}

namespace {
char THINGS = 1, MARK = 2; // keys in the registry; MARK stands in the metatables of all things

int gone(lua_State *L)
{
	auto **p = static_cast<Thing **>(lua_touserdata(L, 1));
	if (*p && --(*p)->refs == 0) delete *p;
	*p = nullptr;
	return 0;
}
int release(lua_State *L)
{
	Thing *t = thing(L, 1);
	if (t) {
		lua_pushlightuserdata(L, &THINGS);
		lua_rawget(L, LUA_REGISTRYINDEX);
		lua_pushlightuserdata(L, t);
		lua_pushnil(L);
		lua_rawset(L, -3);
		gone(L);
	}
	lua_pushboolean(L, t != nullptr);
	return 1;
}
int typeName(lua_State *L)
{
	Thing *t = thing(L, 1);
	lua_pushstring(L, t ? t->type() : "Object");
	return 1;
}
int typeOf(lua_State *L)
{
	Thing *t = thing(L, 1);
	lua_pushboolean(L, t && t->is(luaL_checkstring(L, 2)));
	return 1;
}
int text(lua_State *L)
{
	Thing *t = thing(L, 1);
	lua_pushfstring(L, "%s: %p", t ? t->type() : "Object", static_cast<void *>(t));
	return 1;
}
bool metatable(lua_State *L, const char *type) // leaves it on the stack
{
	lua_pushfstring(L, "dgms.%s", type);
	lua_rawget(L, LUA_REGISTRYINDEX);
	if (!lua_isnil(L, -1)) return true;
	lua_pop(L, 1);
	lua_newtable(L);
	lua_pushlightuserdata(L, &MARK);
	lua_pushboolean(L, 1);
	lua_rawset(L, -3);
	lua_newtable(L);
	static const luaL_Reg all[] = {{"release", release}, {"type", typeName}, {"typeOf", typeOf}, {nullptr, nullptr}};
	luaL_register(L, nullptr, all);
	lua_setfield(L, -2, "__index");
	lua_pushcfunction(L, gone);
	lua_setfield(L, -2, "__gc");
	lua_pushcfunction(L, text);
	lua_setfield(L, -2, "__tostring");
	lua_pushfstring(L, "dgms.%s", type);
	lua_pushvalue(L, -2);
	lua_rawset(L, LUA_REGISTRYINDEX);
	return false;
}
} // namespace

void push(lua_State *L, Thing *t)
{
	if (!t) {
		lua_pushnil(L);
		return;
	}
	lua_pushlightuserdata(L, &THINGS);
	lua_rawget(L, LUA_REGISTRYINDEX);
	if (lua_isnil(L, -1)) {
		lua_pop(L, 1);
		lua_newtable(L);
		lua_newtable(L);
		lua_pushliteral(L, "v");
		lua_setfield(L, -2, "__mode");
		lua_setmetatable(L, -2);
		lua_pushlightuserdata(L, &THINGS);
		lua_pushvalue(L, -2);
		lua_rawset(L, LUA_REGISTRYINDEX);
	}
	lua_pushlightuserdata(L, t);
	lua_rawget(L, -2);
	if (!lua_isnil(L, -1)) {
		lua_remove(L, -2);
		return;
	}
	lua_pop(L, 1);
	auto **p = static_cast<Thing **>(lua_newuserdata(L, sizeof(Thing *)));
	*p = t;
	t->refs++;
	metatable(L, t->type());
	lua_setmetatable(L, -2);
	lua_pushlightuserdata(L, t);
	lua_pushvalue(L, -2);
	lua_rawset(L, -4);
	lua_remove(L, -2);
}

Thing *thing(lua_State *L, int at)
{
	if (lua_type(L, at) != LUA_TUSERDATA || !lua_getmetatable(L, at)) return nullptr;
	lua_pushlightuserdata(L, &MARK);
	lua_rawget(L, -2);
	bool ours = lua_toboolean(L, -1);
	lua_pop(L, 2);
	return ours ? *static_cast<Thing **>(lua_touserdata(L, at)) : nullptr;
}

void methods(lua_State *L, const char *type, const luaL_Reg *list, const char *more)
{
	metatable(L, type);
	lua_getfield(L, -1, "__index");
	if (list) luaL_register(L, nullptr, list);
	if (more) {
		if (luaL_loadstring(L, more)) lua_error(L);
		lua_pushvalue(L, -2);
		lua_call(L, 1, 0);
	}
	lua_pop(L, 2);
}

static void module(lua_State *L, const char *name)
{
	lua_getglobal(L, "love");
	if (lua_isnil(L, -1)) {
		lua_pop(L, 1);
		lua_newtable(L);
		lua_pushvalue(L, -1);
		lua_setglobal(L, "love");
	}
	lua_getfield(L, -1, name);
	if (lua_isnil(L, -1)) {
		lua_pop(L, 1);
		lua_newtable(L);
		lua_pushvalue(L, -1);
		lua_setfield(L, -3, name);
		// require("love.data")
		lua_getglobal(L, "package");
		lua_getfield(L, -1, "loaded");
		lua_pushfstring(L, "love.%s", name);
		lua_pushvalue(L, -4);
		lua_rawset(L, -3);
		lua_pop(L, 2);
	}
	lua_remove(L, -2);
}
void field(lua_State *L, const char *m, const char *name, lua_CFunction f)
{
	module(L, m);
	lua_pushcfunction(L, f);
	lua_setfield(L, -2, name);
	lua_pop(L, 1);
}
void part(lua_State *L, const char *m, const luaL_Reg *list)
{
	module(L, m);
	luaL_register(L, nullptr, list);
	lua_pop(L, 1);
}

static int version(lua_State *L)
{
#ifdef __vita__ // the game writes its programs in GLSL 1.00 then
	lua_pushinteger(L, 11);
	lua_pushinteger(L, 5);
#else
	lua_pushinteger(L, 12);
	lua_pushinteger(L, 0);
#endif
	lua_pushinteger(L, 0);
	lua_pushliteral(L, "dgms native");
	return 4;
}

void openAll(lua_State *L, bool window)
{
	openData(L);
	openFiles(L);
	openImage(L);
	openSystem(L);
	openThread(L);
	if (window) {
		openGraphics(L);
		openFont(L);
		openAudio(L);
	}
	lua_getglobal(L, "love");
	lua_pushcfunction(L, version);
	lua_setfield(L, -2, "getVersion");
	lua_pushinteger(L, 12);
	lua_setfield(L, -2, "_version_major");
	lua_pushinteger(L, 0);
	lua_setfield(L, -2, "_version_minor");
	lua_pushliteral(L, "12.0");
	lua_setfield(L, -2, "_version");
#if defined(_WIN32)
	lua_pushliteral(L, "Windows");
#elif defined(__ANDROID__)
	lua_pushliteral(L, "Android");
#elif defined(__vita__)
	lua_pushliteral(L, "Vita");
#else
	lua_pushliteral(L, "Linux");
#endif
	lua_setfield(L, -2, "_os");
	lua_pop(L, 1);
}

} // namespace dgms::love
