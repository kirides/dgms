#include "value.h"
#include <algorithm>
#include <cstdarg>
#include <cstdio>
#include <cstdlib>
#include <unordered_set>

namespace dgms {

void fail(const char *format, ...)
{
	char s[1024];
	va_list a;
	va_start(a, format);
	vsnprintf(s, sizeof s, format, a);
	va_end(a);
	throw Error(s);
}

// Small pieces of memory -------------------------------------------------------
// Records are many and small. malloc would add 16 bytes to each, so they come from blocks, by size.
namespace {
struct Pool {
	enum { STEP = 16, SIZES = 33, BLOCK = 64 * 1024 };
	struct Free {
		Free *next;
	} *free[SIZES] = {};
	char *at = nullptr, *end = nullptr;
	void *take(size_t n)
	{
		size_t c = (n + STEP - 1) / STEP;
		heap.account((ptrdiff_t) (c * STEP));
		if (c >= SIZES) return malloc(n);
		if (Free *f = free[c]) {
			free[c] = f->next;
			return f;
		}
		if (at + c * STEP > end) {
			at = (char *) malloc(BLOCK);
			if (!at) throw std::bad_alloc();
			end = at + BLOCK;
		}
		void *p = at;
		at += c * STEP;
		return p;
	}
	void give(void *p, size_t n)
	{
		size_t c = (n + STEP - 1) / STEP;
		heap.account(-(ptrdiff_t) (c * STEP));
		if (c >= SIZES) return ::free(p);
		auto f = (Free *) p;
		f->next = free[c];
		free[c] = f;
	}
};
Pool &pool()
{
	static Pool p;
	return p;
}

struct Texts {
	std::vector<String *> table = std::vector<String *>(1024);
	size_t count = 0;
};
Texts &texts()
{
	static Texts t;
	return t;
}
uint32_t hashOf(std::string_view s)
{
	uint32_t h = 2166136261u;
	for (unsigned char c : s) h = (h ^ c) * 16777619u;
	return h ^ h >> 15;
}
uint32_t hashOf(Value v)
{
	if (v.isString()) return v.str()->hash;
	uint64_t b = v.bits();
	if (v.isNumber() && v.raw() == 0) b = 0; // -0
	b ^= b >> 32;
	b *= 0x9E3779B97F4A7C15ull;
	return (uint32_t) (b >> 32);
}
} // namespace

String *intern(std::string_view s)
{
	Texts &t = texts();
	uint32_t h = hashOf(s);
	size_t mask = t.table.size() - 1;
	for (size_t at = h;; at++) {
		String *&x = t.table[at & mask];
		if (!x) break;
		if (x->hash == h && x->view() == s) return x;
	}
	if (t.count * 2 > mask) {
		std::vector<String *> old(t.table.size() * 2);
		old.swap(t.table);
		mask = t.table.size() - 1;
		for (String *x : old)
			if (x) {
				size_t at = x->hash;
				while (t.table[at & mask]) at++;
				t.table[at & mask] = x;
			}
	}
	auto x = (String *) malloc(offsetof(String, s) + s.size() + 1);
	x->hash = h;
	x->len = (uint32_t) s.size();
	memcpy(x->s, s.data(), s.size());
	x->s[s.size()] = 0;
	heap.texts += offsetof(String, s) + s.size() + 1;
	t.count++;
	size_t at = h;
	while (t.table[at & mask]) at++;
	return t.table[at & mask] = x;
}

const char *Value::type() const
{
	return nil() ? "nil" : isNumber() ? "a number" : isBool() ? "true or false" : isString() ? "a text" : isObject() ? "a record" : "something of Lua";
}
void Value::wrong(const char *wanted) const { fail("%s expected, got %s", wanted, type()); }

double single(double v) { return (double) (float) v; }

// Shapes ------------------------------------------------------------------------
Shape emptyShape { "", false, {} };

void Shape::build()
{
	if (keys.size() > 254) fail("%s has too many fields", name);
	uint32_t n = 8;
	while (n < keys.size() * 2) n *= 2;
	mask = n - 1;
	index.assign(n, 0);
	for (size_t i = 0; i < keys.size(); i++) {
		uint32_t at = keys[i]->hash;
		while (index[at & mask]) at++;
		index[at & mask] = (uint8_t) (i + 1);
	}
}

Shape *Shape::with(String *k)
{
	for (auto &n : next)
		if (n.first == k) return n.second;
	auto s = new Shape { "", false, keys }; // they stay until the program ends, as the kinds of records are few
	s->keys.push_back(k);
	s->build();
	next.push_back({ k, s });
	return s;
}

// Map ---------------------------------------------------------------------------
Value *Map::find(Value k)
{
	if (index.empty()) return nullptr;
	size_t mask = index.size() - 1;
	for (size_t at = hashOf(k);; at++) {
		uint32_t i = index[at & mask];
		if (!i) return nullptr;
		if (all[i - 1].k == k) return &all[i - 1].v;
	}
}

void Map::rebuild(size_t room)
{
	std::vector<Entry> kept;
	kept.reserve(room);
	for (auto &e : all)
		if (!e.v.nil()) kept.push_back(e);
	heap.account((ptrdiff_t) (kept.capacity() * sizeof(Entry)) - (ptrdiff_t) (all.capacity() * sizeof(Entry)));
	all.swap(kept);
	size_t n = 8;
	while (n < all.capacity() * 2) n *= 2;
	heap.account((ptrdiff_t) (n * 4) - (ptrdiff_t) (index.size() * 4));
	index.assign(n, 0);
	for (size_t i = 0; i < all.size(); i++) {
		size_t at = hashOf(all[i].k);
		while (index[at & (n - 1)]) at++;
		index[at & (n - 1)] = (uint32_t) (i + 1);
	}
}

// A removed entry stays in its place until the table is made anew, so one can go through it and remove meanwhile
void Map::set(Value k, Value v)
{
	if (Value *old = find(k)) {
		used += (uint32_t) !v.nil() - (uint32_t) !old->nil();
		*old = v;
		return;
	}
	if (v.nil()) return;
	if (all.size() == all.capacity()) rebuild(std::max<size_t>(4, (size_t) used * 2));
	all.push_back({ k, v });
	used++;
	size_t at = hashOf(k), mask = index.size() - 1;
	while (index[at & mask]) at++;
	index[at & mask] = (uint32_t) all.size();
}

// Objects -----------------------------------------------------------------------
Heap heap;
Value (*getLua)(Value, Value) = nullptr;
namespace {
std::vector<Object *> &everything()
{
	static std::vector<Object *> v;
	return v;
}
} // namespace

Object *Heap::make(Shape *shape, size_t fields)
{
	auto o = new (pool().take(sizeof(Object))) Object;
	objects++;
	born++;
	everything().push_back(o);
	o->shape = shape;
	size_t n = shape->fixed ? shape->keys.size() : fields;
	if (n) {
		o->slots = (Value *) pool().take(n * sizeof(Value));
		o->room = (uint16_t) n;
		for (size_t i = 0; i < n; i++) o->slots[i] = Value();
	}
	return o;
}

Side *Object::sides()
{
	if (!side) side = new (pool().take(sizeof(Side))) Side;
	return side;
}

void Object::grow(size_t n)
{
	auto s = (Value *) pool().take(n * sizeof(Value));
	for (size_t i = 0; i < n; i++) s[i] = i < room ? slots[i] : Value();
	if (slots) pool().give(slots, room * sizeof(Value));
	slots = s;
	room = (uint16_t) n;
}

Value Object::beside(String *k) const
{
	if (side->map)
		if (Value *v = side->map->find(Value(k)))
			if (!v->nil()) return *v;
	return side->proto ? side->proto->get(Value(k)) : Value();
}

Value Object::own(Value k) const
{
	if (k.isString()) {
		int i = shape->find(k.str());
		if (i >= 0 && i < room && !slots[i].nil()) return slots[i];
	} else if (k.isNumber() && side) {
		double n = k.raw();
		if (n >= 1 && n <= (double) side->list.size() && n == std::floor(n)) return side->list[(size_t) n - 1];
	}
	if (side && side->map)
		if (Value *v = side->map->find(k)) return v->nil() ? Value() : *v;
	return Value();
}

Value Object::get(Value k) const
{
	Value v = own(k);
	return v.nil() && side && side->proto ? side->proto->get(k) : v;
}

void Object::set(Value k, Value v)
{
	if (v.nil()) v = Value();
	if (k.isString()) {
		int i = shape->find(k.str());
		if (i >= 0) {
			if (i >= room) {
				if (v.nil()) return;
				grow(shape->fixed ? shape->keys.size() : (size_t) i + 1);
			}
			slots[i] = v;
			return;
		}
		if (v.nil()) {
			if (side && side->map) side->map->set(k, v);
			return;
		}
		if (!shape->fixed && shape->keys.size() < Shape::MOST && !(side && side->map && side->map->find(k))) {
			shape = shape->with(k.str());
			if (shape->keys.size() > room) grow(std::max(shape->keys.size(), (size_t) room + room / 2));
			slots[shape->keys.size() - 1] = v;
			return;
		}
	} else if (k.isNumber()) {
		double n = k.raw();
		size_t have = side ? side->list.size() : 0;
		if (n != n) fail("a number that is none as a key");
		if (n >= 1 && n <= (double) have && n == std::floor(n)) {
			auto &l = side->list;
			l[(size_t) n - 1] = v;
			if (v.nil() && (size_t) n == l.size())
				while (!l.empty() && l.back().nil()) l.pop_back();
			return;
		}
		if (n == (double) (have + 1)) {
			if (v.nil()) {
				if (side && side->map) side->map->set(k, v);
				return;
			}
			auto &l = list();
			size_t before = l.capacity();
			if (l.size() == before) l.reserve(std::max(before + before / 2, before + 1)); // most lists are never added to again
			heap.account((ptrdiff_t) ((l.capacity() - before) * sizeof(Value)));
			l.push_back(v);
			if (side->map && side->map->used) { // those that came before their turn
				side->map->set(k, Value());
				while (Value *more = side->map->find(Value(l.size() + 1))) {
					if (more->nil()) break;
					l.push_back(*more);
					side->map->set(Value(l.size()), Value());
				}
			}
			return;
		}
	} else if (k.nil())
		fail("nil as a key");
	if (v.nil() && !(side && side->map)) return;
	Side *s = sides();
	if (!s->map) s->map = new (pool().take(sizeof(Map))) Map;
	s->map->set(k, v);
}

void Object::become(Shape *to)
{
	if (shape == to) return;
	Shape *was = shape;
	Value *old = slots;
	uint16_t n = room;
	shape = to;
	slots = nullptr;
	room = 0;
	grow(to->keys.size());
	for (size_t i = 0; i < was->keys.size() && i < n; i++)
		if (!old[i].nil()) set(Value(was->keys[i]), old[i]);
	if (old) pool().give(old, n * sizeof(Value));
	if (side && side->map)
		for (auto &e : side->map->all)
			if (!e.v.nil() && e.k.isString()) {
				int i = to->find(e.k.str());
				if (i >= 0) {
					slots[i] = e.v;
					side->map->used--;
					e.v = Value();
				}
			}
	// A struct is read without asking further, so what it inherits is written into it
	if (side && side->proto)
		for (size_t i = 0; i < to->keys.size(); i++)
			if (slots[i].nil()) slots[i] = side->proto->get(Value(to->keys[i]));
}

bool Object::next(Value &k, Value &v) const
{
	size_t list = side ? side->list.size() : 0, i = 0;
	int phase = 0;
	if (!k.nil()) {
		if (k.isNumber() && k.raw() >= 1 && k.raw() <= (double) list && k.raw() == std::floor(k.raw())) i = (size_t) k.raw();
		else {
			int s = k.isString() ? shape->find(k.str()) : -1;
			if (s >= 0 && s < room) {
				phase = 1;
				i = (size_t) s + 1;
			} else {
				phase = 2;
				Value *at = side && side->map ? side->map->find(k) : nullptr;
				if (at) i = (size_t) ((Map::Entry *) ((char *) at - offsetof(Map::Entry, v)) - side->map->all.data()) + 1;
				else if (k.isNumber()) phase = 1; // it was the last of the list and has gone
				else fail("invalid key to 'next'");
			}
		}
	}
	if (phase == 0) {
		for (; i < list; i++)
			if (!side->list[i].nil()) {
				k = Value(i + 1);
				v = side->list[i];
				return true;
			}
		phase = 1;
		i = 0;
	}
	if (phase == 1) {
		for (; i < shape->keys.size() && i < room; i++)
			if (!slots[i].nil()) {
				k = Value(shape->keys[i]);
				v = slots[i];
				return true;
			}
		i = 0;
	}
	if (side && side->map)
		for (; i < side->map->all.size(); i++) {
			auto &e = side->map->all[i];
			if (!e.v.nil()) {
				k = e.k;
				v = e.v;
				return true;
			}
		}
	return false;
}

Object *list(std::initializer_list<Value> v)
{
	Object *o = heap.make();
	for (Value x : v) o->push(x);
	return o;
}

Object *record(std::initializer_list<Field> fields)
{
	Object *o = heap.make();
	for (auto &f : fields)
		if (!f.v.nil()) o->set(f.k, f.v);
	return o;
}

Value get(Value v, const Key &k)
{
	if (v.isObject()) return v.obj()->get(k);
	return get(v, Value(k.s));
}
Value get(Value v, Value k)
{
	if (v.isObject()) return v.obj()->get(k);
	if (v.isLua() && getLua) return getLua(v, k);
	if (k.isString()) fail("attempt to index %s (field '%s')", v.type(), k.str()->s);
	fail("attempt to index %s", v.type());
}

// What is still needed: everything that can be reached from a view or a root. Not by recursion, as lists of the state can be long chains
void Heap::collect()
{
	std::vector<Object *> todo;
	auto need = [&](Value v) {
		if (v.isObject()) {
			Object *o = v.obj();
			if (!o->marked) {
				o->marked = true;
				todo.push_back(o);
			}
		} else if (v.isLua() && markLua)
			markLua(v.ref());
	};
	for (Object *o : roots) need(Value(o));
	auto &all = everything();
	for (Object *o : all)
		if (o->views) need(Value(o));
	while (!todo.empty()) {
		Object *o = todo.back();
		todo.pop_back();
		for (size_t i = 0; i < o->room; i++) need(o->slots[i]);
		if (Side *s = o->side) {
			for (Value v : s->list) need(v);
			if (s->map)
				for (auto &e : s->map->all)
					if (!e.v.nil()) {
						need(e.k);
						need(e.v);
					}
			if (s->proto) need(Value(s->proto));
		}
	}
	size_t kept = 0;
	for (Object *o : all) {
		if (o->marked) {
			o->marked = false;
			all[kept++] = o;
			continue;
		}
		if (o->slots) pool().give(o->slots, o->room * sizeof(Value));
		if (Side *s = o->side) {
			account(-(ptrdiff_t) (s->list.capacity() * sizeof(Value)));
			if (s->map) {
				account(-(ptrdiff_t) (s->map->all.capacity() * sizeof(Map::Entry) + s->map->index.size() * 4));
				s->map->~Map();
				pool().give(s->map, sizeof(Map));
			}
			s->~Side();
			pool().give(s, sizeof(Side));
		}
		pool().give(o, sizeof(Object));
		objects--;
	}
	all.resize(kept);
	born = 0;
	if (sweepLua) sweepLua();
}

} // namespace dgms
