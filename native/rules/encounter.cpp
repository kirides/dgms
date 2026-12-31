// src/encounter.lua: who comes in the wild battles of Dawn, Dusk and Lost Evolution, and what a beaten one leaves
#include "rules.h"
#include <algorithm>

namespace dgms {
namespace {
DGMS_KIND(Formation, rate, members, places, loot);
DGMS_KIND(Limits, maxData, maxWidth);
DGMS_KIND(Group, step, pick, area);
DGMS_KIND(Pick, species, percent, when, loot, data, width);
DGMS_KIND(Area, one, most);
const Key OF("of"), WEIGHT("weight"), ITEM("item"), BITS("bits");
const size_t KINDS = 3;

Object *limits()
{
	static Object *o = [] {
		Object *o = make<Limits>();
		heap.roots.push_back(o);
		as<Limits>(o).maxData = 0x46000;
		as<Limits>(o).maxWidth = 1440;
		return o;
	}();
	return o;
}

bool holds(Value c, Value flags) { return !c || (bool) (flags ? get(flags, get(c, Value(1))) : Value()) == (bool) get(c, Value(2)); }
bool allowed(Value when, Value flags)
{
	if (!when) return true;
	Value c[4];
	for (int i = 0; i < 4; i++) c[i] = get(when, Value(i + 1));
	bool first = c[0] || c[1], second = c[2] || c[3];
	if (!first && !second) return true;
	return (first && holds(c[0], flags) && holds(c[1], flags)) || (second && holds(c[2], flags) && holds(c[3], flags));
}

double count(Value group, Value area, const Rng &rng)
{
	if (area && rng(100) - 1 < as<Area>(area).one.num()) return 1;
	Value most = area ? as<Area>(area).most : Value();
	return rng(std::max(1.0, most ? most.num() : (double) as<Group>(group).pick.obj()->size()));
}

struct Building {
	Object *o = make<Formation>(), *members = list(), *places = list(), *loot = list();
	std::vector<int> free { 1, 2, 3, 4, 5 };
	Building()
	{
		auto &f = as<Formation>(o);
		f.rate = 1;
		f.members = members;
		f.places = places;
		f.loot = loot;
	}
	void add(Pick &p, const Rng &rng)
	{
		size_t k = members->size() + 1, at = (size_t) rng((double) free.size()) - 1;
		members->push(p.species);
		places->push(free[at]);
		if (p.loot) loot->set(Value(k), p.loot);
		free.erase(free.begin() + (ptrdiff_t) at);
	}
};

Object *drawn(Group &group, Value flags, const Rng &rng)
{
	std::vector<Value> l;
	double sum = 0;
	for (Value v : items(group.pick)) {
		Pick &p = as<Pick>(v);
		bool comes = true;
		for (int k = 1; k <= 4 && p.when; k++) comes = comes && holds(get(p.when, Value(k)), flags);
		if (!comes) continue;
		l.push_back(v);
		sum += p.percent.num();
	}
	if (sum < 1) {
		l = { group.pick.obj()->at(1) };
		sum = 0;
	}
	Building b;
	Area &area = as<Area>(group.area);
	double n = rng(100) - 1 < area.one.num() ? 1 : std::min(5.0, std::max(1.0, area.most.num()));
	for (double k = 1; k <= n; k++) {
		double roll = sum > 0 ? rng(sum) : 0;
		Value p;
		for (Value one : l) {
			p = one;
			roll -= as<Pick>(one).percent.num();
			if (roll <= 0) break;
		}
		b.add(as<Pick>(p), rng);
	}
	return b.o;
}

Object *formation(Value groupValue, Value area, Value flags, const Rng &rng)
{
	Group &group = as<Group>(groupValue);
	if (group.area) return drawn(group, flags, rng);
	double n = count(groupValue, area, rng), room = as<Limits>(limits()).maxData.num(), width = 0;
	Object *picks = group.pick.obj();
	std::vector<Value> kinds;
	auto taken = [&](Value species) {
		return std::any_of(kinds.begin(), kinds.end(), [&](Value k) { return as<Pick>(k).species == species; });
	};
	size_t i = (size_t) rng((double) picks->size());
	for (int t = 0; t < 128; t++) {
		Pick &p = as<Pick>(picks->at(i));
		if (rng(100) - 1 < p.percent.num() && room > p.data.num(0) && allowed(p.when, flags) && !taken(p.species)) {
			kinds.push_back(picks->at(i));
			room -= p.data.num(0);
			if (kinds.size() == KINDS) break;
		}
		i = i % picks->size() + 1;
	}
	if (kinds.empty()) kinds.push_back(picks->at(1));
	Building b;
	while ((double) b.members->size() < n && !b.free.empty()) {
		Pick &p = as<Pick>(kinds[(size_t) rng((double) kinds.size()) - 1]);
		width += p.width.num(0);
		if (width > as<Limits>(limits()).maxWidth.num()) break;
		b.add(p, rng);
	}
	return b.o;
}

void luaLoot(Call &c) // loot(list, rare, rng)
{
	Rng rng { c[2] };
	if (c[1] && rng(210) > 201) return c.ret(c[1]);
	double roll = rng(c[0] ? get(c[0], OF).num(200) : 200) - 1;
	for (Value l : items(c[0])) {
		roll -= get(l, WEIGHT).num();
		if (roll < 0) return c.ret(get(l, ITEM), get(l, BITS));
	}
}

Register part { { "src.encounter",
	{ { "allowed", [](Call &c) { c.ret(allowed(c[0], c[1])); } }, { "count", [](Call &c) { c.ret(count(c[0], c[1], Rng { c[2] })); } },
		{ "formation", [](Call &c) { c.ret(formation(c[0], c[1], c[2], Rng { c[3] })); } }, { "loot", luaLoot } },
	{}, limits } };
} // namespace
} // namespace dgms
