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
	struct Function {
		const char *name;
		Native f;
		uint32_t calls = 0; // from Lua
	};
	std::vector<Function> functions;
	std::vector<Hook *> hooks;
	Object *(*state)() = nullptr;  // its numbers: Lua reads and sets them as fields of the part
	const char *parent = nullptr;  // another part, where the rest is found
	// Not empty: the file of Lua with this name is there as well, and only the functions above take the place of its own. What these return
	// belongs to C++ from then on
	std::vector<const char *> adopts {};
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
Value lua(const char *module, const char *function);      // of a file that stays in Lua
Value original(const char *module, const char *function); // the one of Lua that a function in C++ took the place of
Rng chance();                                             // love.math.random, or that of Lua
void openParts(lua_State *L); // package.preload of all of them

// Writes how often which function in C++ was called, and what the state was used for
void writeCounts(const char *file);

struct Counts {
	size_t adopted = 0, views = 0, calls = 0, reads = 0, writes = 0;
};
extern Counts counts;

} // namespace dgms
