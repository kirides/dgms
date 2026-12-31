// The state of the game: values, records and lists that belong to C++. Lua only ever holds views of them (lua/store.cpp).
//
// A record is an Object with a Shape: the names of its fields, which all records of one kind share, so a record costs 32 bytes and 8 for each
// field. The kinds the rules work with have their shape written down in C++ (core/types.h) and are used like a struct:
//
//   Fighter &m = as<Fighter>(v);
//   m.hp = std::max(0.0, m.hp - n);
//
// A field that is not there is nil, as in Lua. Fields that a kind does not know, those of mods for example, are kept beside it, and so
// everything a mod puts on a record stays with it.
//
// One thread only, the one of the game.
#pragma once
#include <cmath>
#include <cstddef>
#include <cstdint>
#include <cstring>
#include <stdexcept>
#include <string>
#include <string_view>
#include <vector>

namespace dgms {

struct Object;

struct String { // each text exists once, so two are the same if their addresses are
	uint32_t hash, len;
	char s[1];
	std::string_view view() const { return { s, len }; }
};
String *intern(std::string_view s);

struct Error : std::runtime_error {
	using std::runtime_error::runtime_error;
};
[[noreturn]] void fail(const char *format, ...);

// Any value of Lua in 8 bytes: a number as it is, everything else in the numbers that are none
class Value {
	uint64_t b;
	enum : uint64_t { NIL = 0xFFF9, BOOL = 0xFFFA, OBJ = 0xFFFB, STR = 0xFFFC, LUA = 0xFFFD, LOW = 0xFFFFFFFFFFFFull };
	constexpr explicit Value(uint64_t tag, uint64_t v) : b(tag << 48 | v) {}
	uint64_t tag() const { return b >> 48; }

public:
	constexpr Value() : b((uint64_t) NIL << 48) {}
	constexpr Value(std::nullptr_t) : Value() {}
	Value(double n)
	{
		if (n != n) n = __builtin_nan("");
		memcpy(&b, &n, 8);
	}
	Value(int n) : Value((double) n) {}
	Value(unsigned n) : Value((double) n) {} // each kind there is: which of them size_t and int64_t are differs
	Value(long n) : Value((double) n) {}
	Value(unsigned long n) : Value((double) n) {}
	Value(long long n) : Value((double) n) {}
	Value(unsigned long long n) : Value((double) n) {}
	Value(bool v) : Value(BOOL, v) {}
	Value(Object *o) : Value()
	{
		if (o) b = OBJ << 48 | (uint64_t) (uintptr_t) o;
	}
	Value(String *s) : Value(STR, (uint64_t) (uintptr_t) s) {}
	Value(const char *s) : Value(intern(s)) {}
	Value(std::string_view s) : Value(intern(s)) {}
	static Value lua(uint32_t ref) { return Value(LUA, ref); } // a function or another thing that only Lua has, see lua/store.h
	static Value none() { return Value(NIL, 1); }              // a place in a table that was used once

	bool nil() const { return tag() == NIL; }
	bool isNumber() const { return tag() < NIL; }
	bool isBool() const { return tag() == BOOL; }
	bool isObject() const { return tag() == OBJ; }
	bool isString() const { return tag() == STR; }
	bool isLua() const { return tag() == LUA; }
	uint64_t bits() const { return b; }

	explicit operator bool() const { return !nil() && b != BOOL << 48; } // as Lua sees it: 0 is true
	bool operator==(Value o) const { return b == o.b || (isNumber() && o.isNumber() && raw() == o.raw()); }
	double raw() const
	{
		double n;
		memcpy(&n, &b, 8);
		return n;
	}
	double num() const
	{
		if (!isNumber()) wrong("a number");
		return raw();
	}
	operator double() const { return num(); }
	int64_t i() const { return (int64_t) num(); }
	double num(double otherwise) const { return *this ? num() : otherwise; } // v or otherwise
	Object *obj() const
	{
		if (!isObject()) wrong("a record");
		return (Object *) (uintptr_t) (b & LOW);
	}
	String *str() const
	{
		if (!isString()) wrong("a text");
		return (String *) (uintptr_t) (b & LOW);
	}
	uint32_t ref() const { return (uint32_t) b; }
	const char *type() const;
	[[noreturn]] void wrong(const char *wanted) const;
};
static_assert(sizeof(Value) == 8);

// The names of the fields of a kind of record. `fixed`: a struct of core/types.h, which never gets more. The others grow from the empty
// shape: two records that got the same fields in the same order have the same one.
struct Shape {
	enum { MOST = 24 }; // more fields than that make it a table (Object::map)
	const char *name;
	bool fixed;
	std::vector<String *> keys;
	Shape(const char *name, bool fixed, std::vector<String *> keys) : name(name), fixed(fixed), keys(std::move(keys)) { build(); }
	int find(const String *k) const
	{
		if (keys.size() <= 6) {
			for (size_t i = 0; i < keys.size(); i++)
				if (keys[i] == k) return (int) i;
			return -1;
		}
		for (uint32_t at = k->hash;; at++) {
			uint8_t i = index[at & mask];
			if (!i) return -1;
			if (keys[i - 1] == k) return i - 1;
		}
	}
	Shape *with(String *k); // the shape with one more field
	void build();           // after `keys` was changed

private:
	uint32_t mask = 0;
	std::vector<uint8_t> index;
	std::vector<std::pair<String *, Shape *>> next;
};
extern Shape emptyShape;

// Keys of any kind and in no order that matters: flags, items, what is in the bag. Keeps the order in which they came
struct Map {
	struct Entry {
		Value k, v;
	};
	std::vector<Entry> all;
	std::vector<uint32_t> index;
	uint32_t used = 0; // entries with a value
	Value *find(Value k);
	void set(Value k, Value v);
	void rebuild(size_t room);
};

struct Side { // what only some records have
	std::vector<Value> list; // [1], [2], ...
	Map *map = nullptr;
	Object *proto = nullptr; // where a field is looked for that is not here
};

// The name of a field, and where it was found last: records asked at one place in the code are nearly always of one kind
struct Key {
	String *s;
	mutable const Shape *shape = nullptr;
	mutable int at = -1;
	explicit Key(const char *name) : s(intern(name)) {}
};

struct Object {
	Shape *shape = &emptyShape;
	Value *slots = nullptr;
	Side *side = nullptr;
	uint32_t views = 0; // of Lua
	uint16_t room = 0;  // for so many fields
	bool marked = false, foreign = false;

