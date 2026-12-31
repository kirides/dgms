#define DGMS_VIEWS_HERE
#include "store.h"
#include "views.h"
#include <algorithm>

namespace dgms {

Counts counts;
double (*ownRandom)(double) = nullptr;
lua_CFunction ownRandomLua = nullptr;

namespace {

char LINK = 0, VIEWS = 0, REFS = 0, REFOF = 0, META = 0, VIEWMETA = 0; // their addresses are keys
lua_State *current = nullptr;
lua_State *mainState = nullptr;
int depth = 0; // of functions of the engine that run: objects that only they know must not be freed

void key(lua_State *L, const char *k) { lua_pushlightuserdata(L, (void *) k); }
double address(const Object *o) { return (double) (uintptr_t) o; } // the key in VIEWS: a number, which the compiled code of Lua can make, too

struct Enter {
	lua_State *was;
	Enter(lua_State *L) : was(current)
	{
		current = L;
		depth++;
	}
	~Enter()
	{
		current = was;
		depth--;
	}
};

// Errors of C++ become errors of Lua here, after everything of C++ has been cleaned up
template <class F> int guard(lua_State *L, F f)
{
	char why[1024];
	try {
		Enter e(L);
		return f();
	} catch (const std::exception &e) {
		snprintf(why, sizeof why, "%s", e.what());
	}
	luaL_where(L, 1);
	lua_pushstring(L, why);
	lua_concat(L, 2);
	return lua_error(L);
}

struct Link {
	Object *o;
};

// Text of Lua to ours: the address in Lua's memory tells quickly, the letters decide
struct Cached {
	const char *lua;
	String *own;
} cache[4096];
String *text(lua_State *L, int at)
{
	size_t n;
	const char *s = lua_tolstring(L, at, &n);
	Cached &c = cache[((uintptr_t) s >> 4) & 4095];
	if (c.lua == s && c.own->len == n && !memcmp(c.own->s, s, n)) return c.own;
	c.lua = s;
	return c.own = intern({ s, n });
}

// Things of Lua that the state refers to ----------------------------------------
struct Ref {
	bool used = false, marked = false;
};
std::vector<Ref> refs;
std::vector<uint32_t> freeRefs;

Value refer(lua_State *L, int at)
{
	at = at > 0 ? at : lua_gettop(L) + at + 1;
	key(L, &REFOF);
	lua_rawget(L, LUA_REGISTRYINDEX);
	lua_pushvalue(L, at);
	lua_rawget(L, -2);
	if (!lua_isnil(L, -1)) {
		auto i = (uint32_t) lua_tointeger(L, -1);
		lua_pop(L, 2);
		return Value::lua(i);
	}
	lua_pop(L, 1);
	uint32_t i;
	if (!freeRefs.empty()) {
		i = freeRefs.back();
		freeRefs.pop_back();
	} else {
		i = (uint32_t) refs.size();
		refs.push_back({});
	}
	refs[i].used = true;
	refs[i].marked = false;
	lua_pushvalue(L, at);
	lua_pushinteger(L, i);
	lua_rawset(L, -3);
	key(L, &REFS);
	lua_rawget(L, LUA_REGISTRYINDEX);
	lua_pushvalue(L, at);
	lua_rawseti(L, -2, (int) i + 1);
	lua_pop(L, 2);
	return Value::lua(i);
}

void pushRef(lua_State *L, uint32_t i)
{
	key(L, &REFS);
	lua_rawget(L, LUA_REGISTRYINDEX);
	lua_rawgeti(L, -1, (int) i + 1);
	lua_remove(L, -2);
}

void sweepRefs()
{
	lua_State *L = mainState;
	key(L, &REFS);
	lua_rawget(L, LUA_REGISTRYINDEX);
	key(L, &REFOF);
	lua_rawget(L, LUA_REGISTRYINDEX);
	for (uint32_t i = 0; i < refs.size(); i++) {
		if (refs[i].used && !refs[i].marked) {
			lua_rawgeti(L, -2, (int) i + 1);
			lua_pushnil(L);
			lua_rawset(L, -3);
			lua_pushnil(L);
			lua_rawseti(L, -3, (int) i + 1);
			refs[i].used = false;
			freeRefs.push_back(i);
		}
		refs[i].marked = false;
	}
	lua_pop(L, 2);
}

// Views -------------------------------------------------------------------------
// table t (at the top) stands for o from now on. It must be empty.
void linkTo(lua_State *L, Object *o)
{
	key(L, &LINK);
	auto l = (Link *) lua_newuserdata(L, sizeof(Link));
	l->o = o;
	o->views++;
	counts.views++;
	key(L, &META);
	lua_rawget(L, LUA_REGISTRYINDEX);
	lua_setmetatable(L, -2);
	lua_rawset(L, -3);
	key(L, &VIEWMETA);
	lua_rawget(L, LUA_REGISTRYINDEX);
	lua_setmetatable(L, -2);
	key(L, &VIEWS);
	lua_rawget(L, LUA_REGISTRYINDEX);
	lua_pushnumber(L, address(o));
	lua_pushvalue(L, -3);
	lua_rawset(L, -3);
	lua_pop(L, 1);
}

int linkGone(lua_State *L)
{
	auto l = (Link *) lua_touserdata(L, 1);
	if (l->o) l->o->views--;
	l->o = nullptr;
	return 0;
}

void pushObject(lua_State *L, Object *o)
{
	luaL_checkstack(L, 8, "views");
	if (o->views) {
		key(L, &VIEWS);
		lua_rawget(L, LUA_REGISTRYINDEX);
		lua_pushnumber(L, address(o));
		lua_rawget(L, -2);
		lua_remove(L, -2);
		if (!lua_isnil(L, -1)) return;
		lua_pop(L, 1);
	}
	lua_createtable(L, 0, 1);
	linkTo(L, o);
}

Object *adopt(lua_State *L, int at);

// The table where fields are looked for that one with this metatable (at the top) does not have. false: it does more than that
bool plainMeta(lua_State *L)
{
	int n = 0;
	lua_pushnil(L);
	while (lua_next(L, -2)) {
		bool index = lua_type(L, -2) == LUA_TSTRING && !strcmp(lua_tostring(L, -2), "__index") && lua_istable(L, -1);
		lua_pop(L, 1);
		if (!index) {
			lua_pop(L, 1);
			return false;
		}
		n++;
	}
	return n == 1;
}

Object *adopt(lua_State *L, int at)
{
	luaL_checkstack(L, 12, "too deep to become state");
	at = at > 0 ? at : lua_gettop(L) + at + 1;
	Object *proto = nullptr;
	if (lua_getmetatable(L, at)) {
		if (!plainMeta(L)) {
			lua_pop(L, 1);
			return nullptr;
		}
		lua_getfield(L, -1, "__index");
		proto = viewed(L, -1);
		if (!proto && !(proto = adopt(L, -1))) {
			lua_pop(L, 2);
			return nullptr;
		}
		lua_pop(L, 2);
		lua_pushnil(L);
		lua_setmetatable(L, at);
	}
	size_t fields = 0, items = lua_objlen(L, at);
	lua_pushnil(L);
	while (lua_next(L, at)) {
		if (lua_type(L, -2) == LUA_TSTRING) fields++;
		lua_pop(L, 1);
	}
	Object *o = heap.make(&emptyShape, fields <= Shape::MOST ? fields : 0);
	if (proto) o->sides()->proto = proto;
	counts.adopted++;
	if (items) {
		o->list().reserve(items);
		heap.account((ptrdiff_t) (items * sizeof(Value)));
	}
	lua_pushvalue(L, at);
	linkTo(L, o); // before what is in it, as that may lead back here
	lua_pop(L, 1);
	for (size_t i = 1; i <= items; i++) {
		lua_rawgeti(L, at, (int) i);
		Value v = toValue(L, -1);
		if (i == o->size() + 1) o->push(v);
		else o->set(Value(i), v);
		lua_pop(L, 1);
	}
	lua_pushnil(L);
	while (lua_next(L, at)) {
		if (lua_islightuserdata(L, -2) && lua_touserdata(L, -2) == &LINK) {
			lua_pop(L, 1);
			continue;
		}
		if (lua_type(L, -2) == LUA_TNUMBER) {
			double n = lua_tonumber(L, -2);
			if (!(n >= 1 && n <= (double) items && n == std::floor(n))) o->set(Value(n), toValue(L, -1));
		} else {
			Value k = toValue(L, -2);
			o->set(k, toValue(L, -1));
		}
		lua_pop(L, 1);
		lua_pushvalue(L, -1);
		lua_pushnil(L);
		lua_rawset(L, at);
	}
	return o;
}

int nextIndex(lua_State *L)
{
	Object *o = viewed(L, 1);
	if (!o) return luaL_error(L, "a view of the state expected");
	counts.reads++;
	switch (lua_type(L, 2)) {
	case LUA_TSTRING: push(L, o->get(Value(text(L, 2)))); return 1;
	case LUA_TNUMBER: push(L, o->get(Value(lua_tonumber(L, 2)))); return 1;
	case LUA_TNIL: return 0;
	}
	return guard(L, [&] {
		push(L, o->get(toValue(L, 2)));
		return 1;
	});
}
int newIndex(lua_State *L)
{
	Object *o = viewed(L, 1);
	if (!o) return luaL_error(L, "a view of the state expected");
	counts.writes++;
	return guard(L, [&] {
		Value v = toValue(L, 3);
		if (lua_isnil(L, 2)) fail("index is nil");
		o->set(lua_type(L, 2) == LUA_TSTRING ? Value(text(L, 2)) : toValue(L, 2), v);
		return 0;
	});
}
int length(lua_State *L)
{
	lua_pushnumber(L, (double) viewed(L, 1)->size());
	return 1;
}
int nextOf(lua_State *L)
{
	Object *o = viewed(L, 1);
	if (!o) { // a table of Lua
		luaL_checktype(L, 1, LUA_TTABLE);
		lua_settop(L, 2);
		if (lua_next(L, 1)) return 2;
		lua_pushnil(L);
		return 1;
	}
	lua_settop(L, 2);
	return guard(L, [&] {
		Value k = toValue(L, 2), v;
		if (!o->next(k, v)) {
			lua_pushnil(L);
			return 1;
		}
		push(L, k);
		push(L, v);
		return 2;
	});
}
int pairsOf(lua_State *L)
{
	lua_pushcfunction(L, nextOf);
	lua_pushvalue(L, 1);
	lua_pushnil(L);
	return 3;
}
int inext(lua_State *L)
{
	int i = (int) lua_tointeger(L, 2) + 1;
	Object *o = viewed(L, 1);
	Value v = o ? o->get(Value(i)) : Value();
	if (v.nil()) return 0;
	lua_pushinteger(L, i);
	push(L, v);
	return 2;
}
int ipairsOf(lua_State *L)
{
	lua_pushcfunction(L, inext);
	lua_pushvalue(L, 1);
	lua_pushinteger(L, 0);
	return 3;
}

// The functions of Lua that look into tables without asking them ----------------
// f.sort and so on: what they do with views. For everything else the ones of Lua run (upvalue 1)
int insertInto(lua_State *L)
{
	Object *o = viewed(L, 1);
	int n = lua_gettop(L);
	if (n != 2 && n != 3) return luaL_error(L, "wrong number of arguments to 'insert'");
	return guard(L, [&] {
		Value v = toValue(L, n);
		size_t size = o->size();
		size_t at = n == 3 ? (size_t) luaL_checkinteger(L, 2) : size + 1;
		if (at > size || at < 1) o->set(Value(at), v);
		else {
			o->push(o->at(size));
			auto &l = o->list();
			for (size_t i = size; i > at; i--) l[i - 1] = l[i - 2];
			l[at - 1] = v;
		}
		return 0;
	});
}
int removeFrom(lua_State *L)
{
	Object *o = viewed(L, 1);
	size_t size = o->size();
	size_t at = lua_gettop(L) >= 2 && !lua_isnil(L, 2) ? (size_t) luaL_checkinteger(L, 2) : size;
	if (at < 1 || at > size) return 0;
	push(L, o->at(at));
	auto &l = o->list();
	l.erase(l.begin() + (ptrdiff_t) at - 1);
	while (!l.empty() && l.back().nil()) l.pop_back();
	return 1;
}
int concatOf(lua_State *L)
{
	Object *o = viewed(L, 1);
	size_t gap;
	const char *between = luaL_optlstring(L, 2, "", &gap);
	int from = luaL_optint(L, 3, 1), to = luaL_optint(L, 4, (int) o->size());
	luaL_Buffer b;
	luaL_buffinit(L, &b);
	for (int i = from; i <= to; i++) {
		Value v = o->get(Value(i));
		if (!v.isString() && !v.isNumber()) return luaL_error(L, "invalid value (%s) at index %d in table for 'concat'", v.type(), i);
		push(L, v);
		luaL_addvalue(&b);
		if (i < to) luaL_addlstring(&b, between, gap);
	}
	luaL_pushresult(&b);
	return 1;
}
int unpackOf(lua_State *L)
{
	Object *o = viewed(L, 1);
	int from = luaL_optint(L, 2, 1), to = luaL_optint(L, 3, (int) o->size());
	if (from > to) return 0;
	luaL_checkstack(L, to - from + 1, "too many results to unpack");
	for (int i = from; i <= to; i++) push(L, o->get(Value(i)));
	return to - from + 1;
}
int rawgetOf(lua_State *L)
{
	Object *o = viewed(L, 1);
	return guard(L, [&] {
		push(L, o->own(toValue(L, 2)));
		return 1;
	});
}
int rawsetOf(lua_State *L)
{
	newIndex(L);
	lua_settop(L, 1);
	return 1;
}
int setmeta(lua_State *L)
{
	Object *o = viewed(L, 1);
	if (lua_isnil(L, 2)) {
		if (o->side) o->side->proto = nullptr;
		lua_settop(L, 1);
		return 1;
	}
	luaL_checktype(L, 2, LUA_TTABLE);
	lua_pushvalue(L, 2);
	if (!plainMeta(L)) return luaL_error(L, "the state only takes a metatable with a table as __index");
	lua_settop(L, 2);
	return guard(L, [&] {
		lua_getfield(L, 2, "__index");
		Value p = toValue(L, -1);
		if (!p.isObject()) fail("the state only takes a metatable with a table as __index");
		o->sides()->proto = p.obj();
		lua_settop(L, 1);
		return 1;
	});
}

int isView(lua_State *L)
{
	lua_pushboolean(L, viewed(L, 1) != nullptr);
	return 1;
}
int adoptIt(lua_State *L)
{
	luaL_checktype(L, 1, LUA_TTABLE);
	return guard(L, [&] {
		toValue(L, 1);
		lua_settop(L, 1);
		return 1;
	});
}
int collectBoth(lua_State *L) // collectgarbage: "collect" also cleans up here
{
	int n = lua_gettop(L);
	const char *what = luaL_optstring(L, 1, "collect");
	lua_pushvalue(L, lua_upvalueindex(1));
	lua_insert(L, 1);
	lua_call(L, n, 1);
	if (!strcmp(what, "collect") && depth == 0) {
		heap.collect();
		lua_pushvalue(L, lua_upvalueindex(1)); // what only the state referred to
		lua_call(L, 0, 0);
		lua_gc(L, LUA_GCCOLLECT, 0);
	}
	return 1;
}
int about(lua_State *L)
{
	lua_createtable(L, 0, 8);
	auto set = [&](const char *k, size_t n) {
		lua_pushnumber(L, (double) n);
		lua_setfield(L, -2, k);
	};
	set("objects", heap.objects);
	set("bytes", heap.bytes);
	set("texts", heap.texts);
	set("adopted", counts.adopted);
	set("views", counts.views);
	set("calls", counts.calls);
	set("reads", counts.reads);
	set("writes", counts.writes);
	set("refs", refs.size() - freeRefs.size());
	return 1;
}

Value getFromLua(Value v, Value k)
{
	lua_State *L = current;
	push(L, v);
	if (!lua_istable(L, -1) && !lua_isuserdata(L, -1)) fail("attempt to index a function");
	lua_pushcfunction(L, [](lua_State *L) {
		lua_gettable(L, 1);
		return 1;
	});
	lua_insert(L, -2);
	push(L, k);
	if (lua_pcall(L, 2, 1, 0)) {
		std::string why = lua_tostring(L, -1) ? lua_tostring(L, -1) : "?";
		lua_pop(L, 1);
		throw Error(why);
	}
	Value r = toValue(L, -1);
	lua_pop(L, 1);
	return r;
}

// What a view does most, for the compiler of LuaJIT: it cannot see through a lua_CFunction, and code that calls one stays interpreted. It
// compiles calls through its FFI. These never call Lua, allocate or throw; what they can't do is `SLOW`, and the function above does it.
//
// Everything comes back as the result of a call, never through memory that Lua reads: LuaJIT may move such a read behind the next call when it
// puts it into a comparison (noconflict() in lj_asm_x86.h looks for stores, not for calls), and a.x == b.x then compares b.x with itself.
struct Got {
	int kind;
	Value v;
} got; // by the last call of fastField or fastItem
enum { NIL, NUMBER, TRUE, FALSE, TEXT, RECORD, SLOW };
String *known(const char *s, uint32_t n) // as text(), but never makes one
{
	Cached &c = cache[((uintptr_t) s >> 4) & 4095];
	return c.lua == s && c.own->len == n && !memcmp(c.own->s, s, n) ? c.own : nullptr;
}
double give(Value v) // the number; when it is none (NaN), gotKind says what there is
{
	if (v.isNumber()) return got.kind = NUMBER, v.raw();
	got.v = v;
	got.kind = v.nil() ? NIL : v.isBool() ? v ? TRUE : FALSE : v.isString() ? TEXT : v.isObject() ? RECORD : SLOW;
	return __builtin_nan("");
}
double slow() { return got.kind = SLOW, __builtin_nan(""); }
int gotKind() { return got.kind; }
double gotRecord() { return address(got.v.obj()); }
const char *gotText() { return got.v.str()->s; }
double gotLength() { return got.v.str()->len; }
double fastField(Link *l, const char *s, uint32_t n)
{
	String *k = known(s, n);
	if (!k) return slow();
	counts.reads++;
	return give(l->o->get(Value(k)));
}
double fastItem(Link *l, double i)
{
	if (i != i) return slow();
	counts.reads++;
	return give(l->o->get(Value(i)));
}
double fastSize(Link *l) { return (double) l->o->size(); }
bool put(Value *at, int kind, double n)
{
	if (kind == NUMBER && n != n) return false;
	counts.writes++;
	return *at = kind == NUMBER ? Value(n) : Value(kind == TRUE), true;
}
bool fastSetField(Link *l, const char *s, uint32_t n, int kind, double v) // only a field that is there, and a number or a truth
{
	String *k = known(s, n);
	int i = k ? l->o->shape->find(k) : -1;
	return i >= 0 && i < l->o->room && !l->o->slots[i].nil() && put(&l->o->slots[i], kind, v);
}
bool fastSetItem(Link *l, double i, int kind, double v)
{
	Object *o = l->o;
	return i >= 1 && i <= (double) o->size() && i == std::floor(i) && put(&o->side->list[(size_t) i - 1], kind, v);
}

// Views in the functions of Lua: in Lua itself, so that its compiler still sees through them for ordinary tables
const char WRAP[] = R"lua(
local views = ...
local getmetatable = getmetatable
local META = views.meta
local function is(t) return getmetatable(t) == META end
local rawget, type = rawget, type
local compiled, ffi = pcall(require, "ffi")
if compiled then -- whoever asks for it finds it as without the engine, but this same one: setting it up twice breaks the types of the first
  package.loaded.ffi = nil
  package.preload.ffi = function() return ffi end
end
if compiled and jit and jit.status() then
  ffi.cdef([[typedef struct DgmsLink DgmsLink;
    typedef double (*DgmsField)(DgmsLink *, const char *, uint32_t);
    typedef double (*DgmsItem)(DgmsLink *, double);
    typedef int (*DgmsKind)(void);
    typedef double (*DgmsNumber)(void);
    typedef const char *(*DgmsText)(void);
    typedef double (*DgmsSize)(DgmsLink *);
    typedef bool (*DgmsSetField)(DgmsLink *, const char *, uint32_t, int, double);
    typedef bool (*DgmsSetItem)(DgmsLink *, double, int, double);]])
  local LINK, made, cast, text = views.link, views.made, ffi.cast, ffi.string
  local link = ffi.typeof("DgmsLink *")
  local gotKind, gotRecord = cast("DgmsKind", views.gotKind), cast("DgmsNumber", views.gotRecord)
  local gotText, gotLength = cast("DgmsText", views.gotText), cast("DgmsNumber", views.gotLength)
  local field, item, size = cast("DgmsField", views.field), cast("DgmsItem", views.item), cast("DgmsSize", views.size)
  local setField, setItem = cast("DgmsSetField", views.setField), cast("DgmsSetItem", views.setItem)
  local index, newindex, len = META.__index, META.__newindex, META.__len
  local function fastIndex(t, k)
    local kind, v = type(k), nil
    if kind == "string" then
      v = field(cast(link, rawget(t, LINK)), k, #k)
    elseif kind == "number" then
      v = item(cast(link, rawget(t, LINK)), k)
    else
      return index(t, k)
    end
    if v == v then return v end
    kind = gotKind()
    if kind == 0 then return nil end
    if kind == 5 then
      v = made[gotRecord()]
      if v then return v end
    elseif kind == 2 then
      return true
    elseif kind == 3 then
      return false
    elseif kind == 4 then
      return text(gotText(), gotLength())
    end
    return index(t, k)
  end
  local function fastNewindex(t, k, v)
    local kind, of, n = 0, type(v), 0
    if of == "number" then
      kind, n = 1, v
    elseif of == "boolean" then
      kind = v and 2 or 3
    end
    if kind > 0 then
      of = type(k)
      if of == "string" then
        if setField(cast(link, rawget(t, LINK)), k, #k, kind, n) then return end
      elseif of == "number" then
        if setItem(cast(link, rawget(t, LINK)), k, kind, n) then return end
      end
    end
    return newindex(t, k, v)
  end
  local function fastLen(t) return size(cast(link, rawget(t, LINK))) end
  -- Interpreted, a call through the FFI takes much longer than one of a lua_CFunction, and the game turns the compiler off while one plays on
  -- Android (src/compiler.lua)
  local function choose(on)
    META.__index, META.__newindex, META.__len = on and fastIndex or index, on and fastNewindex or newindex, on and fastLen or len
  end
  local on, off = jit.on, jit.off
  function jit.on(f, ...)
    if f ~= nil then return on(f, ...) end
    on()
    choose(true)
  end
  function jit.off(f, ...)
    if f ~= nil then return off(f, ...) end
    off()
    jit.flush() -- what was compiled has the other ones in it
    choose(false)
  end
  choose(true)
end
local insert, remove, concat, sort, unpack, next = table.insert, table.remove, table.concat, table.sort, unpack, next
local rget, rset, setmeta = rawget, rawset, setmetatable
function table.insert(t, ...)
  if is(t) then return views.insert(t, ...) end
  return insert(t, ...)
end
function table.remove(t, ...)
  if is(t) then return views.remove(t, ...) end
  return remove(t, ...)
end
function table.concat(t, ...)
  if is(t) then return views.concat(t, ...) end
  return concat(t, ...)
end
-- sorted as a table of Lua, so that equal ones come out as they always did
function table.sort(t, less)
  if not is(t) then return sort(t, less) end
  local list = {}
  for i = 1, #t do
    list[i] = t[i]
  end
  sort(list, less)
  for i = 1, #list do
    t[i] = list[i]
  end
end
local function unpacks(t, ...)
  if is(t) then return views.unpack(t, ...) end
  return unpack(t, ...)
end
_G.unpack = unpacks
if table.unpack then table.unpack = unpacks end
function _G.next(t, k)
  if is(t) then return views.next(t, k) end
  return next(t, k)
end
function _G.rawget(t, k)
  if is(t) then return views.rawget(t, k) end
  return rget(t, k)
end
function _G.rawset(t, k, v)
  if is(t) then return views.rawset(t, k, v) end
  return rset(t, k, v)
end
function _G.setmetatable(t, m)
  if is(t) then return views.setmetatable(t, m) end
  return setmeta(t, m)
end
function _G.getmetatable(t)
  local m = getmetatable(t)
  if m == META then return nil end
  return m
end
-- A table may become a view while somebody goes through it: a rule in C++ that is called in the loop takes it over. So the loops ask anew for
-- each step instead of looking into the table that it was at first.
local function step(t, i)
  i = i + 1
  local v = t[i]
  if v ~= nil then return i, v end
end
local viewpairs, ofnext = META.__pairs, _G.next
function _G.ipairs(t)
  if t == nil then error("bad argument #1 to 'ipairs' (table expected, got nil)", 2) end
  return step, t, 0
end
local pairs = pairs
function _G.pairs(t)
  local m = getmetatable(t)
  if m == META then return viewpairs(t) end
  if m and m.__pairs then return pairs(t) end
  if type(t) ~= "table" then error("bad argument #1 to 'pairs' (table expected, got " .. type(t) .. ")", 2) end
  return ofnext, t
end
-- The views need parts of Lua 5.2 in LuaJIT, which bring two answers that differ from those of 5.1, for which the game is written
local running, execute = coroutine.running, os.execute
function coroutine.running()
  local co, main = running()
  if main then return nil end
  return co
end
function os.execute(command)
  if command == nil then return execute() and 1 or 0 end
  local ok, _, code = execute(command)
  return ok and 0 or code or 1
end
)lua";

// Parts ---------------------------------------------------------------------------
int callNative(lua_State *L)
{
	auto f = (Part::Function *) lua_touserdata(L, lua_upvalueindex(1));
	counts.calls++;
	f->calls++;
	return guard(L, [&] {
		Call c { L, {}, 0, 0 };
		c.n = std::min(lua_gettop(L), 10);
		for (int i = 0; i < c.n; i++) c.v[i] = toValue(L, i + 1);
		luaL_checkstack(L, 20, "results");
		f->f(c);
		return c.returned;
	});
}

Object *keeper() // what the parts refer to
{
	static Object *o = (heap.roots.push_back(record()), heap.roots.back());
	return o;
}

// Something is put into a part: whether a hook has to know
int partSet(lua_State *L)
{
	auto p = &parts()[(size_t) lua_tointeger(L, lua_upvalueindex(1))];
	if (p->state && !lua_isfunction(L, 3))
		return guard(L, [&] {
			p->state()->set(toValue(L, 2), toValue(L, 3));
			return 0;
		});
	lua_pushvalue(L, 2);
	lua_pushvalue(L, 3);
	lua_rawset(L, lua_upvalueindex(2));
	if (lua_type(L, 2) == LUA_TSTRING)
		for (Hook *h : p->hooks)
			if (!strcmp(h->name, lua_tostring(L, 2))) {
				bool own = lua_tocfunction(L, 3) == callNative; // the engine's own is put back
				h->f = own || !lua_isfunction(L, 3) ? Value() : toValue(L, 3);
				static std::vector<Hook *> kept;
				if (std::find(kept.begin(), kept.end(), h) == kept.end()) kept.push_back(h);
				keeper()->set(Value(std::string(p->name) + "." + h->name), h->f);
			}
	return 0;
}

int adoptFirst(lua_State *L)
{
	return guard(L, [&] {
		if (lua_istable(L, 1)) toValue(L, 1);
		return lua_gettop(L);
	});
}
// in Lua, as the function may be one of a coroutine that rests in between
const char ADOPTS[] = "local f, adopt = ... return function(...) return adopt(f(...)) end";

// The file of Lua, with some of its functions in C++
int overLua(lua_State *L, Part &p)
{
	lua_settop(L, 0);
	lua_getglobal(L, "package");
	lua_getfield(L, 1, "loaders");
	for (int i = 2;; i++) { // the first is that of the parts
		lua_rawgeti(L, 2, i);
		if (lua_isnil(L, -1)) return luaL_error(L, "%s: its file is missing", p.name);
		lua_pushstring(L, p.name);
		lua_call(L, 1, 1);
		if (lua_isfunction(L, -1)) break;
		lua_pop(L, 1);
	}
	lua_pushstring(L, p.name);
	lua_call(L, 1, 1);
	int own = lua_gettop(L);
	for (auto &f : p.functions) {
		lua_getfield(L, own, f.name);
		guard(L, [&] {
			keeper()->set(Value(std::string(p.name) + ":" + f.name), toValue(L, -1));
			return 0;
		});
		lua_pop(L, 1);
		lua_pushlightuserdata(L, (void *) &f);
		lua_pushcclosure(L, callNative, 1);
		lua_setfield(L, own, f.name);
	}
	for (auto *name : p.adopts) {
		if (luaL_loadstring(L, ADOPTS)) lua_error(L);
		lua_getfield(L, own, name);
		lua_pushcfunction(L, adoptFirst);
		lua_call(L, 2, 1);
		lua_setfield(L, own, name);
	}
	return 1;
}

int partOpen(lua_State *L)
{
	int i = (int) lua_tointeger(L, lua_upvalueindex(1));
	Part &p = parts()[(size_t) i];
	if (!p.adopts.empty()) return overLua(L, p);
	lua_newtable(L); // what others see: empty, so that nothing is set without partSet
	lua_newtable(L);
	int own = lua_gettop(L);
	for (auto &f : p.functions) {
		lua_pushlightuserdata(L, (void *) &f);
		lua_pushcclosure(L, callNative, 1);
		lua_setfield(L, own, f.name);
	}
	if (p.parent || p.state) {
		if (p.parent) {
			lua_getglobal(L, "require");
			lua_pushstring(L, p.parent);
			lua_call(L, 1, 1);
		} else
			pushObject(L, p.state());
		if (p.parent && p.state) { // first its own, then those of the other
			if (luaL_loadstring(L, "local own, parent = ... return function(_, k) local v = own[k] if v ~= nil then return v end return parent[k] end")) lua_error(L);
			lua_insert(L, -2);
			pushObject(L, p.state());
			lua_insert(L, -2);
			lua_call(L, 2, 1);
		}
		lua_newtable(L);
		lua_insert(L, -2);
		lua_setfield(L, -2, "__index");
		lua_setmetatable(L, own);
	}
	lua_newtable(L);
	lua_pushvalue(L, own);
	lua_setfield(L, -2, "__index");
	lua_pushinteger(L, i);
	lua_pushvalue(L, own);
	lua_pushcclosure(L, partSet, 2);
	lua_setfield(L, -2, "__newindex");
	lua_pushvalue(L, own);
	lua_pushcclosure(
		L,
		[](lua_State *L) {
			lua_getglobal(L, "next");
			lua_pushvalue(L, lua_upvalueindex(1));
			lua_pushnil(L);
			return 3;
		},
		1);
	lua_setfield(L, -2, "__pairs");
	lua_setmetatable(L, own - 1);
	lua_settop(L, own - 1);
	return 1;
}

} // namespace

lua_State *running() { return current; }

void writeCounts(const char *file)
{
	FILE *f = nullptr;
#ifdef _WIN32
	fopen_s(&f, file, "w");
#else
	f = fopen(file, "w");
#endif
	if (!f) return;
	for (auto &p : parts())
		for (auto &x : p.functions)
			if (x.calls) fprintf(f, "%s.%s %u\n", p.name, x.name, x.calls);
	fprintf(f, "adopted %zu\nreads %zu\nwrites %zu\n", counts.adopted, counts.reads, counts.writes);
	fclose(f);
}

Value original(const char *module, const char *function) { return keeper()->get(Value(std::string(module) + ":" + function)); }

Value lua(const char *module, const char *function)
{
	lua_State *L = current;
	luaL_checkstack(L, 4, "module");
	int top = lua_gettop(L);
	lua_getglobal(L, "require");
	lua_pushstring(L, module);
	if (lua_pcall(L, 1, 1, 0)) {
		std::string why = lua_tostring(L, -1) ? lua_tostring(L, -1) : "?";
		lua_settop(L, top);
		throw Error(why);
	}
	lua_getfield(L, -1, function);
	Value f = toValue(L, -1);
	lua_settop(L, top);
	return f;
}

Rng chance()
{
	lua_State *L = current;
	luaL_checkstack(L, 4, "random");
	int top = lua_gettop(L);
	lua_getglobal(L, "love");
	if (lua_istable(L, -1)) {
		lua_getfield(L, -1, "math");
		if (lua_istable(L, -1)) lua_getfield(L, -1, "random");
	}
	if (!lua_isfunction(L, -1)) {
		lua_getglobal(L, "math");
		lua_getfield(L, -1, "random");
	}
	Rng r { toValue(L, -1) };
	lua_settop(L, top);
	return r;
}

std::vector<Part> &parts()
{
	static std::vector<Part> p;
	return p;
}

void openParts(lua_State *L)
{
	lua_getglobal(L, "package");
	lua_getfield(L, -1, "preload");
	for (size_t i = 0; i < parts().size(); i++) {
		lua_pushinteger(L, (lua_Integer) i);
		lua_pushcclosure(L, partOpen, 1);
		lua_setfield(L, -2, parts()[i].name);
	}
	lua_pop(L, 2);
}

Object *viewed(lua_State *L, int at)
{
	if (!lua_istable(L, at)) return nullptr;
	if (at < 0) at = lua_gettop(L) + at + 1;
	lua_pushlightuserdata(L, (void *) &LINK);
	lua_rawget(L, at);
	auto l = (Link *) lua_touserdata(L, -1);
	Object *o = l ? l->o : nullptr;
	lua_pop(L, 1);
	return o;
}

Value toValue(lua_State *L, int at)
{
	switch (lua_type(L, at)) {
	case LUA_TNONE:
	case LUA_TNIL: return {};
	case LUA_TNUMBER: return Value(lua_tonumber(L, at));
	case LUA_TBOOLEAN: return Value(lua_toboolean(L, at) != 0);
	case LUA_TSTRING: return Value(text(L, at));
	case LUA_TTABLE: {
		if (Object *o = viewed(L, at)) return Value(o);
		if (Object *o = adopt(L, at)) return Value(o);
	}
	}
	return refer(L, at);
}

void push(lua_State *L, Value v)
{
	if (v.isNumber()) lua_pushnumber(L, v.raw());
	else if (v.nil()) lua_pushnil(L);
	else if (v.isBool()) lua_pushboolean(L, (bool) v);
	else if (v.isString()) lua_pushlstring(L, v.str()->s, v.str()->len);
	else if (v.isObject()) pushObject(L, v.obj());
	else pushRef(L, v.ref());
}

Value call(Value f, std::initializer_list<Value> args, Value *second)
{
	lua_State *L = current;
	luaL_checkstack(L, (int) args.size() + 4, "arguments");
	push(L, f);
	for (Value a : args) push(L, a);
	if (lua_pcall(L, (int) args.size(), second ? 2 : 1, 0)) {
		std::string why = lua_tostring(L, -1) ? lua_tostring(L, -1) : "an error that is no text";
		lua_pop(L, 1);
		throw Error(why);
	}
	Value r = toValue(L, second ? -2 : -1);
	if (second) *second = toValue(L, -1);
	lua_pop(L, second ? 2 : 1);
	return r;
}

double Rng::operator()(double n) const
{
	lua_State *L = current;
	luaL_checkstack(L, 4, "arguments");
	push(L, f);
	if (ownRandomLua && lua_tocfunction(L, -1) == ownRandomLua) {
		lua_pop(L, 1);
		return ownRandom(n);
	}
	lua_pushnumber(L, n);
	if (lua_pcall(L, 1, 1, 0)) {
		std::string why = lua_tostring(L, -1) ? lua_tostring(L, -1) : "?";
		lua_pop(L, 1);
		throw Error(why);
	}
	double r = lua_tonumber(L, -1);
	lua_pop(L, 1);
	return r;
}

void openStore(lua_State *L)
{
	mainState = current = L;
	auto table = [&](const char *k, const char *mode) {
		key(L, k);
		lua_newtable(L);
		if (mode) {
			lua_newtable(L);
			lua_pushstring(L, mode);
			lua_setfield(L, -2, "__mode");
			lua_setmetatable(L, -2);
		}
		lua_rawset(L, LUA_REGISTRYINDEX);
	};
	table(&VIEWS, "v");
	table(&REFS, nullptr);
	table(&REFOF, nullptr);
	key(L, &META);
	lua_newtable(L);
	lua_pushcfunction(L, linkGone);
	lua_setfield(L, -2, "__gc");
	lua_rawset(L, LUA_REGISTRYINDEX);

	lua_newtable(L); // of a view
	int meta = lua_gettop(L);
	const luaL_Reg of[] = { { "__index", nextIndex }, { "__newindex", newIndex }, { "__len", length }, { "__pairs", pairsOf }, { "__ipairs", ipairsOf } };
	for (auto &f : of) {
		lua_pushcfunction(L, f.func);
		lua_setfield(L, meta, f.name);
	}
	key(L, &VIEWMETA);
	lua_pushvalue(L, meta);
	lua_rawset(L, LUA_REGISTRYINDEX);

	if (luaL_loadstring(L, WRAP)) luaL_error(L, "%s", lua_tostring(L, -1));
	lua_newtable(L);
	const luaL_Reg f[] = { { "insert", insertInto }, { "remove", removeFrom }, { "concat", concatOf }, { "unpack", unpackOf }, { "next", nextOf },
		{ "rawget", rawgetOf }, { "rawset", rawsetOf }, { "setmetatable", setmeta } };
	for (auto &x : f) {
		lua_pushcfunction(L, x.func);
		lua_setfield(L, -2, x.name);
	}
	auto pointer = [&](const char *name, void *p) {
		lua_pushlightuserdata(L, p);
		lua_setfield(L, -2, name);
	};
	pointer("link", (void *) &LINK);
	pointer("gotKind", (void *) gotKind);
	pointer("gotRecord", (void *) gotRecord);
	pointer("gotText", (void *) gotText);
	pointer("gotLength", (void *) gotLength);
	pointer("field", (void *) fastField);
	pointer("item", (void *) fastItem);
	pointer("size", (void *) fastSize);
	pointer("setField", (void *) fastSetField);
	pointer("setItem", (void *) fastSetItem);
	key(L, &VIEWS);
	lua_rawget(L, LUA_REGISTRYINDEX);
	lua_setfield(L, -2, "made");
	lua_pushvalue(L, meta);
	lua_setfield(L, -2, "meta");
	lua_call(L, 1, 0);
	lua_pop(L, 1);

	lua_getglobal(L, "collectgarbage");
	lua_pushcclosure(L, collectBoth, 1);
	lua_setglobal(L, "collectgarbage");

	lua_newtable(L); // engine.adopt(t), engine.isView(t), engine.stats()
	const luaL_Reg e[] = { { "adopt", adoptIt }, { "isView", isView }, { "stats", about } };
	for (auto &x : e) {
		lua_pushcfunction(L, x.func);
		lua_setfield(L, -2, x.name);
	}
	lua_setglobal(L, "engine");

	getLua = getFromLua;
	heap.markLua = [](uint32_t i) { refs[i].marked = true; };
	heap.sweepLua = sweepRefs;
}

} // namespace dgms

extern "C" size_t dgms_objlen(lua_State *L, int at)
{
	size_t n = lua_objlen(L, at);
	if (n || !lua_istable(L, at)) return n;
	auto *o = dgms::viewed(L, at);
	return o ? o->size() : 0;
}
extern "C" void dgms_rawgeti(lua_State *L, int at, int i)
{
	lua_rawgeti(L, at, i);
	if (at == LUA_REGISTRYINDEX || !lua_isnil(L, -1)) return;
	if (auto *o = dgms::viewed(L, at < 0 ? at - 1 : at)) {
		lua_pop(L, 1);
		dgms::push(L, o->get(dgms::Value(i)));
	}
}
extern "C" int dgms_next(lua_State *L, int at)
{
	auto *o = dgms::viewed(L, at);
	if (!o) return lua_next(L, at);
	dgms::Value k = dgms::toValue(L, -1), v;
	lua_pop(L, 1);
	if (!o->next(k, v)) return 0;
	dgms::push(L, k);
	dgms::push(L, v);
	return 1;
}
