// src/combat.lua: turn order, skills and their effects, status, wild choices
#include "rules.h"
#include <algorithm>
#include <array>

namespace dgms::combat {
namespace {

Hook onLends { "lends", {} };
Value ownLends(Value content, Value m);

using List = std::vector<Value>;

const Key CLOCKS("clocks"), AHEAD("ahead"), WAITING("waiting"), EGG("egg"), REF("ref"), STATUS_RESIST("statusResist"), IMMUNE("immune"), SKILL("skill"),
	TARGET("target"), PICKED("picked"), WHO("who"), LAST_PLACE("place"), CHANGES("changes"), FIRST("first");
Key RESIST_ONE[9] = { Key("resist0"), Key("resist1"), Key("resist2"), Key("resist3"), Key("resist4"), Key("resist5"), Key("resist6"), Key("resist7"),
	Key("resist8") };

int statusOf(int type)
{
	switch (type) {
	case 0x0A: return KO;
	case 0x0B: return CONFUSION;
	case 0x0C: return POISON;
	case 0x0D: return PARALYSIS;
	case 0x0E: return SLEEP;
	}
	return -1;
}
Value shown(int status) { return status == KO ? Value("ko") : Value(status); }
const Key *statOf(int type)
{
	switch (type) {
	case 5: return &K.atk;
	case 6: return &K.def;
	case 7: return &K.spirit;
	case 8: return &K.spd;
	}
	return nullptr;
}

double hpOf(Value m) { return F(body(m)).hp.num(); }
bool chance(double percent, const Rng &rng, double of = 100) { return percent > rng(of) - 1; }
bool sameSide(Value a, Value b) { return (bool) F(a).enemy == (bool) F(b).enemy; }
double place(Value m) { return m.isObject() && m.obj()->shape == &Fighter::shape() ? F(m).place.num() : get(m, K.place).num(); }
Value nth(const List &l, double i) { return i >= 1 && i <= (double) l.size() ? l[(size_t) i - 1] : Value(); }

List all(Value v)
{
	List out;
	for (Value x : items(v)) out.push_back(x);
	return out;
}
template <class F> void parts(Value m, F f) // of a large boss, from the left to the right
{
	if (Value p = dgms::F(m).parts) p.obj()->each([&](Value place, Value part) { f(place, part); });
}

Object *result(Object *r, Value who)
{
	Object *o = make<Result>();
	as<Result>(o).who = who;
	r->push(o);
	return o;
}

// Turn order --------------------------------------------------------------------
struct Clocks {
	List list;
	size_t ahead = 0, waiting = 0;
	bool waits(size_t i) const { return i >= ahead && i < ahead + waiting; } // from 0
};
Clocks clocks(Value units)
{
	Clocks c;
	for (Value m : items(units))
		if (!F(m).enemy) c.list.push_back(m);
	c.ahead = c.list.size();
	for (Value m : items(get(units, K.reserve)))
		if (!F(m).egg) c.list.push_back(m);
	c.waiting = c.list.size() - c.ahead;
	for (Value m : items(units))
		if (F(m).enemy) c.list.push_back(m);
	return c;
}
// what the last C.steps found, as others look at units.clocks
void keep(Value units, const Clocks &c)
{
	Object *u = units.obj();
	Value l = u->get(CLOCKS);
	if (!l) u->set(CLOCKS, l = list());
	l.obj()->list() = c.list;
	u->set(AHEAD, c.ahead);
	u->set(WAITING, c.waiting);
}
Clocks kept(Value units)
{
	Object *u = units.obj();
	Value l = u->get(CLOCKS);
	if (!l) {
		Clocks c = clocks(units);
		keep(units, c);
		return c;
	}
	return { all(l), (size_t) u->get(AHEAD).num(0), (size_t) u->get(WAITING).num(0) };
}

void steps(Value units)
{
	support(units);
	Clocks c = clocks(units);
	keep(units, c);
	double lo = INFINITY, hi = 0;
	List speeds;
	for (Value m : c.list) {
		double s = std::max(1.0, rules::stat(m, K.spd));
		speeds.push_back(s);
		lo = std::min(lo, s);
		hi = std::max(hi, s);
	}
	for (size_t i = 0; i < c.list.size(); i++) {
		double s = speeds[i].num();
		if (hi > 5 * lo) s = lo + std::floor((s - lo) * std::floor(4000 * lo / (hi - lo)) / 1000);
		Fighter &m = F(c.list[i]);
		m.step = std::floor(200000 / std::max(1.0, s));
		if (!m.clock) m.clock = m.step;
	}
}

struct Turn { // what the order is reckoned with
	double clock, step, hp;
	bool enemy, late;
};
int first(const std::vector<Turn> &t)
{
	int best = -1;
	for (int i = 0; i < (int) t.size(); i++)
		if (!(t[(size_t) i].enemy && t[(size_t) i].hp <= 0) && (best < 0 || t[(size_t) i].clock < t[(size_t) best].clock)) best = i;
	return best;
}
void pay(std::vector<Turn> &t, int at)
{
	Turn &m = t[(size_t) at];
	if (m.late)
		for (auto &o : t)
			if (&o != &m && o.clock == m.clock) o.clock++;
	m.clock += m.step;
}
std::vector<Turn> turns(const Clocks &c)
{
	std::vector<Turn> t;
	for (Value v : c.list) {
		Fighter &m = F(v);
		t.push_back({ m.clock.num(0), m.step.num(1), hpOf(v), (bool) m.enemy, (bool) m.statusStays });
	}
	return t;
}

Value next(Value units)
{
	steps(units);
	Clocks c = kept(units);
	auto t = turns(c);
	Value who;
	for (int i = 0; i < 1000; i++) {
		int at = first(t);
		if (at < 0) break;
		pay(t, at);
		if (t[(size_t) at].hp > 0 && !c.waits((size_t) at)) {
			who = c.list[(size_t) at];
			break;
		}
	}
	for (size_t i = 0; i < t.size(); i++) F(c.list[i]).clock = t[i].clock;
	return who;
}

Object *preview(Value units, double n)
{
	Object *out = list();
	Clocks c = kept(units);
	auto t = turns(c);
	for (int i = 0; i < 100; i++) {
		int at = first(t);
		if (at < 0 || (double) out->size() == n) break;
		pay(t, at);
		if (t[(size_t) at].hp > 0 && !c.waits((size_t) at)) out->push(body(c.list[(size_t) at]));
	}
	return out;
}

void replace(Value units, Value old, Value fresh)
{
	auto &l = units.obj()->list();
	for (Value &m : l)
		if (m == old) m = fresh;
	F(old).support = Value();
	F(old).guarding = false;
	F(old).protects = Value();
	steps(units);
	guards(units);
}

// Start and end of a turn --------------------------------------------------------
const char *beginTurn(Value v, const Rng &rng, bool tooStrong)
{
	Fighter &m = F(v);
	m.protects = Value();
	auto count = [](Value o) {
		if (!F(o).mods) return;
		Object *mods = F(o).mods.obj();
		mods->each([&](Value k, Value x) {
			Mod &mod = as<Mod>(x);
			if (!mod.turns) return; // stays, see setMod
			if (mod.turns.num() <= 0) mods->set(k, Value());
			else mod.turns = mod.turns.num() - 1;
		});
	};
	if (!m.main) {
		count(v);
		parts(v, [&](Value, Value part) { count(part); });
	}
	Status *s = maybe<Status>(m.status);
	if (s) {
		if (s->turns.num() <= 0) {
			m.status = Value();
			s = nullptr;
		} else
			s->turns = s->turns.num() - 1;
	}
	double loyalty = m.enemy ? rules::numbers().wildLoyalty.num() : m.loyalty.num(rules::numbers().loyalty.num());
	Value id = s ? s->id : Value();
	if (id == Value(SLEEP)) return "asleep";
	if (id == Value(CONFUSION) && !chance(loyalty - 25, rng, 101)) return "confused";
	if (id == Value(PARALYSIS) && !chance(loyalty - 50, rng, 101)) return "paralysed";
	if ((!m.enemy && loyalty < 33 && rng(4) == 1) || (tooStrong && rng(3) == 1)) return "disobeys";
	return nullptr;
}

void hurt(Value v, double n)
{
	Fighter &m = F(body(v));
	m.hp = clamp(m.hp.num() - n, 0, as<Stats>(m.stats).hp.num());
	if (m.hp.num() == 0) {
		m.status = Value();
		if (!m.enemy) m.loyalty = std::max(0.0, m.loyalty.num(rules::numbers().loyalty.num()) - 5);
	}
}

Value endTurn(Value v)
{
	Fighter &m = F(v);
	if (m.hp.num() <= 0 || !(m.status && as<Status>(m.status).id == Value(POISON))) return {};
	double n = std::max(1.0, std::floor(as<Stats>(m.stats).hp.num() / 10));
	hurt(v, n);
	return n;
}

bool change(Value v, Value changes, Value battle, const Rng &rng)
{
	Fighter &m = F(v);
	if (!m.enemy || !changes) return false;
	Value own = get(changes, F(body(v)).id);
	double at = get(battle, CHANGES).num(0);
	Value step = own ? get(own, Value(at + 1)) : Value();
	if (!step) return false;
	Stats &stats = as<Stats>(m.stats);
	double hp = m.main ? -1 : m.hp.num(), full = m.main ? 0 : stats.hp.num();
	if (hp >= std::floor(full * get(step, Value(1)).num() / 100)) return false;
	battle.obj()->set(CHANGES, at + 1);
	for (Value what : items(get(step, Value(2)))) {
		if (what == Value(K.resist.s)) {
			double r[8];
			for (int e = 0; e < 8; e++) r[e] = m.resist ? get(m.resist, Value(e + 1)).num(500) : 500;
			for (int i = 0; i < 16; i++) {
				auto a = (size_t) rng(8) - 1;
				auto b = (size_t) rng(8) - 1;
				std::swap(r[a], r[b]);
			}
			Object *o = list();
			for (double x : r) o->push(x);
			m.resist = o;
		} else {
			double was = get(m.stats, what).num();
			m.stats.obj()->set(what, was + std::floor(was / 10));
		}
	}
	return true;
}

void begin(Value content, Value units)
{
	clear(units);
	if (Value r = get(units, K.reserve)) clear(r);
	Clocks c = clocks(units);
	for (Value v : c.list) {
		F(v).lends = lends(content, v);
		F(v).statusStays = get(get(content, K.game), K.statusStays);
	}
	steps(units);
}

void surprise(Value units, bool enemies)
{
	const double GAP = 10; // between two clocks, see `pay`
	List l;
	double limit = INFINITY;
	for (Value m : items(units))
		if (hpOf(m) > 0) {
			if ((bool) F(m).enemy == enemies) l.push_back(m);
			else limit = std::min(limit, F(m).clock.num());
		}
	std::stable_sort(l.begin(), l.end(), [](Value a, Value b) { return F(a).clock.num() < F(b).clock.num(); });
	for (size_t i = l.size(); i-- > 0;) {
		Fighter &m = F(l[i]);
		m.clock = std::min(m.clock.num(), limit - GAP);
		limit = m.clock.num();
	}
}

// Skills ----------------------------------------------------------------------------
double maskOf(Value skill)
{
	double n = get(skill, K.targets).num();
	return n == 0 ? 4 : n;
}

List aims(Value side, double *from = nullptr)
{
	List out;
	Value head;
	for (Value m : items(side)) {
		if (F(m).hp.num() <= 0) continue;
		if (!head) head = m;
		out.push_back(m);
		parts(m, [&](Value, Value part) { out.push_back(part); });
	}
	std::stable_sort(out.begin(), out.end(), [](Value a, Value b) { return place(a) < place(b); });
	if (from) {
		*from = 1;
		for (size_t i = 0; i < out.size(); i++)
			if (out[i] == head) *from = (double) i + 1;
	}
	return out;
}

struct Window { // a skill for several places, put so that all of them are on the field
	double at;
	uint32_t places; // bits 1 to 5
	bool has(Value m) const
	{
		Value p = F(m).place;
		return p.isNumber() && p.num() >= 1 && p.num() <= 5 && places >> (int) p.num() & 1;
	}
};
uint32_t coversAt(Value skill, double at)
{
	double mask = maskOf(skill);
	uint32_t out = 0;
	for (int b = 0; b < 5; b++) {
		double p = at + 2 - b;
		if (bit(mask, b) && p >= 1 && p <= 5) out |= 1u << (int) p;
	}
	return out;
}
std::vector<Window> windows(Value skill, int *many = nullptr)
{
	Value t = get(skill, K.targets);
	double mask = t.num(0) == 0 ? 4 : t.num();
	int bits = 0;
	for (int b = 0; b < 5; b++) bits += bit(mask, b);
	bool fixed = get(skill, K.all) && !get(skill, K.itself);
	std::vector<Window> out;
	for (int at = -1; at <= 7; at++) {
		uint32_t p = coversAt(skill, fixed ? 3 : at);
		if (__builtin_popcount(p) == bits) out.push_back({ (double) at, p });
	}
	if (many) *many = bits;
	return out;
}
Object *asTable(uint32_t places)
{
	Object *o = record();
	for (int p = 1; p <= 5; p++)
		if (places >> p & 1) o->set(Value(p), true);
	return o;
}

Object *at(double place) { return record({ { Value(K.place.s), place } }); }

void luaPlaces(Call &c) // places(side, skill, down)
{
	Value side = c[0], skill = c[1];
	bool own = (bool) get(skill, K.own);
	List there = c[2] ? all(side) : aims(side);
	struct Spot {
		double at, n;
		Value target;
	};
	std::vector<Spot> spots;
	auto add = [&](double at, uint32_t places) {
		double n = 0;
		Value unit, over;
		for (Value m : there) {
			double p = place(m);
			if (p == at) unit = m;
			if (p >= 1 && p <= 5 && places >> (int) p & 1) {
				if (!over || std::abs(p - at) < std::abs(place(over) - at)) over = m;
				if (own || !F(m).main) n++;
			}
		}
		if (!over) return;
		if (!unit) unit = record({ { Value(K.place.s), at }, { Value(K.enemy.s), F(side.obj()->at(1)).enemy }, { Value(K.over.s), over } });
		spots.push_back({ at, n, unit });
	};
	if (get(skill, K.all)) add(3, covers(skill, Value()));
	else
		for (auto &w : windows(skill)) add(w.at, w.places);
	Object *out = list();
	double from = 1, best = 0, rank = 0;
	for (size_t i = 0; i < spots.size(); i++) {
		out->push(spots[i].target);
		double d = spots[i].at - 3, r = own ? (d == 0 ? -9 : d) : d < 0 ? -2 * d - 1 : 2 * d;
		if (i == 0 || spots[i].n > best || (spots[i].n == best && r < rank)) {
			best = spots[i].n;
			rank = r;
			from = (double) i + 1;
		}
	}
	c.ret(out, from);
}

void luaAimOn(Call &c) // aimOn(targets, what, m)
{
	double near = INFINITY, i = 0, p = place(c[2]);
	Value best;
	for (Value t : items(c[0])) {
		i++;
		double d = std::abs(place(t) - p);
		bool on = c[1] ? covers(c[1], t) >> (int) p & 1 : d == 0;
		if (on && d < near) {
			best = i;
			near = d;
		}
	}
	c.ret(best);
}

double guarded(Value m, int id, double value) { return value - (F(m).gear ? get(as<Gear>(F(m).gear).statusResist, shown(id)).num(0) : 0); }
bool immune(Value m, int id)
{
	Value g = F(m).gear, i = g ? as<Gear>(g).immune : Value();
	return i && get(i, shown(id));
}
bool refuses(Value v, int id)
{
	Fighter &m = F(v);
	return m.statusStays && m.status && !m.main && !(as<Status>(m.status).id == Value(id)) && (id == CONFUSION || id == PARALYSIS || id == SLEEP);
}

void setStatus(Value v, int id, Value turns)
{
	if (id == KO) return hurt(v, F(body(v)).hp.num());
	if (immune(v, id)) return;
	bool stays = refuses(v, id);
	Fighter &m = F(body(v));
	if (m.status && !(m.waking && id == SLEEP) && (as<Status>(m.status).id == Value(id) || stays)) return;
	Object *s = make<Status>();
	as<Status>(s).id = id;
	as<Status>(s).turns = turns;
	m.status = s;
	if (id == STAGGER) m.clock = m.clock.num(0) + m.step.num(0);
}

int resistedBy(Value key) // the element of "resist1" to "resist8", or 0
{
	for (int e = 0; e < 9; e++)
		if (Value(RESIST_ONE[e].s) == key) return e;
	std::string_view s = key.isString() ? key.str()->view() : "";
	return s.size() == 7 && s.substr(0, 6) == "resist" && s[6] == '9' ? 9 : -1;
}

void setMod(Value v, Value key, Value add, Value turns, bool stays, Value of)
{
	v = body(v);
	auto set = [&](Value o) {
		Fighter &m = F(o);
		if (!m.mods) m.mods = record();
		Object *mods = m.mods.obj();
		mods->each([&](Value k, Value x) {
			if (!(k == key)) as<Mod>(x).turns = Value();
		});
		mods->set(K.counter, Value());
		if (stays) return;
		Value whole = mods->get(K.resist);
		int one = resistedBy(key);
		if (key == Value(K.resist.s))
			mods->each([&](Value k, Value) {
				int e = resistedBy(k);
				if (e >= 0 && (!of || get(of, Value(e)))) mods->set(k, Value());
			});
		else if (one >= 0 && whole) {
			Object *rest = record(), *o = make<Mod>();
			Mod &old = as<Mod>(whole), &m = as<Mod>(o);
			for (int e = 1; e <= 8; e++)
				if (e != one && (!old.of || get(old.of, Value(e)))) rest->set(Value(e), true);
			m.add = old.add;
			m.turns = old.turns;
			m.of = rest;
			mods->set(K.resist, o);
		}
		Object *x = make<Mod>();
		as<Mod>(x).add = add;
		as<Mod>(x).turns = turns;
		as<Mod>(x).of = of;
		mods->set(key, x);
	};
	set(v);
	parts(v, [&](Value, Value part) { set(part); });
}

// Is this mistake of the original put right here? fixes = { [id] = false } where it is not
bool right(Value fixes, const char *id)
{
	if (!fixes) return true;
	Value v = get(fixes, Value(id));
	return !(v.isBool() && !v);
}

void sideEffects(Value a, Value m, Value sv, const Rng &rng, Object *r, Value fixes)
{
	static const Key VOID("void");
	Skill &skill = as<Skill>(sv);
	Value more = F(a).gear ? as<Gear>(F(a).gear).turns : Value();
	Value turns = skill.turns ? Value(skill.turns.num() + more.num(0)) : Value();
	auto power = [](Value x) { return 5 * F(x).level.num() + rules::stat(x, K.spirit); };
	bool attack = skill.kind == Value(0), changed = false, late = (bool) F(a).affinity;
	int drew = 0;
	struct {
		Value key, add = 0, turns = 0;
		bool stays = false;
	} change;
	auto works = [&](double guard, bool never, double all) {
		double n = never ? 0 : whole(all * power(a) / std::max(1.0, power(m) + guard));
		return chance(skill.own ? 100 : n, rng);
	};
	for (Value ev : items(skill.effects)) {
		Effect &e = as<Effect>(ev);
		Value who = body(m);
		if (F(who).hp.num() <= 0) return;
		if (e.idle) continue; // the program passes over it
		int type = (int) e.type.num();
		const Key *stat = statOf(type);
		if (stat || type == 0x0F || type == 9) {
			drew++;
			const Key &kind = stat ? *stat : type == 9 ? K.counter : K.resist;
			if (e.element) {
				char name[48];
				snprintf(name, sizeof name, "%s%.14g", kind.s->s, e.element.num());
				change.key = Value(name);
			} else
				change.key = Value(kind.s);
			changed = true;
			change.stays = false;
			if (works(0, false, late ? 101 : 100) || attack) {
				change.add = stat && e.percent ? Value(whole(get(F(m).stats, *stat).num() * e.value.num() / 100)) : e.value;
				change.turns = skill.turns;
				change.stays = (bool) ev.obj()->get(VOID);
				auto &x = as<Result>(result(r, who));
				x.mod = Value(kind.s);
				x.up = e.value.num() > 0;
			} else
				as<Result>(result(r, who)).miss = true;
		} else if (int status = statusOf(type); status >= 0) {
			drew++;
			double value = e.value.num(), guard = value - guarded(m, status, value);
			bool never = immune(m, status) || refuses(m, status);
			if (attack ? chance(never ? 0 : value - guard, rng, 1000) : works(guard, never, 100) && chance(value, rng, 1000)) {
				if (attack && type == 0x0A && !right(fixes, "ko")) {
					Object *s = make<Status>();
					as<Status>(s).id = FAINT;
					as<Status>(s).turns = turns;
					F(who).status = s;
				} else {
					setStatus(m, status, turns);
					auto &x = as<Result>(result(r, who));
					x.status = shown(status);
					x.down = F(who).hp.num() == 0;
				}
			} else if (!attack)
				as<Result>(result(r, who)).miss = true;
		}
	}
	if (attack && drew == 0 && hpOf(m) > 0) rng(1000);
	if (changed) {
		Value of;
		if (change.key == Value(K.resist.s) && late && !right(fixes, "resist")) {
			of = record();
			for (int e = 2; e <= 5; e++) of.obj()->set(Value(e), true); // Dark, Fire, Earth, Wind
		}
		setMod(m, change.key, change.add, change.turns, change.stays, of);
	}
}

double healed(Value a, double n)
{
	Value g = F(a).gear;
	return std::min(9999.0, n + rules::share(g, Value(K.heal.s), n, g ? as<Gear>(g).heal : Value()));
}
double disk(Value a, Value skill, double n)
{
	Value g = F(a).gear, d = g ? as<Gear>(g).disk : Value();
	return as<Skill>(skill).disk && d ? std::min(9999.0, n + rules::share(g, Value(K.disk.s), n, d)) : n;
}

void help(Value a, Value t, Value sv, const Rng &rng, Object *r, Value fixes)
{
	Skill &skill = as<Skill>(sv);
	Value v = body(t);
	Fighter &m = F(v);
	Stats &stats = as<Stats>(m.stats);
	bool part = (bool) F(t).main, revived = false;
	for (Value ev : items(skill.effects)) {
		Effect &e = as<Effect>(ev);
		int type = (int) e.type.num();
		if (type == 0x12) {
			if (m.hp.num() <= 0) {
				revived = true;
				as<Result>(result(r, v)).revived = true;
			}
		} else if (type == 0x10 && (m.hp.num() > 0 || revived)) {
			double n = e.percent ? (double) (int16_t) (int64_t) whole((part ? -1 : stats.hp.num()) * e.value.num() / 100) : e.value.num();
			n = std::min(stats.hp.num() - m.hp.num(), disk(a, sv, healed(a, n)));
			m.hp = m.hp.num() + n;
			as<Result>(result(r, v)).heal = n;
		} else if (type == 0x11 && m.hp.num() > 0 && m.sp.num() >= 0) {
			double n = std::min(stats.sp.num() - m.sp.num(), disk(a, sv, healed(a, rules::heal(ev, stats.sp.num()))));
			m.sp = m.sp.num() + n;
			as<Result>(result(r, v)).sp = n;
		} else if ((type == 0x14 || type == 0x13) && m.status && !part) {
			Value id = as<Status>(m.status).id;
			if ((type == 0x14 && !(id == Value(FAINT))) || id == Value(POISON)) {
				m.status = Value();
				as<Result>(result(r, v)).cured = true;
			}
		}
	}
	if (revived) m.hp = std::max(1.0, m.hp.num());
	if (!(skill.kind == Value(2))) sideEffects(a, t, sv, rng, r, fixes);
}

Value strikes(Value skill)
{
	if (Value e = effect(skill, 1)) return e;
	if (!(get(skill, K.kind) == Value(0))) return {};
	Value e = effect(skill, 2);
	return e ? e : effect(skill, 3);
}
double hits(Value skill)
{
	static const Key HITS("hits");
	return strikes(skill) ? std::max(1.0, get(skill, HITS).num(1)) : 1;
}

Value goesOn(Value targets, Value side, double n)
{
	Value picks = get(targets, K.picks);
	size_t many = picks ? picks.obj()->size() : 0;
	for (size_t i = (size_t) (2 * n - 1); i <= many; i++) {
		Value m = picks.obj()->at(i).obj()->at(1);
		if (m && F(body(m)).hp.num(0) > 0) return picks.obj()->at(i);
	}
	for (Value m : items(side))
		if (F(m).hp.num() > 0) {
			Object *o = list({ m });
			o->set(K.one, true);
			return o;
		}
	return targets;
}

Object *after(Value a, Object *r, size_t from, double back)
{
	Object *out = list();
	List seen;
	auto add = [&](Value m, double hp) {
		if (std::find(seen.begin(), seen.end(), m) != seen.end()) return;
		seen.push_back(m);
		out->push(record({ { "who", m }, { "hp", hp }, { "sp", F(m).sp }, { "status", F(m).status } }));
	};
	Value own = body(a);
	double hp = F(own).hp.num();
	add(own, back == 0 ? hp : std::max(1.0, std::min(as<Stats>(F(own).stats).hp.num(), hp + back)));
	for (size_t i = from; i <= r->size(); i++) {
		Value who = as<Result>(r->at(i)).who;
		add(who, F(who).hp.num());
	}
	return out;
}

Object *use(Value av, Value sv, Value targets, const Rng &rng, Value side, Value fixes)
{
	static const Key STRIKES("strikes");
	Object *r = list();
	Fighter &a = F(av);
	Skill &skill = as<Skill>(sv);
	if (a.sp && a.sp.num() >= 0) a.sp = std::max(0.0, a.sp.num() - cost(av, sv));
	Value hit = strikes(sv);
	if (!hit) {
		for (Value t : all(targets)) help(av, t, sv, rng, r, fixes);
		return r;
	}
	Value drains = effect(sv, 2), sips = effect(sv, 3), big = targets.obj()->at(1);
	double back = 0, landed = 0, left = hpOf(av);
	bool late = (bool) a.affinity;
	if (big && F(body(big)).parts) left = hpOf(big);
	Object *strikesList = list();
	r->set(STRIKES, strikesList);
	Value picks = get(targets, K.picks);
	double many = hits(sv);
	for (double n = 1; n <= many; n++) {
		Value on = picks ? get(picks, Value(n)) : Value();
		if (!on) on = targets;
		size_t from = r->size() + 1;
		double got = 0, struck = 0;
		int written = 0;
		auto write = [&] {
			left -= struck;
			written++;
		};
		if (late && get(on, K.one) && F(body(on.obj()->at(1))).hp.num(0) <= 0) on = goesOn(targets, side, n);
		for (Value mv : all(on)) {
			Value whoV = body(mv);
			Fighter &who = F(whoV), &m = F(mv);
			if (late && who.status && as<Status>(who.status).id == Value(FAINT)) {
				as<Status>(who.status).turns = 0;
				continue;
			}
			if (who.hp.num(0) <= 0) continue;
			double dmg;
			bool crit;
			if (!rules::damage(av, mv, sv, as<Effect>(hit).value.num(), rng, landed, dmg, crit)) {
				as<Result>(result(r, whoV)).miss = true;
				write();
				continue;
			}
			dmg = disk(av, sv, dmg);
			if (a.ails || who.ails) dmg = ails::damage(av, mv, dmg);
			double drained = drains ? std::min(m.main ? -1 : who.hp.num(), std::floor(dmg * as<Effect>(drains).value.num() / 100)) : 0;
			double sip = sips ? std::floor(dmg * as<Effect>(sips).value.num() / 100) : 0;
			if (sips && !m.main && m.sp.num() >= 0) sip = std::min(m.sp.num(), sip);
			Value own = m.status;
			got += drained;
			bool last = dmg + got >= who.hp.num();
			landed++;
			double lost = late && written == 0 && left <= 0 ? 0 : dmg;
			hurt(mv, lost);
			{
				auto &x = as<Result>(result(r, whoV));
				x.damage = lost;
				x.crit = crit;
				x.down = who.hp.num() == 0;
			}
			back += drained;
			if (sips && a.sp.num() >= 0) a.sp = std::min(as<Stats>(a.stats).sp.num(), a.sp.num() + sip);
			if (who.hp.num() > 0 && !last) {
				bool wakes = own && as<Status>(own).id == Value(SLEEP);
				if (wakes && who.statusStays) who.waking = true;
				else if (wakes) who.status = Value();
				Value counter = m.mods ? get(m.mods, K.counter) : Value();
				if (counter && chance(50, rng)) {
					double n = std::max(1.0, std::floor(dmg * as<Mod>(counter).add.num() / 100));
					back -= n;
					struck += n;
					auto &x = as<Result>(result(r, body(av)));
					x.damage = n;
					x.down = hpOf(av) + back <= 0;
				}
				size_t before = r->size();
				sideEffects(av, mv, sv, rng, r, fixes);
				who.waking = Value();
				bool faint = who.status && as<Status>(who.status).id == Value(FAINT);
				if (wakes && who.status == own) who.status = Value();
				bool given = false, open = !own;
				for (size_t i = before + 1; i <= r->size(); i++) {
					auto &x = as<Result>(r->at(i));
					if (!x.miss) write();
					given = given || !x.status.nil();
					open = open || (late && wakes && !x.mod.nil());
				}
				if (who.hp.num() > 0 && open && !faint && (!given || (late && m.main))
					&& chance(immune(mv, STAGGER) ? 0 : guarded(mv, STAGGER, skill.stagger.num(0)), rng)) {
					setStatus(mv, STAGGER, 0);
					as<Result>(result(r, whoV)).status = STAGGER;
					write();
				}
			}
			write();
		}
		if (r->size() >= from)
			strikesList->push(record({ { "on", on }, { "from", from }, { "to", r->size() }, { "after", after(av, r, from, back) } }));
	}
	if (back != 0) hurt(av, -back);
	return r;
}

// Running and wild choices ------------------------------------------------------------
bool canRun(Value m, Value enemies, const Rng &rng)
{
	static const Key FASTER("faster"), SLOWER("slower");
	double sum = 0, n = 0;
	for (Value e : items(enemies))
		if (F(e).hp.num() > 0) {
			sum += rules::stat(e, K.spd);
			n++;
		}
	bool faster = rules::stat(m, K.spd) > std::floor(sum / std::max(1.0, n));
	Value g = F(m).gear;
	return chance(get(rules::numbers().run, faster ? FASTER : SLOWER).num() + (g ? as<Gear>(g).run.num(0) : 0), rng, 106);
}

List living(Value l)
{
	List out;
	for (Value m : items(l))
		if (F(m).hp.num() > 0) out.push_back(m);
	return out;
}

template <class T, class V> T extreme(const std::vector<T> &l, V value, const Rng &rng, double sign = 1)
{
	double best = 0;
	std::vector<T> out;
	for (auto &m : l) {
		double v = value(m) * sign;
		if (out.empty() || v > best) {
			best = v;
			out = { m };
		} else if (v == best)
			out.push_back(m);
	}
	if (out.empty()) fail("nobody to choose from");
	return out[(size_t) rng((double) out.size()) - 1];
}
template <class V> Value soFar(const List &l, V value, const Rng &rng, double sign = 1)
{
	double best = 0;
	List out;
	for (Value m : l) {
		double v = value(m) * sign;
		if (out.empty() || v >= best) {
			best = v;
			out.push_back(m);
		}
	}
	return nth(out, rng((double) out.size()));
}
Value anyone(const List &l, const Rng &rng)
{
	double n = rng(98);
	return nth(l, l.size() == 2 ? (n <= 50 ? 1 : 2) : l.size() > 2 ? (n <= 33 ? 1 : n <= 66 ? 2 : 3) : 1);
}

std::vector<Window> widest(const List &side, const std::vector<Window> &l, int &best)
{
	std::vector<Window> out;
	best = 0;
	for (auto &w : l) {
		int n = 0;
		for (Value m : side) n += w.has(m);
		if (n > best) {
			best = n;
			out = { w };
		} else if (n == best)
			out.push_back(w);
	}
	return out;
}

Value around(Value skill, Value m, const Rng &rng)
{
	int bits;
	auto l = windows(skill, &bits);
	Value here = get(m, K.place);
	if (bits < 2 || get(skill, K.all) || !here || l.empty()) return m;
	double p = here.num();
	std::vector<Window> with;
	for (auto &w : l)
		if (p >= 1 && p <= 5 && w.places >> (int) p & 1) with.push_back(w);
	if (with.empty()) return m;
	Window w;
	if (p == 1) w = l.front();
	else if (p == 5) w = l.back();
	else if (bits == 2) w = (int) rng(100) % 2 == 0 ? with.front() : with.back();
	else if (bits == 3) w = l[(size_t) std::min(p - 1, (double) l.size()) - 1];
	else w = (int) get(skill, K.targets).num() % 2 == 1 || (int) rng(100) % 2 == 0 ? l.back() : l.front();
	return w.at == p ? m : Value(at(w.at));
}

Value aim(Value sv, Value side, const Rng &rng, bool late)
{
	Skill &skill = as<Skill>(sv);
	List l = living(side);
	if (skill.all || l.empty()) return nth(l, 1);
	int bits, best;
	auto every = windows(sv, &bits);
	if (bits > 1) {
		auto out = widest(l, every, best);
		if (best > 1) {
			double pick = out.size() == 1 ? 1 : std::min((double) out.size(), rng(skill.own && !late ? best : (double) out.size()));
			return at(out[(size_t) pick - 1].at);
		}
	}
	Value first = skill.effects.obj()->at(1);
	int type = first ? (int) as<Effect>(first).type.num() : -1;
	const Key *stat = statOf(type);
	auto hp = [](Value m) { return F(m).hp.num(); };
	auto level = [](Value m) { return F(m).level.num(); };
	auto now = [&](Value m) {
		Value mod = F(m).mods ? get(F(m).mods, *stat) : Value();
		return get(F(m).stats, *stat).num() + (mod ? as<Mod>(mod).add.num() : 0);
	};
	if (skill.own) {
		if (stat) return extreme(l, now, rng, -1);
		if (type == 9) return extreme(l, hp, rng);
		return nth(l, rng((double) l.size()));
	}
	if (stat && stat != &K.def) return extreme(l, now, rng);
	if (stat == &K.def || type == 0x0C) {
		for (int i = 0; i < 2; i++) {
			if (rng(124) < 81) return soFar(l, level, rng);
			if (rng(124) < 66) return soFar(l, hp, rng, -1);
		}
		return anyone(l, rng);
	}
	return soFar(l, level, rng);
}

Value needing(Value skill, Value own, const Rng &rng)
{
	bool raises = (bool) effect(skill, 0x12);
	Value best;
	double share = 0;
	for (Value v : items(own)) {
		Fighter &m = F(v);
		double hp = m.hp.num(), full = as<Stats>(m.stats).hp.num();
		bool needs = raises && hp <= 0;
		if (!raises && hp > 0)
			for (Value ev : items(as<Skill>(skill).effects)) {
				int type = (int) as<Effect>(ev).type.num();
				needs = needs || (type == 0x10 && hp < full)
					|| (m.status && (type == 0x14 || (type == 0x13 && as<Status>(m.status).id == Value(POISON))));
			}
		if (needs && (!best || hp / full < share)) {
			best = v;
			share = hp / full;
		}
	}
	return best ? around(skill, best, rng) : Value();
}

Value healAt(Value skill, Value m, const Rng &rng)
{
	int bits;
	auto l = windows(skill, &bits);
	double p = place(m);
	if (bits < 2 || bits == 5 || p == 1 || p == 5) return around(skill, m, rng);
	std::vector<Window> with;
	for (auto &w : l)
		if (w.has(m)) with.push_back(w);
	if (with.empty()) return m;
	return at(with[(size_t) (rng(219) < 178 ? (double) with.size() : rng((double) with.size())) - 1].at);
}

// Returns whether it does something; skill and target
bool choose(Value av, Value own, Value foes, Value basic, const Rng &rng, bool heals, Value &skill, Value &target)
{
	Fighter &a = F(av);
	if (a.healSkill && as<Skill>(a.healSkill).kind == Value(2)) {
		Value weak;
		for (Value v : living(own))
			if (F(v).hp.num() <= as<Stats>(F(v).stats).hp.num() / 3 && (!weak || F(v).hp.num() < F(weak).hp.num())) weak = v;
		if (weak && chance(71, rng, 220) && chance(71, rng, 220)) {
			skill = a.healSkill;
			target = healAt(skill, weak, rng);
			return true;
		}
	}
	double total = 0;
	skill = basic;
	List skills = all(a.skills);
	auto weight = [&](size_t i) -> double {
		Value sv = skills[i];
		for (size_t k = 0; k < i; k++)
			if (skills[k] == sv) return 0;
		Skill &s = as<Skill>(sv);
		if (heals && s.kind == Value(2) && !needing(sv, own, rng)) return 0;
		if (s.all) {
			uint32_t covered = covers(sv, Value());
			bool stands = false;
			for (Value m : living(s.own ? own : foes)) stands = stands || covered >> (int) place(m) & 1;
			if (!stands) return 0;
		}
		return a.weights ? get(a.weights, s.id).num(0) : 1;
	};
	for (size_t i = 0; i < skills.size(); i++) total += weight(i);
	if (total > 0) {
		double n = rng(total);
		for (size_t i = 0; i < skills.size(); i++) {
			n -= weight(i);
			if (n <= 0) {
				skill = skills[i];
				break;
			}
		}
	}
	Skill &s = as<Skill>(skill);
	if (s.kind == Value(2)) {
		if (!heals) return false;
		target = needing(skill, own, rng);
		return true;
	}
	Value side = s.own ? own : foes;
	if (!(s.kind == Value(0))) {
		if (s.itself) {
			target = av;
			return true;
		}
		target = aim(skill, side, rng, (bool) a.affinity);
		if (target && get(target, K.hp)) target = around(skill, target, rng);
		return true;
	}
	List l = living(side);
	if (l.empty() || s.all) {
		target = nth(l, 1);
		return true;
	}
	int bits, best;
	auto every = windows(skill, &bits);
	if (bits > 1) {
		auto out = widest(l, every, best);
		if (best > 1 && rng(220) >= 110 && rng(220) >= 110) {
			target = at(extreme(
				out,
				[&](const Window &w) {
					double sum = 0;
					for (Value m : l)
						if (w.has(m)) sum += F(m).level.num();
					return sum;
				},
				rng)
							.at);
			return true;
		}
	}
	Value who = anyone(l, rng);
	target = around(skill, who, rng);
	return true;
}

void luaAgain(Call &c) // again(last, units)
{
	Value last = c[0];
	if (!last || !get(last, SKILL)) return;
	Value who = get(last, WHO), skill = get(last, SKILL);
	if (hpOf(who) <= 0) return;
	Object *side = list();
	bool enemy = (bool) F(who).enemy, own = (bool) get(skill, K.own);
	for (Value m : items(c[1]))
		if (!F(m).enemy == (!enemy == own)) side->push(m);
	Value where = get(last, LAST_PLACE), target = where ? Value(at(where.num())) : get(last, TARGET), picked;
	for (Value t : items(get(last, PICKED))) {
		if (!picked) picked = list();
		picked.obj()->push(at(place(t)));
	}
	for (Value t : picked ? all(picked) : List { target })
		for (Value m : reach(side, skill, t))
			if (F(m).hp.num(0) > 0) {
				c.ret(who, skill);
				return c.ret(target, picked);
			}
}

void luaDiskSkill(Call &c) // diskSkill(content, race, stage)
{
	double first = get(get(get(c[0], K.game), K.disk), FIRST).num();
	Value s = get(get(c[0], K.skills), Value(first + 2 * c[1].num() + (c[2].num() > 1 ? 1 : 0)));
	if (!s) return c.ret(Value());
	Object *o = record({ { "sp", 0 }, { "disk", true } });
	o->sides()->proto = s.obj();
	c.ret(o);
}

Object *constants()
{
	static Object *o = [] {
		Object *o = record({ { "POISON", POISON }, { "CONFUSION", CONFUSION }, { "FAINT", FAINT }, { "PARALYSIS", PARALYSIS }, { "SLEEP", SLEEP },
			{ "STAGGER", STAGGER } });
		heap.roots.push_back(o);
		return o;
	}();
	return o;
}
Object *listOf(const List &l)
{
	Object *o = heap.make();
	for (Value v : l) o->push(v);
	return o;
}

Register part { { "src.combat",
	{ { "body", [](Call &c) { c.ret(body(c[0])); } },
		{ "effect", [](Call &c) { c.ret(effect(c[0], (int) c[1].num())); } },
		{ "lends", [](Call &c) { c.ret(ownLends(c[0], c[1])); } },
		{ "support", [](Call &c) { support(c[0]); } },
		{ "move", [](Call &c) { c.ret(move(c[0], c[1], c[2].num())); } },
		{ "protect",
			[](Call &c) {
				F(c[1]).protects = c[2];
				guards(c[0]);
			} },
		{ "guards", [](Call &c) { guards(c[0]); } }, { "steps", [](Call &c) { steps(c[0]); } }, { "next", [](Call &c) { c.ret(next(c[0])); } },
		{ "replace", [](Call &c) { replace(c[1], c[2], c[3]); } }, { "preview", [](Call &c) { c.ret(preview(c[0], c[1].num())); } },
		{ "beginTurn",
			[](Call &c) {
				const char *why = beginTurn(c[0], Rng { c[1] }, (bool) c[2]);
				c.ret(why ? Value(why) : Value());
			} },
		{ "endTurn", [](Call &c) { c.ret(endTurn(c[0])); } }, { "change", [](Call &c) { c.ret(change(c[0], c[1], c[2], Rng { c[3] })); } },
		{ "prepare", [](Call &) {} }, { "begin", [](Call &c) { begin(c[0], c[1]); } },
		{ "surprise", [](Call &c) { surprise(c[0], (bool) c[1]); } }, { "clear", [](Call &c) { clear(c[0]); } },
		{ "reach",
			[](Call &c) {
				bool one;
				Object *o = listOf(reach(c[0], c[1], c[2], &one));
				o->set(K.one, one);
				c.ret(o);
			} },
		{ "power",
			[](Call &c) {
				Value l = get(c[0], K.kind) == Value(0) ? get(c[0], K.effects) : Value(), e = l ? l.obj()->at(1) : Value();
				c.ret(e ? as<Effect>(e).value : Value());
			} },
		{ "aims",
			[](Call &c) {
				double from;
				Object *o = listOf(aims(c[0], &from));
				c.ret(o, from);
			} },
		{ "places", luaPlaces }, { "aimOn", luaAimOn },
		{ "whole",
			[](Call &c) {
				List out;
				for (Value m : items(c[0]))
					if (std::find(out.begin(), out.end(), body(m)) == out.end()) out.push_back(body(m));
				c.ret(listOf(out));
			} },
		{ "covers", [](Call &c) { c.ret(asTable(covers(c[0], c[1]))); } }, { "cost", [](Call &c) { c.ret(cost(c[0], c[1])); } },
		{ "diskSkill", luaDiskSkill }, { "hits", [](Call &c) { c.ret(hits(c[0])); } },
		{ "use", [](Call &c) { c.ret(use(c[0], c[1], c[2], Rng { c[3] }, c[4], c[5])); } },
		{ "canRun", [](Call &c) { c.ret(canRun(c[0], c[1], Rng { c[2] })); } },
		{ "windows",
			[](Call &c) {
				int bits;
				Object *o = list();
				for (auto &w : windows(c[0], &bits)) o->push(record({ { "at", w.at }, { "places", asTable(w.places) } }));
				c.ret(o, bits);
			} },
		{ "choose",
			[](Call &c) {
				Value skill, target;
				if (choose(c[0], c[1], c[2], c[3], Rng { c[4] }, (bool) c[5], skill, target)) c.ret(skill, target);
				else c.ret(Value());
			} },
		{ "again", luaAgain } },
	{ &onLends }, constants, nullptr } };

} // namespace

Value effect(Value skill, int type)
{
	for (Value e : items(get(skill, K.effects)))
		if (as<Effect>(e).type == Value(type)) return e;
	return {};
}

Value lends(Value content, Value m) { return onLends ? call(onLends.f, { content, m }) : ownLends(content, m); }
namespace {
Value ownLends(Value content, Value m)
{
	Value all = get(content, K.species), sp = all ? get(all, F(m).id) : Value(), base = sp ? get(sp, K.base) : Value();
	Value traits = base ? get(content, K.traits) : Value(), help = traits ? get(base, K.support) : Value(), t = help ? get(traits, help) : Value();
	if (!t) return {};
	Value bonus = get(t, K.bonus);
	Object *o = record();
	for (const Key *k : { &K.atk, &K.def, &K.spirit, &K.spd })
		if (Value v = get(bonus, *k)) o->set(*k, v);
	return o;
}
} // namespace

void support(Value units)
{
	for (Value mv : items(units)) {
		Fighter &m = F(mv);
		m.support = Value();
		if (m.enemy) continue;
		for (Value ov : items(units)) {
			Fighter &o = F(ov);
			if (o.enemy || ov == mv || !o.lends || hpOf(ov) <= 0 || !o.place || !m.place || std::abs(o.place.num() - m.place.num()) != 1) continue;
			if (!m.support) m.support = record();
			Object *s = m.support.obj();
			o.lends.obj()->each([&](Value stat, Value v) { s->set(stat, s->get(stat).num(0) + v.num()); });
		}
	}
}

bool move(Value units, Value m, double to)
{
	Value from = F(m).place;
	if (to < 1 || to > 5 || from == Value(to)) return false;
	for (Value o : items(units))
		if (!(o == m) && sameSide(o, m) && F(o).place == Value(to)) {
			F(o).place = from;
			break;
		}
	F(m).place = to;
	support(units);
	guards(units);
	return true;
}

void guards(Value units)
{
	for (Value m : items(units)) {
		bool on = false;
		for (Value o : items(units)) on = on || (F(o).protects && F(o).protects == F(m).place && sameSide(o, m));
		F(m).guarding = on;
	}
}

void clear(Value units)
{
	for (Value v : items(units)) {
		Fighter &m = F(v);
		m.clock = m.step = m.status = m.mods = m.guarding = m.protects = m.support = m.lends = m.ails = m.plan = Value();
	}
}

uint32_t covers(Value skill, Value target)
{
	bool fixed = (get(skill, K.all) && !get(skill, K.itself)) || !target;
	return coversAt(skill, fixed ? 3 : place(target));
}

std::vector<Value> reach(Value side, Value skill, Value target, bool *one)
{
	double at = (get(skill, K.all) && !get(skill, K.itself)) || !target ? 3 : place(target);
	bool fallen = effect(skill, 0x12) || get(skill, K.effect) == Value("revive");
	Value byPlace[6];
	auto put = [&](Value p, Value m) {
		if (p.isNumber() && p.num() >= 1 && p.num() <= 5) byPlace[(int) p.num()] = m;
	};
	for (Value m : items(side)) {
		put(F(m).place, m);
		parts(m, put);
	}
	double mask = maskOf(skill);
	List out;
	for (int b = 4; b >= 0; b--) {
		double p = at + 2 - b;
		Value m = bit(mask, b) && p >= 1 && p <= 5 ? byPlace[(int) p] : Value();
		if (m && (hpOf(m) > 0) != fallen && std::find(out.begin(), out.end(), m) == out.end()) out.push_back(m);
	}
	if (out.empty() && target) out.push_back(target);
	if (one) *one = __builtin_popcount(covers(skill, target)) == 1;
	return out;
}

double cost(Value m, Value skill)
{
	double sp = get(skill, K.sp).num(0);
	Value g = F(m).gear;
	return std::max(0.0, sp - rules::share(g, Value(K.cost.s), sp, g ? as<Gear>(g).cost : Value()));
}

} // namespace dgms::combat
