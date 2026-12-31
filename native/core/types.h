// The kinds of records that the rules work with. Each is a struct of values; Lua sees the same fields by their names. What they mean stands
// beside the Lua code that they come from: src/combat.lua, src/state.lua, src/rom/shared.lua, src/items.lua.
#pragma once
#include "value.h"

namespace dgms {

std::vector<String *> fieldNames(const char *list); // "a, b, c"

// DGMS_KIND(Name, a, b, c): struct Name with these fields, and the same names for Lua. Fields of mods are kept beside them
#define DGMS_KIND(Name, ...)                                                                                                                  \
	struct Name {                                                                                                                              \
		Value __VA_ARGS__;                                                                                                                     \
		static Shape &shape()                                                                                                                  \
		{                                                                                                                                      \
			static Shape s { #Name, true, ::dgms::fieldNames(#__VA_ARGS__) };                                                                               \
			return s;                                                                                                                          \
		}                                                                                                                                      \
	}

// A Digimon, in the team as in a battle: one record, as its HP and what it wears count in both
DGMS_KIND(Fighter, id, level, exp, hp, sp, name, nick, stats, skills, gear, affinity, eva, resist, personality, place, loyalty, equip, traits, extra,
	stress, enemy, wild, weights, healSkill, clock, step, status, statusStays, mods, support, lends, protects, guarding, waking, main, parts, ails,
	plan, egg, farm, favor, moves, degree, stage, stunned, own, ahead, among, rank, again, wide, shielded, flees);
DGMS_KIND(Stats, hp, sp, atk, def, spirit, spd);
DGMS_KIND(Status, id, turns, value);
DGMS_KIND(Mod, add, turns, of);
DGMS_KIND(Effect, type, value, percent, element, idle);
DGMS_KIND(Skill, id, name, sp, element, kind, effects, hits, targets, all, own, itself, acc, crit, turns, stagger, disk, rounds, gives, throws);
DGMS_KIND(Item, id, name, category, effect, value, percent, targets, all, price, sell, race, races, tier, level, flag, bonus, resist, statusResist, set,
	skill, gives, cures, named, battle);
// What a Digimon wears and its traits, added up
DGMS_KIND(Gear, atk, def, spirit, spd, hit, eva, crit, run, damage, money, exp, resist, statusResist, skills, set, drop, cost, turns, heal, scan, train,
	immune, reduce, shares, disk);
DGMS_KIND(Trait, id, name, bonus, resist, statusResist, immune, reduce, guards);
DGMS_KIND(Species, id, name, base, wild, evolutions, sprite, race, guards);
DGMS_KIND(Ail, def, turns, n, by);
// One thing that a skill did, in the order in which it is shown
DGMS_KIND(Result, who, damage, crit, down, miss, heal, sp, status, mod, up, cured, revived, thrown, mark, ail, exp, stress);
// The state of a game: what a save holds
DGMS_KIND(Game, party, reserve, farm, scan, flags, vars, items, money, food, points, rank, map, pos, time, shops, name, farms, goods, seen, beaten,
	owned, met, eggs, dayTime, farmDays, deeds, begin, seed, play, slot);

template <class T> T &as(Object *o)
{
	static_assert(sizeof(T) % sizeof(Value) == 0);
	if (o->shape != &T::shape()) o->become(&T::shape());
	return *(T *) o->slots;
}
template <class T> T &as(Value v) { return as<T>(v.obj()); }
template <class T> T *maybe(Value v) { return v ? &as<T>(v.obj()) : nullptr; } // nullptr: nil or false
template <class T> Object *make() { return heap.make(&T::shape()); }

} // namespace dgms
