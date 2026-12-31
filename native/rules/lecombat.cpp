// src/lecombat.lua: the fights of Lost Evolution. Same functions as src/combat.lua; what is not here comes from there. The Lua file says what the
// numbers are and where the original has them
#include "rules.h"
#include <algorithm>

namespace dgms::lecombat {
namespace {
using namespace dgms::combat;
using List = std::vector<Value>;

DGMS_KIND(Law, LOYALTY, things, friends, STAGES, throws, RUN);
DGMS_KIND(Mean, hit, crit); // of an enemy
const Key ACTED("acted"), LAST("last"), FIRST("first"), GONE("gone"), WIDE("wide"), FLEES("flees"), CRIT("crit"), HIT("hit"), SPD("spd"), STAGE("stage"),
	DEFENCE("defence"), RUN("run"), DAMAGE("damage");

Hook onDamage { "damage", {} }, onCost { "cost", {} }, onLends { "lends", {} };

Object *law()
{
	static Object *o = [] {
		Object *o = make<Law>(), *stages = list({ 0.9, 0.95, 1, 1.05, 1.1, 1.15 });
		heap.roots.push_back(o);
		stages->set(Value(0), 0);
		auto &l = as<Law>(o);
		l.LOYALTY = 30;
		l.things = 5;
		l.friends = true;
		l.STAGES = stages;
		l.throws = true;
		l.RUN = 66;
		return o;
	}();
	return o;
}
Law &L() { return as<Law>(law()); }

double add(double a, double b) { return single(a + b); }
double mul(double a, double b) { return single(a * b); }
double div(double a, double b) { return single(a / b); }

Fighter &B(Value m) { return F(body(m)); }
Stats &stats(Value m) { return as<Stats>(F(m).stats); }
double friendship(Value v)
{
	Fighter &m = F(v);
	return m.enemy ? L().LOYALTY.num() : m.loyalty ? m.loyalty.num() : rules::numbers().loyalty.num();
}
double gear(Value m, const Key &k) { return F(m).gear ? get(F(m).gear, k).num(0) : 0; }
bool enemy(Value m) { return (bool) F(m).enemy; }

double current(Value v, const Key &key)
{
	v = body(v);
	Fighter &m = F(v);
	Value mod = m.mods ? get(m.mods, key) : Value();
	double n = get(m.stats, key).num() - gear(v, key) + (mod ? as<Mod>(mod).add.num(0) : 0);
	return m.ails ? ails::stat(v, key, n) : n;
}
double helped(Value v, const Key &key, double stat)
{
	v = body(v);
	double more = F(v).support ? get(F(v).support, key).num(0) : 0;
	return add(add(stat, gear(v, key)), add(more, div(more > 0 ? friendship(v) : 0, 5)));
}
double sumOf(Value m, const Key &key)
{
	double sum = 0;
	Value shares = F(m).gear ? as<Gear>(F(m).gear).shares : Value();
	for (Value v : items(shares ? get(shares, key) : Value())) sum += v.num();
	return sum;
}
double cost(Value m, Value skill)
{
	if (onCost) return call(onCost.f, { m, skill }).num();
	double sp = get(skill, K.sp).num(0);
	return std::max(0.0, sp - std::floor(sp * gear(m, K.cost) / 100));
}

double wide(Value m) { return F(m).wide.num(1); }
bool left(Value m, double &at) // the leftmost of its places
{
	Value p = F(m).place;
	if (!p) return false;
	at = p.num() - std::floor((wide(m) - 1) / 2);
	return true;
}
double left(Value m)
{
	double at;
	if (!left(m, at)) fail("this one stands nowhere");
	return at;
}

void support(Value units)
{
	for (Value mv : items(units)) {
		Fighter &m = F(mv);
		m.support = Value();
		double a, b;
		if (m.main || !left(mv, a)) continue;
		for (Value ov : items(units)) {
			Fighter &o = F(ov);
			if (ov == mv || o.main || enemy(ov) != enemy(mv) || !o.lends || o.hp.num() <= 0 || !left(ov, b) || std::abs(b - a) != 1) continue;
			if (!m.support) m.support = record();
			Object *s = m.support.obj();
			o.lends.obj()->each([&](Value stat, Value v) { s->set(stat, s->get(stat).num(0) + v.num()); });
		}
	}
}

// Beginning ---------------------------------------------------------------------
Value wildOf(Value content, Value m) { return F(m).wild ? F(m).wild : get(get(get(content, K.species), F(m).id), K.wild); }

void prepare(Value content, Value enemies)
{
	double sum = 0;
	bool any = false;
	for (Value m : items(enemies)) {
		Value w = wildOf(content, m);
		double n = std::max(1.0, w ? get(w, WIDE).num(1) : 1);
		F(m).wide = n;
		sum += n;
		any = any || n > 1;
	}
	if (!any) return;
	auto &all = enemies.obj()->list();
	while (sum > 5) {
		sum -= wide(all.back());
		all.pop_back();
	}
	double place = std::max(0.0, std::floor((5 - sum) / 2)) + 1;
	for (Value m : items(enemies)) {
		Object *parts = record();
		double n = wide(m), middle = std::floor((n - 1) / 2);
		for (double i = 0; i < n; i++) {
			if (i == middle) continue;
			Object *part = make<Fighter>();
			as<Fighter>(part).main = m;
			as<Fighter>(part).place = place + i;
			as<Fighter>(part).parts = false;
			part->sides()->proto = m.obj();
			parts->set(Value(place + i), part);
		}
		F(m).parts = parts;
		F(m).place = place + middle;
		place += n;
	}
}

void enter(Value content, Value v)
{
	combat::clear(list({ v }));
	Fighter &m = F(v);
	m.stunned = m.ahead = m.among = Value();
	if (m.main) return;
	m.shielded = call(lua("src.fixes", "on"), { get(content, K.game), Value(DEFENCE.s) });
	Value sp = get(get(content, K.species), m.id), base = get(sp, K.base), wild = m.wild ? m.wild : get(sp, K.wild);
	m.lends = onLends ? call(onLends.f, { content, v }) : combat::lends(content, v);
	m.stage = base ? get(base, STAGE).num(0) : 0;
	m.own = Value();
	if (wild) {
		Object *own = make<Mean>();
		as<Mean>(own).hit = get(wild, HIT).num(0);
		as<Mean>(own).crit = get(wild, CRIT).num(0);
		m.own = own;
	}
	m.flees = wild ? get(wild, FLEES).num(0) : 0;
}

void begin(Value content, Value units)
{
	double rank = 0;
	for (Value m : items(units)) {
		enter(content, m);
		if (!F(m).main) F(m).rank = rank++ + (enemy(m) ? 6 : 0);
	}
	Object *u = units.obj();
	u->set(ACTED, record());
	u->set(LAST, Value());
	u->set(FIRST, Value());
	support(units);
}

void replace(Value content, Value units, Value old, Value fresh)
{
	Object *u = units.obj();
	for (Value &m : u->list())
		if (m == old) m = fresh;
	combat::clear(list({ old }));
	F(old).stunned = Value();
	enter(content, fresh);
	Value gone = u->get(GONE), acted = u->get(ACTED);
	if (!gone) u->set(GONE, gone = record());
	gone.obj()->set(old, (bool) get(acted, old));
	acted.obj()->set(old, Value());
	Value was = get(gone, fresh);
	acted.obj()->set(fresh, was.isBool() && !was ? Value() : Value(true));
	u->set(LAST, Value());
	if (!F(fresh).rank) F(fresh).rank = 5;
	support(units);
}

double reward(Value team, Value name, double n)
{
	Key key(name.str()->s);
	double traits = 0, worn = 0;
	for (Value m : items(team))
		if (F(m).hp.num() > 0) {
			double own = sumOf(m, key), more = gear(m, key) - own;
			traits += own;
			worn += more > worn ? more : 0;
		}
	n += std::floor(n * traits / 100);
	return n + std::floor(n * worn / 100);
}

void clearAll(Value units)
{
	combat::clear(units);
	for (Value v : items(units)) {
		Fighter &m = F(v);
		m.stunned = m.ahead = m.among = m.rank = Value();
		if (m.enemy) continue;
		bool down = m.hp.num() <= 0;
		if (down) m.hp = 1;
		m.loyalty = clamp(friendship(v) + (down ? -4 : 1), 1, 100);
	}
}

// Turn order ----------------------------------------------------------------------
double speed(Value v)
{
	v = body(v);
	return add(gear(v, SPD) + (F(v).support ? get(F(v).support, SPD).num(0) : 0), current(v, SPD));
}
bool faster(Value a, Value b)
{
	double x = speed(a), y = speed(b);
	return x != y ? x > y : F(a).rank.num(0) > F(b).rank.num(0);
}
template <class T> Value waiting(Value units, T acted, Value first)
{
	Value best;
	for (Value m : items(units)) {
		if (F(m).main || acted(m) || F(m).hp.num() <= 0) continue;
		if (best) {
			bool a = Value(enemy(m)) == first, b = Value(enemy(best)) == first;
			if (!first.nil() && a != b ? !a : !faster(m, best)) continue;
		}
		best = m;
	}
	return best;
}

double times(Value m, Value units, const Rng &rng)
{
	static const double TIMES[3][3] = { { 4, 1600, 25 }, { 3, 800, 35 }, { 2, 300, 45 } };
	double sum = 0, n = 0;
	for (Value o : items(units))
		if (!F(o).main && enemy(o) != enemy(m)) {
			sum = add(sum, current(o, SPD) + gear(o, SPD));
			n++;
		}
	double v = add(current(m, SPD), gear(m, SPD) - sumOf(m, SPD) + sumOf(m, CRIT)), ahead = add(v, -div(sum, std::max(1.0, n)));
	for (auto &t : TIMES)
		if (rng(98) < div(add(v, -t[1]), 10) && rng(99) <= add(t[2], ahead)) return t[0];
	return 1;
}

Value next(Value units)
{
	support(units);
	Object *u = units.obj();
	if (!u->get(ACTED)) u->set(ACTED, record());
	u->set(GONE, Value());
	Value last = u->get(LAST);
	if (last && F(last).ahead.num(0) > 0 && F(last).hp.num() > 0) {
		F(last).again = true;
		return last;
	}
	auto acted = [&](Value m) { return (bool) get(u->get(ACTED), m); };
	Value m = waiting(units, acted, u->get(FIRST));
	if (!m) {
		u->set(ACTED, record());
		u->set(FIRST, Value());
		m = waiting(units, acted, Value());
	}
	if (!m) return {};
	u->get(ACTED).obj()->set(m, true);
	u->set(LAST, m);
	F(m).ahead = F(m).again = Value();
	F(m).among = units;
	return m;
}

Object *preview(Value units, double n, bool once)
{
	Object *out = list(), *u = units.obj();
	Value last = u->get(LAST), side = u->get(FIRST);
	if (!once && last && F(last).hp.num() > 0)
		for (double i = 1; i <= std::min(n, F(last).ahead.num(0)); i++) out->push(last);
	List acted;
	if (Value a = u->get(ACTED)) a.obj()->each([&](Value m, Value) { acted.push_back(m); });
	while ((double) out->size() < n) {
		Value m = waiting(units, [&](Value x) { return std::find(acted.begin(), acted.end(), x) != acted.end(); }, side);
		if (m) {
			out->push(m);
			acted.push_back(m);
		} else if (!acted.empty()) {
			acted.clear();
			side = Value();
		} else
			break;
	}
	return out;
}

// Start and end of a turn --------------------------------------------------------------
void older(Fighter &m)
{
	if (m.mods) m.mods.obj()->each([&](Value k, Value v) {
		Mod &mod = as<Mod>(v);
		mod.turns = mod.turns.num() - 1;
		if (mod.turns.num() <= 0) m.mods.obj()->set(k, Value());
	});
	if (Status *s = maybe<Status>(m.status)) {
		s->turns = s->turns.num() - 1;
		if (s->turns.num() <= 0) m.status = Value();
	}
}
bool has(Value m, int status) { return F(m).status && as<Status>(F(m).status).id == Value(status); }

const char *able(Value v, const Rng &rng)
{
	Fighter &m = F(v);
	auto suffers = [&](double from, double share) {
		double less = div(add(div(m.level.num(), 25), div(friendship(v), share)), 10);
		return mul(from, add(1, -less)) < rng(99);
	};
	if (m.stunned) {
		m.stunned = Value();
		return "stunned";
	}
	if (has(v, SLEEP)) return "asleep";
	if (has(v, PARALYSIS) && suffers(55, 80)) return "paralysed";
	if (has(v, CONFUSION) && suffers(80, 100)) return "confused";
	if (!m.enemy && friendship(v) < 50 && 70 - friendship(v) >= rng(100) - 1) return "disobeys";
	return nullptr;
}

const char *beginTurn(Value v, const Rng &rng)
{
	Fighter &m = F(v);
	if (m.again) {
		m.again = Value();
		m.ahead = m.ahead.num() - 1;
		return nullptr;
	}
	m.protects = Value();
	older(m);
	const char *why = able(v, rng);
	if (!why && m.among) m.ahead = times(v, m.among, rng) - 1;
	m.among = Value();
	return why;
}

void hurt(Value v, double n)
{
	Fighter &m = B(v);
	if (m.hp.num() <= 0) return;
	m.hp = clamp(m.hp.num() - n, 0, as<Stats>(m.stats).hp.num());
	if (m.hp.num() == 0) m.status = m.stunned = Value();
}

Value endTurn(Value v)
{
	Fighter &m = F(v);
	if (m.hp.num() <= 0 || m.ahead.num(0) > 0 || !has(v, POISON)) return {};
	double n = std::min(9999.0, std::floor(stats(v).hp.num() / 10));
	if (n < 1) return {};
	hurt(v, n);
	return n;
}

// Where a skill can go -------------------------------------------------------------------
Value at(double place) { return record({ { Value(K.place.s), place } }); }
uint32_t coversFrom(Value skill, double place) { return covers(skill, at(place)); }
struct Room {
	int left = 0, right = 0;
};
Room room(Value skill)
{
	if (get(skill, K.all)) return {};
	uint32_t p = coversFrom(skill, 3);
	int lo = 5, hi = 1;
	for (int i = 1; i <= 5; i++)
		if (p >> i & 1) {
			lo = std::min(lo, i);
			hi = std::max(hi, i);
		}
	return { lo - 1, 5 - hi };
}

Value targetAt(Value skill, Value side, double place)
{
	Value head = side.obj()->at(1), target = record({ { Value(K.place.s), place }, { Value(K.enemy.s), head ? F(head).enemy : Value() } });
	List l = reach(side, skill, target);
	if (l.empty() || l[0] == target) return {};
	target.obj()->set(K.over, l[0]);
	for (Value m : items(side))
		if (F(m).place == Value(place) && F(m).hp.num() > 0) return m;
	return target;
}
List aims(Value skill, Value side)
{
	List out;
	Room r = room(skill);
	for (int step : { 0, -1, -2, 1, 2 })
		if (step >= -r.left && step <= r.right)
			if (Value t = targetAt(skill, side, 3 + step)) out.push_back(t);
	return out;
}
Value aimAt(Value skill, Value side, const Rng &rng)
{
	List l = aims(skill, side);
	if (l.empty()) return {};
	return get(skill, K.all) ? l[0] : l[(size_t) rng((double) l.size()) - 1];
}

Value firstEffect(Value skill) { return as<Skill>(skill).effects.obj()->at(1); }

void luaConfused(Call &c) // confused(m, own, foes, rng)
{
	Value m = c[0], weak, power;
	Rng rng { c[3] };
	double place = 0;
	for (Value s : items(F(m).skills)) {
		if (as<Skill>(s).own || !(F(m).sp.num() < 0 || F(m).sp.num() >= cost(m, s))) continue;
		Value target = aimAt(s, enemy(m) ? c[1] : c[2], rng), e = target ? firstEffect(s) : Value(), value = e ? as<Effect>(e).value : Value();
		if (value && (!power || value.num() < power.num())) {
			weak = s;
			power = value;
			place = get(target, K.place).num();
		}
	}
	if (weak)
		if (Value target = targetAt(weak, c[2], place)) c.ret(weak, target);
}

// Skills ------------------------------------------------------------------------------------
bool hits(Value av, Value dv, Skill &skill, const Rng &rng)
{
	Fighter &a = F(av), &d = F(dv);
	if (has(av, CONFUSION)) return rng(100) <= 50;
	double luck = add(single(0.9), mul(single(0.01), rng(20) - 1));
	double by = mul(single(2.2), add(div(friendship(av), 10), -3));
	by = add(skill.acc.num(), add(by, (a.own ? as<Mean>(a.own).hit.num() : 0) + gear(av, HIT)));
	by = add(add(div(a.level.num(), 5), by), div(a.level.num() - d.level.num(), 4));
	double evades = add(d.eva.num(0), mul(single(1.4), add(div(friendship(dv), 10), -3)));
	evades = add(div(d.level.num(), 20), evades);
	return mul(luck, mul(by, add(1, -div(evades, 100)))) > rng(100) - 1;
}
bool critical(Value av, Skill &skill, const Rng &rng)
{
	Fighter &a = F(av);
	double more = 1 + skill.crit.num() + (a.own ? as<Mean>(a.own).crit.num() : 0) + gear(av, CRIT);
	return add(div(a.level.num(), 24), more) > rng(100);
}

double ownDamage(Value av, Value dv, Value sv, double power, const Rng &rng, Value &mark)
{
	Fighter &a = F(av), &d = F(dv);
	double luck = add(single(0.95), mul(single(0.01), rng(10) - 1));
	Value element = as<Skill>(sv).element;
	double against = d.resist && element ? get(d.resist, element).num(500) : 500;
	bool ill = (bool) B(dv).ails;
	if (ill) against += ails::resist(dv, element);
	double atk = add(2 * power, helped(av, K.atk, current(av, K.atk)));
	atk = mul(atk, mul(add(1, div(a.level.num(), 180)), add(2, div(power, 16))));
	atk = mul(add(1, div(add(5, div(a.degree.num(0), 3)), 90)), div(atk, 4));
	atk = mul(against < 500 ? 1.5 : 1, mul(luck, atk));
	double def = helped(dv, K.def, d.shielded || ill ? current(dv, K.def) : stats(dv).def.num() - gear(dv, K.def));
	def = mul(def, add(1, div(d.level.num(), 120)));
	def = mul(add(1, div(add(5, div(d.degree.num(0), 2)), 65)), def);
	def = mul(against > 500 ? single(1.65) : 1, def);
	Value stage = get(L().STAGES, a.stage ? a.stage : Value(3));
	double n = mul(add(atk, -def), single(stage.num(1)));
	n = add(n, div(mul(n, gear(av, DAMAGE)), 100));
	mark = against == 500 ? Value() : Value(against < 500 ? "weak" : "resist");
	return clamp(whole(n), 1, 9999);
}
double damage(Value a, Value d, Value skill, double power, const Rng &rng, Value &mark)
{
	return onDamage ? call(onDamage.f, { a, d, skill, power, rng.f }, &mark).num() : ownDamage(a, d, skill, power, rng, mark);
}

Value shown(int status) { return status == KO ? Value("ko") : Value(status); }
double resistance(Value m, int id)
{
	Value g = F(m).gear;
	if (!g) return 0;
	return std::min(999.0, get(as<Gear>(g).immune, shown(id)) ? 999 : get(as<Gear>(g).statusResist, shown(id)).num(0));
}

void change(Value v, const Key &key, double percent, double turns)
{
	Fighter &m = F(v);
	if (!m.mods) m.mods = record();
	Value mod = get(m.mods, key);
	double now = current(v, key);
	if (!mod) {
		mod = make<Mod>();
		as<Mod>(mod).add = 0;
		as<Mod>(mod).turns = turns + 1;
	}
	as<Mod>(mod).add = as<Mod>(mod).add.num() + add(now, mul(now, div(percent, 100))) - now;
	m.mods.obj()->set(key, mod);
}

bool alone(Value sides)
{
	int n = 0;
	for (Value side : items(sides))
		for (Value m : items(side)) n += F(m).hp.num() > 0;
	return n == 1;
}

struct Struck { // one of the places that a skill reaches
	Value m, who;     // and whose place it is
	double hp;        // before
	Value had;        // the status before
	bool hit;
	double n = 0;     // the damage
	bool back = false; // it struck back
};
using Targets = std::vector<Struck>;

Result &result(Object *r, Value who)
{
	Object *o = make<Result>();
	as<Result>(o).who = who;
	r->push(o);
	return as<Result>(o);
}

void sideEffect(Value a, Effect &e, Skill &skill, Targets &targets, const Rng &rng, Object *r, Value sides)
{
	int type = (int) e.type.num();
	const Key *stat = type == 5 ? &K.atk : type == 6 ? &K.def : type == 8 ? &K.spd : nullptr;
	int status = type == 0x0A ? KO : type == 0x0B ? CONFUSION : type == 0x0C ? POISON : type == 0x0D ? PARALYSIS : type == 0x0E ? SLEEP : -1;
	double value = e.value.num(0);
	Value before;
	for (auto &t : targets) {
		Value who = t.who;
		Fighter &m = F(who);
		bool first = !(who == before);
		before = who;
		if (!first) continue;
		if (stat) {
			if (t.hit && m.hp.num() > 0) {
				change(who, *stat, e.value.num(), skill.turns.num());
				auto &x = result(r, who);
				x.mod = Value(stat->s);
				x.up = e.value.num() > 0;
			}
		} else if (type == 9) {
			if (m.hp.num() > 0) {
				if (!m.mods) m.mods = record();
				Object *mod = make<Mod>();
				as<Mod>(mod).add = e.value;
				as<Mod>(mod).turns = skill.turns.num() + 1;
				m.mods.obj()->set(K.counter, mod);
				auto &x = result(r, who);
				x.mod = Value(K.counter.s);
				x.up = true;
			}
		} else if (status >= 0) {
			bool had = t.had && as<Status>(t.had).id == shown(status);
			double against = resistance(who, status);
			if (had || against >= 999) continue;
			value = std::floor(value * (999 - against) / 999);
			if (rng(1000) <= value && t.hit && m.hp.num() > 0 && !(status == KO && alone(sides))) {
				if (status == KO) hurt(who, m.hp.num());
				else {
					Object *s = make<Status>();
					as<Status>(s).id = status;
					as<Status>(s).turns = skill.turns.num() + 1 + gear(a, K.turns);
					m.status = s;
				}
				auto &x = result(r, who);
				x.status = shown(status);
				x.down = m.hp.num() == 0;
			}
		}
	}
}

void help(Value a, Value ev, Targets &targets, Object *r)
{
	Effect &e = as<Effect>(ev);
	int type = (int) e.type.num();
	for (auto &t : targets) {
		Fighter &m = F(t.who);
		if (m.hp.num() > 0 && type == 0x10) {
			double most = stats(t.who).hp.num(), n = e.percent ? std::floor(most * e.value.num() / 100) : e.value.num();
			n = std::min(most - m.hp.num(), n + std::floor(n * gear(a, K.heal) / 100));
			m.hp = m.hp.num() + n;
			result(r, t.who).heal = n;
		} else if (m.hp.num() > 0 && type == 0x11 && m.sp.num() >= 0) {
			double most = stats(t.who).sp.num(), n = std::min(most - m.sp.num(), rules::heal(ev, most));
			m.sp = m.sp.num() + n;
			result(r, t.who).sp = n;
		} else if (m.status && (type == 0x14 || (type == 0x13 && has(t.who, POISON)))) {
			m.status = Value();
			result(r, t.who).cured = true;
		}
	}
}

void revive(Targets &targets, Effect &e, Object *r)
{
	for (auto &t : targets) {
		Fighter &m = F(t.who);
		double first;
		if (m.hp.num() > 0 || !left(t.who, first) || !(F(t.m).place == Value(first))) continue;
		double most = stats(t.who).hp.num(), hp = std::min(most, std::max(1.0, std::floor(most * e.value.num() / 100)));
		m.hp = hp;
		result(r, t.who).revived = true;
		result(r, t.who).heal = hp;
	}
}

double strike(Value a, Value sv, double power, Targets &targets, const Rng &rng, Object *r)
{
	Skill &skill = as<Skill>(sv);
	double sum = 0;
	for (auto &t : targets) {
		Value mark;
		double n = damage(a, t.who, sv, power, rng, mark);
		bool hit = hits(a, t.who, skill, rng), crit = critical(a, skill, rng);
		if (crit) n *= 2;
		if (F(t.who).guarding) n = std::floor(n / 2);
		if (F(a).ails || F(t.who).ails) n = ails::damage(a, t.who, n);
		n = clamp(n, 1, 9999);
		t.hit = hit;
		auto &x = result(r, t.who);
		if (hit) {
			t.n = n;
			sum += n;
			x.damage = n;
			x.crit = crit;
			x.mark = mark;
		} else
			x.miss = true;
	}
	return sum;
}

double returned(Targets &targets, const Rng &rng)
{
	double sum = 0;
	for (auto &t : targets) {
		Fighter &who = F(t.who);
		if (t.hit && t.hp >= t.n && who.mods && get(who.mods, K.counter) && rng(100) <= 50) {
			sum += t.n;
			t.back = true;
		}
	}
	return sum > 0 ? clamp(whole(mul(single(0.55), sum)), 1, 9999) : 0;
}

void stagger(Targets &targets, Skill &skill, const Rng &rng, Object *r)
{
	if (skill.stagger.num(0) <= 0) return;
	for (auto &t : targets) {
		if (!t.hit) continue;
		Fighter &who = F(t.who);
		double against = resistance(t.who, STAGGER), chance = against > 99 ? 0 : std::floor(skill.stagger.num() * (100 - against) / 100);
		if (rng(100) <= chance && !who.stunned && who.hp.num() > 0) {
			who.stunned = true;
			result(r, t.who).status = STAGGER;
		}
	}
}

Value throwOut(Value a, Targets &targets, Skill &skill, Value side, const Rng &rng, Object *r)
{
	if (!F(a).enemy || skill.throws.num(0) <= 0 || !side || !get(side, K.reserve)) return {};
	int standing = 0;
	for (Value m : items(side)) {
		double hp = F(m).hp.num();
		for (auto &t : targets)
			if (t.who == m) hp = t.hp;
		standing += hp > 0;
	}
	if (standing < 2) return {};
	Value out;
	for (auto &t : targets)
		if (t.hit && !t.back && rng(100) <= skill.throws.num() && !out) out = t.m;
	if (out) result(r, out).thrown = true;
	return out;
}

Object *use(Value a, Value sv, Value on, const Rng &rng, Value side, Value sides)
{
	Object *r = list();
	Skill &skill = as<Skill>(sv);
	Value out;
	a = body(a);
	Fighter &me = F(a);
	if (me.sp && me.sp.num() >= 0) me.sp = std::max(0.0, me.sp.num() - cost(a, sv));
	Targets targets;
	for (Value m : items(on)) targets.push_back({ m, body(m), B(m).hp.num(), B(m).status, true });
	size_t from = 1;
	bool attack = skill.kind == Value(0);
	if (Value hit = attack ? effect(sv, 1) : Value()) {
		double sum = strike(a, sv, as<Effect>(hit).value.num(), targets, rng, r);
		for (size_t i = 0; i < targets.size(); i++) {
			auto &t = targets[i];
			if (!t.hit) continue;
			hurt(t.who, t.n);
			as<Result>(r->at(i + 1)).down = F(t.who).hp.num() == 0;
			if (has(t.who, SLEEP)) F(t.who).status = Value();
		}
		Value hp = effect(sv, 2), sp = effect(sv, 3);
		from = 2;
		if (hp || sp) {
			from = 3;
			if (sum > 0) {
				double half = std::floor(clamp(sum, 2, 9999) / 2);
				if (hp) {
					half = std::min(half, stats(a).hp.num() - me.hp.num());
					me.hp = me.hp.num() + half;
					result(r, a).heal = half;
				} else if (me.sp.num() >= 0)
					me.sp = std::min(stats(a).sp.num(), me.sp.num() + half);
			}
		} else {
			double back = returned(targets, rng);
			stagger(targets, skill, rng, r);
			out = throwOut(a, targets, skill, side, rng, r);
			if (back > 0) {
				hurt(a, back);
				auto &x = result(r, a);
				x.damage = back;
				x.down = me.hp.num() == 0;
			}
		}
	}
	if (out) targets.erase(std::remove_if(targets.begin(), targets.end(), [&](Struck &t) { return t.m == out; }), targets.end());
	Object *effects = skill.effects.obj();
	for (size_t i = from; i <= effects->size(); i++) {
		Value ev = effects->at(i), after = effects->at(i + 1);
		Effect &e = as<Effect>(ev);
		if (e.type == Value(0x12)) {
			revive(targets, as<Effect>(after ? after : ev), r);
			break;
		}
		if (skill.kind == Value(2)) help(a, ev, targets, r);
		else sideEffect(a, e, skill, targets, rng, r, sides);
	}
	return r;
}

// Running and enemies ---------------------------------------------------------------------------
bool canRun(Value m, const Rng &rng, Value party, Value reserve)
{
	double n = L().RUN.num() + sumOf(m, RUN);
	for (Value l : { party ? party : Value(list({ m })), reserve })
		for (Value o : items(l))
			if (F(o).hp.num() > 0) n += gear(o, RUN) - sumOf(o, RUN);
	return n > rng(100) - 1;
}

void luaChoose(Call &c) // choose(a, own, foes, basic, rng)
{
	Fighter &a = F(c[0]);
	Rng rng { c[4] };
	for (int t = 0; t < 51; t++) {
		double n = rng(100);
		Value pick;
		for (Value s : items(a.skills)) {
			n -= a.weights ? get(a.weights, as<Skill>(s).id).num(0) : 0;
			if (n <= 0) {
				pick = s;
				break;
			}
		}
		Value target = pick ? aimAt(pick, as<Skill>(pick).own ? c[1] : c[2], rng) : Value();
		if (target) return c.ret(pick, target);
	}
	c.ret(c[3], aimAt(c[3], c[2], rng));
}

// "Auto" -------------------------------------------------------------------------------------------
int covered(Value skill, Value side, double place)
{
	int n = 0;
	uint32_t p = coversFrom(skill, place);
	for (Value m : items(side))
		for (double i = left(m), end = left(m) + wide(m) - 1; i <= end; i++) n += F(m).hp.num() > 0 && i >= 1 && i <= 5 && p >> (int) i & 1;
	return n;
}
bool onePlace(Value skill)
{
	Value t = as<Skill>(skill).targets;
	return t == Value(0) || t == Value(4);
}

Value most(Value skill, Value side, Value must)
{
	Room r = room(skill);
	auto includes = [&](double place) {
		if (!must) return true;
		double p = F(must).place.num();
		return p >= 1 && p <= 5 && (bool) (coversFrom(skill, place) >> (int) p & 1);
	};
	if (!includes(3)) return targetAt(skill, side, 3);
	double at = 3;
	int best = must ? 0 : covered(skill, side, 3);
	auto look = [&](double place) {
		int n = covered(skill, side, place);
		if (n > best && includes(place)) {
			at = place;
			best = n;
		}
	};
	for (int step = 1; step <= r.left; step++) look(3 - step);
	for (int step = must ? -r.left : 1; step <= r.right; step++) look(3 + step);
	return targetAt(skill, side, at);
}

bool rescue(Value a, Value party, Value &skill, Value &target)
{
	auto lastOf = [&](int type) {
		Value found;
		for (Value s : items(F(a).skills)) {
			Value e = as<Skill>(s).own ? firstEffect(s) : Value();
			if (e && as<Effect>(e).type == Value(type) && F(a).sp.num() >= cost(a, s)) found = s;
		}
		return found;
	};
	Value heals = lastOf(0x10), revives = lastOf(0x12), worst, down;
	double share = 100;
	for (Value m : items(party)) {
		double hp = F(m).hp.num(), full = stats(m).hp.num(), now = std::floor(100 * hp / full);
		if (hp > 0 && hp < std::floor(full / 3) && now < share) {
			worst = m;
			share = now;
		}
	}
	if (heals && worst) {
		skill = heals;
		target = onePlace(heals) ? worst : most(heals, party, worst);
		return true;
	}
	for (Value m : items(party))
		if (F(m).hp.num() <= 0 && (!down || stats(m).hp.num() > stats(down).hp.num())) down = m;
	if (!revives || !down) return false;
	skill = revives;
	target = onePlace(revives) ? down : most(revives, party, down);
	return true;
}

void luaAuto(Call &c) // auto(a, party, foes)
{
	Value a = c[0], foes = c[2], pick, target;
	bool best = friendship(a) >= 100, strong = false;
	if (best && rescue(a, c[1], pick, target)) return c.ret(pick, target);
	double places = 0, value = 0;
	for (Value m : items(foes)) {
		if (F(m).hp.num() > 0) places += wide(m);
		strong = strong || stats(m).hp.num() > std::floor(stats(a).hp.num() / 2);
	}
	pick = Value();
	for (Value s : items(F(a).skills)) {
		double price = cost(a, s);
		if (as<Skill>(s).own || F(a).sp.num() < price || aims(s, foes).empty()) continue;
		double n = -price;
		if (best && places >= 3) n = __builtin_popcount(coversFrom(s, 3));
		else if (best && strong) {
			Value e = firstEffect(s);
			n = e ? as<Effect>(e).value.num(0) : 0;
		}
		if (!pick || n > value) {
			pick = s;
			value = n;
		}
	}
	if (!pick) return c.ret(Value());
	if (!onePlace(pick)) return c.ret(pick, most(pick, foes, Value()));
	Value first;
	for (int place = 0; place <= 4; place++)
		for (Value m : items(foes)) {
			double hp = F(m).hp.num();
			if (hp > 0 && place + 1 >= left(m) && place + 1 < left(m) + wide(m) && hp < first.num(999999)) first = place;
		}
	c.ret(pick, first ? targetAt(pick, foes, first.num() + 1) : first);
}

Register part { { "src.lecombat",
	{ { "hits", [](Call &c) { c.ret(1); } }, { "support", [](Call &c) { support(c[0]); } },
		{ "move",
			[](Call &c) {
				bool moved = combat::move(c[0], c[1], c[2].num());
				if (moved) support(c[0]);
				c.ret(moved);
			} },
		{ "prepare", [](Call &c) { prepare(c[0], c[1]); } }, { "begin", [](Call &c) { begin(c[0], c[1]); } },
		{ "replace", [](Call &c) { replace(c[0], c[1], c[2], c[3]); } }, { "reward", [](Call &c) { c.ret(reward(c[0], c[1], c[2].num())); } },
		{ "clear", [](Call &c) { clearAll(c[0]); } }, { "steps", [](Call &c) { support(c[0]); } },
		{ "surprise", [](Call &c) { c.obj(0)->set(FIRST, c[1]); } }, { "next", [](Call &c) { c.ret(next(c[0])); } },
		{ "preview", [](Call &c) { c.ret(preview(c[0], c[1].num(), (bool) c[2])); } },
		{ "beginTurn",
			[](Call &c) {
				const char *why = beginTurn(c[0], Rng { c[1] });
				c.ret(why ? Value(why) : Value());
			} },
		{ "endTurn", [](Call &c) { c.ret(endTurn(c[0])); } }, { "confused", luaConfused },
		{ "damage",
			[](Call &c) {
				Value mark;
				double n = ownDamage(c[0], c[1], c[2], c[3].num(), Rng { c[4] }, mark);
				c.ret(n, mark);
			} },
		{ "use", [](Call &c) { c.ret(use(c[0], c[1], c[2], Rng { c[3] }, c[4], c[6])); } },
		{ "cost",
			[](Call &c) {
				double sp = get(c[1], K.sp).num(0);
				c.ret(std::max(0.0, sp - std::floor(sp * gear(c[0], K.cost) / 100)));
			} },
		{ "canRun", [](Call &c) { c.ret(canRun(c[0], Rng { c[2] }, c[3], c[4])); } },
		{ "fleesNow",
			[](Call &c) {
				Fighter &m = F(c[0]);
				Rng rng { c[1] };
				double flees = m.flees.num(0);
				c.ret(flees > 0 && m.hp.num() <= std::floor(stats(c[0]).hp.num() * flees / 100) && rng(99) <= 50);
			} },
		{ "targetAt", [](Call &c) { c.ret(targetAt(c[0], c[1], c[2].num())); } }, { "aimAt", [](Call &c) { c.ret(aimAt(c[0], c[1], Rng { c[2] })); } },
		{ "choose", luaChoose }, { "auto", luaAuto } },
	{ &onDamage, &onCost, &onLends }, law, "src.combat" } };
} // namespace
} // namespace dgms::lecombat
