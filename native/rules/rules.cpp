// data/rules.lua
#include "rules.h"
#include <algorithm>
#include <cmath>

namespace dgms {
const Keys K;

namespace rules {

namespace {
Object *numbersRecord()
{
	static Object *o = [] {
		Object *o = make<Numbers>();
		heap.roots.push_back(o);
		auto &n = as<Numbers>(o);
		n.guard = 0.5;
		n.encounterLimit = 50000;
		n.encounterRoll = 30;
		n.wildLevels = list({ 3, 7 });
		n.run = record({ { "faster", 75 }, { "slower", 50 } });
		n.statusNames = record({ { 0, "status.0" }, { 1, "status.1" }, { 3, "status.3" }, { 4, "status.4" }, { 5, "status.5" } });
		n.wildLoyalty = 90;
		n.loyalty = 33;
		n.carry = record({ { "each", 99 }, { "gear", 50 } });
		n.maxMoney = 999999;
		n.names = record({ { "player", 5 }, { "digimon", 8 }, { "farm", 12 } });
		n.maxPoints = 999999;
		n.partySize = record({ { "front", 3 }, { "reserve", 3 }, { "all", 40 } });
		n.wildPartySize = list({ 1, 3 });
		n.basicSkill = record({ { "name", "Attack" }, { "sp", 0 }, { "element", 0 }, { "kind", 0 },
			{ "effects", list({ record({ { "type", 1 }, { "value", 3 } }) }) }, { "hits", 1 }, { "targets", 4 }, { "acc", 99 }, { "crit", 3 } });
		return o;
	}();
	return o;
}
} // namespace
Numbers &numbers() { return as<Numbers>(numbersRecord()); }

namespace {
Hook onStat { "stat", {} }, onDamage { "damage", {} }, onHeal { "heal", {} }, onShare { "share", {} }, onResist { "resistChange", {} };
double f32(double n) { return (double) (float) n; }
double add(Value mods, const Key &k)
{
	if (!mods) return 0;
	Value m = mods.obj()->get(k);
	return m ? as<Mod>(m).add.num(0) : 0;
}
} // namespace
namespace ours {
double stat(Value m, const Key &key);
double share(Value gear, Value kind, double v, Value sum);
double resistChange(Value m, Value element);
double heal(Value effect, double max);
bool damage(Value a, Value d, Value skill, double power, const Rng &rng, double landed, double &dmg, bool &crit);
}

// The engine asks these; where a mod has put a function of its own in the place of one, that is asked. A mod that calls what was there
// before gets the engine's own (in `ours`), so it does not come back here.
double stat(Value v, const Key &key) { return onStat ? call(onStat.f, { v, Value(key.s) }).num() : ours::stat(v, key); }
double share(Value gear, Value kind, double v, Value sum) { return onShare ? call(onShare.f, { gear, kind, v, sum }).num() : ours::share(gear, kind, v, sum); }
double resistChange(Value v, Value element) { return onResist ? call(onResist.f, { v, element }).num() : ours::resistChange(v, element); }
double heal(Value effect, double max) { return onHeal ? call(onHeal.f, { effect, max }).num() : ours::heal(effect, max); }
bool damage(Value a, Value d, Value skill, double power, const Rng &rng, double landed, double &dmg, bool &crit)
{
	if (!onDamage) return ours::damage(a, d, skill, power, rng, landed, dmg, crit);
	Value second, r = call(onDamage.f, { a, d, skill, power, rng.f, landed }, &second);
	if (!r) return false;
	dmg = r.num();
	crit = (bool) second;
	return true;
}

namespace ours {
double stat(Value v, const Key &key)
{
	Fighter &m = F(v);
	double n = get(m.stats, key).num() + add(m.mods, key) + (m.support ? get(m.support, key).num(0) : 0);
	return F(body(v)).ails ? ails::stat(v, key, n) : n;
}

double share(Value gear, Value kind, double v, Value sum)
{
	Value one;
	if (gear)
		if (Value s = as<Gear>(gear).shares) one = get(s, kind);
	if (!one) return whole(v * sum.num(0) / 100);
	double n = 0;
	for (Value p : items(one)) n += whole(v * p.num() / 100);
	return n;
}

double resistChange(Value v, Value element)
{
	Fighter &m = F(v);
	double n = 0;
	if (m.mods) {
		Object *mods = m.mods.obj();
		if (Value all = mods->get(K.resist)) {
			Mod &a = as<Mod>(all);
			if (!a.of || get(a.of, element)) n += a.add.num(0);
		}
		char name[32];
		snprintf(name, sizeof name, "resist%.14g", element.num());
		if (Value one = mods->get(Value(name))) n += as<Mod>(one).add.num(0);
	}
	return F(body(v)).ails ? n + ails::resist(v, element) : n;
}

bool damage(Value av, Value dv, Value sv, double power, const Rng &rng, double landed, double &dmg, bool &crit)
{
	Fighter &a = F(av), &d = F(dv);
	Skill &skill = as<Skill>(sv);
	auto roll = [&](double n) { return rng(n) - 1; };
	Gear *gear = maybe<Gear>(a.gear);
	double level = a.level.num(), element = skill.element.num();
	bool own = a.affinity && get(a.affinity, skill.element);
	double hit = whole(((skill.acc.num() + (gear ? gear->hit.num(0) : 0)) * 10 + 2 * level) * (1000 - (d.eva.num(0) * 10 + 2 * level)) / 1000) + (own ? 20 : 0);
	if (hit <= roll(1000)) return false;
	double atk = f32(rules::stat(av, K.atk) + 0.75 * rules::stat(av, K.spirit)) * f32(1 + f32(level / 400));
	atk = f32(f32(atk) / 4 * f32(2 + f32(power / 14)));
	double def = f32(f32(rules::stat(dv, K.def) + rules::stat(dv, K.spirit) / 2) * f32(f32(power / 64) + f32(0.4)));
	double res = 500;
	if (element > 0) {
		if (d.resist) res = get(d.resist, skill.element).num(500);
		res += rules::resistChange(dv, skill.element);
	}
	dmg = whole(f32(atk - def));
	if (own) dmg = whole(dmg * 115 / 100);
	if (a.affinity) {
		dmg = dmg - whole(dmg * whole((res - 500) / 10) / 100);
		if (dmg < 0) dmg = 1;
	} else
		dmg = whole(dmg * whole((1500 - res) / 10) / 100);
	Value less = d.gear ? as<Gear>(d.gear).reduce : Value();
	if (less && element > 0 && !(a.affinity && element == 4))
		dmg = dmg - rules::share(d.gear, skill.element, dmg, get(less, skill.element)) - rules::share(d.gear, Value(K.all.s), dmg, get(less, K.all));
	crit = skill.crit.num() + (gear ? gear->crit.num(0) : 0) + (a.loyalty.num(0) >= 100 ? 5 : 0) + (own ? 5 * (landed + 1) : 0) > roll(100);
	if (d.guarding && !crit) dmg = whole(dmg * numbers().guard.num());
	double more = (gear ? gear->damage.num(0) : 0) + (crit ? whole(dmg / 2) : 0);
	dmg = whole(dmg * (95 + roll(11)) / 100) + more;
	dmg = clamp(dmg, 1, 9999);
	return true;
}

double heal(Value effect, double max)
{
	double value = get(effect, K.value).num();
	return std::min(9999.0, get(effect, K.percent) ? std::floor(max * value / 100) : value);
}
} // namespace ours

namespace {
const char *const SIX[] = { "hp", "sp", "atk", "def", "spirit", "spd" };
Value floorMod(double a, double b) { return a - std::floor(a / b) * b; }

void luaStats(Call &c) // stats(sp, level, growth)
{
	Value sp = c[0], b = get(sp, K.base), growth = c[2];
	double level = c[1].num();
	Object *o = make<Stats>();
	Stats &out = as<Stats>(o);
	if (!(b && growth)) {
		double v = floorMod(get(sp, K.id).num() * 37, 11).num();
		out.hp = 30 + v + level * 7;
		out.sp = 12 + v + level * 2;
		out.atk = 8 + floorMod(v, 5).num() + level * 2;
		out.def = 6 + floorMod(v * 3, 5).num() + level * 2;
		out.spirit = 6 + floorMod(v, 5).num() + level * 2;
		out.spd = 5 + floorMod(v * 7, 7).num() + level;
		return c.ret(o);
	}
	static const Key GAINS("gains"), KIND("statType"), RANGE("range"), MIN("min"), LEVEL("level");
	double from = get(b, LEVEL).num();
	get(get(growth, GAINS), get(b, KIND)).obj()->each([&](Value name, Value g) {
		double n = std::max(get(g, RANGE).num(), 1.0), min = get(g, MIN).num(), sum = 0;
		for (double i = 0; i <= n - 1; i++) sum += std::floor((min + i) / 10);
		o->set(name, std::max(1.0, std::floor(get(b, name).num() + (level - from) * sum / n + 0.5)));
	});
	c.ret(o);
}
void luaGain(Call &c) // gain(sp, growth, rng)
{
	Value b = get(c[0], K.base), growth = c[1];
	if (!(b && growth)) return c.ret(Value());
	Rng rng { c[2] };
	static const Key GAINS("gains"), KIND("statType"), RANGE("range"), MIN("min");
	Object *o = make<Stats>();
	for (const char *name : SIX) {
		Value g = get(get(get(growth, GAINS), get(b, KIND)), Value(name));
		o->set(Value(name), std::max(0.0, std::floor((get(g, MIN).num() + rng(std::max(get(g, RANGE).num(), 1.0)) - 1) / 10)));
	}
	c.ret(o);
}
void luaWildStats(Call &c)
{
	Value w = get(c[0], K.wild);
	Object *o = make<Stats>();
	for (const char *name : SIX) o->set(Value(name), get(w, Value(name)));
	c.ret(o);
}
void luaStat(Call &c) { c.ret(ours::stat(c[0], Key(c[1].str()->s))); }
void luaShare(Call &c) { c.ret(ours::share(c[0], c[1], c[2].num(), c[3])); }
void luaResistChange(Call &c) { c.ret(ours::resistChange(c[0], c[1])); }
void luaDamage(Call &c)
{
	double n;
	bool crit;
	if (!ours::damage(c[0], c[1], c[2], c[3].num(), Rng { c[4] }, c.num(5, 0), n, crit)) return c.ret(Value());
	c.ret(n, crit);
}
void luaHeal(Call &c) { c.ret(ours::heal(c[0], c[1].num())); }
void luaWildSpeed(Call &c)
{
	Rng rng { c[1] };
	double spd = c[0].num(), by = rng(spd < 100 ? 11 : 5) - 1;
	if (rng(2) == 1) by = -by;
	c.ret(std::max(1.0, std::floor(spd * (100 + by) / 100)));
}
void luaExpPerLevel(Call &c)
{
	static const Key EXP("exp"), GROWTH("growth");
	double level = c[0].num();
	Value base = c[1] ? get(c[1], K.base) : Value();
	if (base && c[2]) return c.ret(get(get(get(c[2], EXP), get(base, GROWTH)), std::min(level, 98.0)));
	c.ret(10 + level * 6);
}
void luaExpReward(Call &c)
{
	static const Key TOTAL("expTotal");
	Value wild = c[1] ? get(c[1], K.wild) : Value(), n = wild ? get(wild, TOTAL) : Value();
	c.ret(n ? n : Value(4 + F(c[0]).level.num() * 3));
}

Register part { { "data.rules",
	{ { "stats", luaStats }, { "gain", luaGain }, { "wildStats", luaWildStats }, { "stat", luaStat }, { "share", luaShare },
		{ "resistChange", luaResistChange }, { "damage", luaDamage }, { "heal", luaHeal }, { "wildSpeed", luaWildSpeed },
		{ "expPerLevel", luaExpPerLevel }, { "expReward", luaExpReward } },
	{ &onStat, &onDamage, &onHeal, &onShare, &onResist }, numbersRecord } };
} // namespace
} // namespace rules
} // namespace dgms
