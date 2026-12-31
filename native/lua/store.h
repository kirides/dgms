// Between Lua and the state in C++. A view is a table of Lua that is empty and stands for one Object: reading, writing, #, pairs, ipairs and the
// functions of `table` go to the object, so code written for tables works as it is, and both sides always see the same.
//
// A table of Lua that is given to the engine becomes a view itself (adopt): what is in it moves to C++, and whoever still holds the table sees
// the state from then on. Tables with a metatable of their own, functions and the like stay with Lua; the state only refers to them.
#pragma once
#include "core/value.h"
extern "C" {
#include "lauxlib.h"
#include "lua.h"
#include "lualib.h"
}
#include <functional>

namespace dgms {

void openStore(lua_State *L);

Value toValue(lua_State *L, int at); // adopts tables
void push(lua_State *L, Value v);
Object *viewed(lua_State *L, int at); // the object a view stands for, or nullptr
lua_State *running();                 // the thread of Lua that called the engine

// Calls a function of Lua. Its errors come back as Error
Value call(Value f, std::initializer_list<Value> args, Value *second = nullptr);

struct Rng { // rng(n) gives 1 to n
	Value f;
	double operator()(double n) const;
};
extern double (*ownRandom)(double n); // of love.math.random, without going through Lua
extern lua_CFunction ownRandomLua;

struct Call {
	lua_State *L;
	Value v[10];
	int n = 0, returned = 0;
	Value operator[](int i) const { return i < n ? v[i] : Value(); } // from 0
	double num(int i, double otherwise) const { return (*this)[i].num(otherwise); }
	Object *obj(int i) const { return (*this)[i].obj(); }
	void ret(Value x)
	{
		push(L, x);
		returned++;
	}
	void ret(Value a, Value b)
	{
		ret(a);
		ret(b);
	}
};
using Native = void (*)(Call &);

// What Lua gets for require(name). A mod or a test may put a function of its own in the place of one of these: `Hook` lets the engine ask for it
struct Hook;
struct Part {
	const char *name;
	std::vector<std::pair<const char *, Native>> functions;
	std::vector<Hook *> hooks;
	Object *(*state)() = nullptr;  // its numbers: Lua reads and sets them as fields of the part
	const char *parent = nullptr;  // another part, where the rest is found
};
std::vector<Part> &parts();
struct Register {
	Register(Part p) { parts().push_back(std::move(p)); }
};
struct Hook {
	const char *name;
	Value f; // nil: the engine's own
	explicit operator bool() const { return !f.nil(); }
};
void openParts(lua_State *L); // package.preload of all of them

struct Counts {
	size_t adopted = 0, views = 0, calls = 0, reads = 0, writes = 0;
};
extern Counts counts;

} // namespace dgms
