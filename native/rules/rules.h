// The rules of the games, in C++. The functions have the names and do the same as those of the Lua files they come from, where the addresses of
// the originals stand as well. rng(n) gives 1 to n; the order in which numbers are drawn is part of the rules.
#pragma once
#include "core/types.h"
#include "lua/store.h"
#include <vector>

namespace dgms {

struct Keys {
	Key atk { "atk" }, def { "def" }, spirit { "spirit" }, spd { "spd" }, hp { "hp" }, sp { "sp" }, resist { "resist" }, counter { "counter" }, all { "all" },
		cost { "cost" }, heal { "heal" }, disk { "disk" }, parts { "parts" }, place { "place" }, enemy { "enemy" }, over { "over" }, traits { "traits" },
		species { "species" }, items { "items" }, skills { "skills" }, base { "base" }, support { "support" }, bonus { "bonus" }, game { "game" }, wild { "wild" },
		clocks { "clocks" }, reserve { "reserve" }, statusStays { "statusStays" }, effect { "effect" }, effects { "effects" }, targets { "targets" },
		own { "own" }, itself { "itself" }, guards { "guards" }, equip { "equip" }, id { "id" }, picks { "picks" }, one { "one" }, element { "element" },
		race { "race" }, changes { "changes" }, value { "value" }, percent { "percent" }, stats { "stats" }, turns { "turns" }, kind { "kind" }, type { "type" },
		name { "name" };
};
extern const Keys K;

inline Fighter &F(Value v) { return as<Fighter>(v); }
inline Value body(Value m) // the one with the HP
{
	Value main = F(m).main;
	return main ? main : m;
}
inline bool bit(double mask, int n) { return ((int64_t) mask >> n) & 1; }

namespace ails { // src/ails.lua: what mods let a Digimon have
double stat(Value m, const Key &key, double v);
double resist(Value m, Value element);
double damage(Value a, Value d, double n);
Value find(Value m, Value id, size_t *at = nullptr);
bool curable(Value m);
bool cure(Value m);
void land(Value content, Value a, Value what, const std::vector<Value> &targets, Object *results, const Rng &rng, bool attack);
}

namespace rules { // data/rules.lua
DGMS_KIND(Numbers, guard, encounterLimit, encounterRoll, wildLevels, run, statusNames, wildLoyalty, loyalty, carry, maxMoney, names, maxPoints, partySize,
	wildPartySize, basicSkill);
Numbers &numbers(); // what can be changed without writing code: Rules.loyalty = 40 in Lua sets it here
double stat(Value m, const Key &key);
double share(Value gear, Value kind, double v, Value sum);
double resistChange(Value m, Value element);
bool damage(Value a, Value d, Value skill, double power, const Rng &rng, double landed, double &dmg, bool &crit); // false: missed
double heal(Value effect, double max); // a skill's effect or an item
}

namespace combat { // src/combat.lua
enum { POISON = 0, CONFUSION = 1, FAINT = 2, PARALYSIS = 3, SLEEP = 4, STAGGER = 5, KO = 6 };
Value effect(Value skill, int type);
uint32_t covers(Value skill, Value target); // bits 1 to 5: the places
std::vector<Value> reach(Value side, Value skill, Value target, bool *one = nullptr);
void support(Value units);
void guards(Value units);
bool move(Value units, Value m, double place);
void clear(Value units);
Value lends(Value content, Value m);
double cost(Value m, Value skill);
}

} // namespace dgms