	Value get(const Key &k) const
	{
		if (k.shape != shape) {
			k.at = shape->find(k.s);
			k.shape = shape;
		}
		if (k.at >= 0 && k.at < room && !slots[k.at].nil()) return slots[k.at];
		return side ? beside(k.s) : Value();
	}
	Value get(Value k) const;
	Value own(Value k) const; // without proto
	void set(const Key &k, Value v)
	{
		if (k.shape == shape && k.at >= 0 && k.at < room) slots[k.at] = v;
		else set(Value(k.s), v);
	}
	void set(Value k, Value v);
	Value operator[](const Key &k) const { return get(k); }

	// as a list
	size_t size() const { return side ? side->list.size() : 0; }
	Value at(size_t i) const { return side && i >= 1 && i <= side->list.size() ? side->list[i - 1] : Value(); } // from 1, as in Lua
	void push(Value v) { set(Value(size() + 1), v); }
	std::vector<Value> &list() { return sides()->list; }
	Side *sides();

	// the next field after k (nil: the first): false when there is none
	bool next(Value &k, Value &v) const;
	// calls f(k, v) for each; f may change or remove the one it got
	template <class F> void each(F f)
	{
		if (side)
			for (size_t i = 0; i < side->list.size(); i++)
				if (!side->list[i].nil()) f(Value(i + 1), side->list[i]);
		for (size_t i = 0; i < shape->keys.size() && i < room; i++)
			if (!slots[i].nil()) f(Value(shape->keys[i]), slots[i]);
		if (side && side->map)
			for (size_t i = 0; i < side->map->all.size(); i++) {
				auto e = side->map->all[i];
				if (!e.v.nil()) f(e.k, e.v);
			}
	}
	bool empty() const
	{
		Value k, v;
		return !next(k, v);
	}
	void become(Shape *fixed); // a record of this kind from now on; keeps all it has

private:
	Value beside(String *k) const;
	void grow(size_t n);
};

// All objects. What nothing refers to any more is freed by collect(); that counts what Lua has a view of, and what is in `roots`.
struct Heap {
	size_t objects = 0, bytes = 0, texts = 0;
	size_t born = 0; // since the last collect()
	Object *make(Shape *shape = &emptyShape, size_t fields = 0);
	void collect();
	std::vector<Object *> roots;
	void (*markLua)(uint32_t ref) = nullptr; // set by lua/store.cpp
	void (*sweepLua)() = nullptr;
	void account(ptrdiff_t n) { bytes += (size_t) n; }
};
extern Heap heap;

inline Object *record() { return heap.make(); }
Object *list(std::initializer_list<Value> v = {});
struct Field {
	Value k, v;
};
Object *record(std::initializer_list<Field> fields);

// v.k, also where v belongs to Lua. nil has no fields: that is an error, as in Lua
Value get(Value v, const Key &k);
Value get(Value v, Value k);
extern Value (*getLua)(Value v, Value k); // for what belongs to Lua

inline double whole(double v) { return std::trunc(v) + 0.0; } // cuts off what is behind the point
inline double clamp(double v, double least, double most) { return std::max(least, std::min(most, v)); }
double single(double v); // as a number of 32 bits holds it

// Whoever wants a view of a list goes through it from 1 to its end, as ipairs does: up to the first gap
struct Items {
	Object *o;
	struct It {
		Object *o;
		size_t i;
		Value operator*() const { return o->at(i); }
		void operator++() { i++; }
		bool operator!=(std::nullptr_t) const { return o && !o->at(i).nil(); }
	};
	It begin() const { return { o, 1 }; }
	std::nullptr_t end() const { return nullptr; }
};
inline Items items(Value v) { return { v ? v.obj() : nullptr }; } // for i, x in ipairs(v or {})

} // namespace dgms
