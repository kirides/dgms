// src/ails.lua
#include "rules.h"
#include <algorithm>
#include <map>

namespace dgms::ails {
namespace {

const Key STATS("stats"), ADD("add"), RESIST("resist"), DEALS("deals"), TAKES("takes"), KIND("kind"), MOST("most"), BEGAN("began"), TURNED("turned"),
	STRUCK("struck"), ENDED("ended"), STOPS("stops"), TURN("turn"), KILLS("kills"), WAKES("wakes"), GIVES("gives"), CURES("cures"), DEF("def"), CHANCE("chance"),
	MP("mp"), ITSELF("itself");

Value listOf(Value m) { return F(body(m)).ails; }

void lose(Value m, size_t i) // from 1
{
	Object *l = F(m).ails.obj();
	Value one = l->at(i);
	auto &v = l->list();
	v.erase(v.begin() + (ptrdiff_t) i - 1);
	if (v.empty()) F(m).ails = Value();
	if (Value f = get(as<Ail>(one).def, ENDED)) call(f, { m, one });
}

bool drop(Value m, Value id)
{
	size_t i = 0;
	if (!find(m, id, &i)) return false;
	lose(body(m), i);
	return true;
}

double guard(Value content, Value v, Value id)
{
	double n = 0;
	auto look = [&](Value t) {
		if (!t) return;
		if (Value g = get(t, K.guards)) n += get(g, id).num(0);
	};
	Fighter &m = F(v);
	look(get(get(content, K.species), m.id));
	if (m.equip) m.equip.obj()->each([&](Value, Value item) {
		if (Value all = get(content, K.items)) look(get(all, item));
	});
	for (Value t : items(m.traits))
		if (Value all = get(content, K.traits)) look(get(all, t));
	return std::min(100.0, n);
}

Value give(Value v, Value def, Value turns, Value by)
{
	v = body(v);
	Fighter &m = F(v);
	if (m.hp.num() <= 0) return {};
	if (!turns) turns = get(def, K.turns);
	Value one = find(v, get(def, K.id));
	if (one) {
		Ail &a = as<Ail>(one);
		a.turns = !a.turns ? a.turns : !turns ? turns : Value(std::max(a.turns.num(), turns.num()));
		a.n = std::min(get(def, MOST).num(1), a.n.num() + 1);
		return one;
	}
	Object *o = make<Ail>();
	Ail &a = as<Ail>(o);
	a.def = def;
	a.turns = turns;
	a.n = 1;
	a.by = by;
	if (!m.ails) m.ails = list();
	m.ails.obj()->push(o);
	if (Value f = get(def, BEGAN)) call(f, { v, o });
	return o;
}

double amount(Value t, double max, double n) { return n * whole(get(t, K.value).num(0) + max * get(t, K.percent).num(0) / 100); }

std::vector<Value> copyOf(Value l)
{
	std::vector<Value> out;
	for (Value x : items(l)) out.push_back(x);
	return out;
}

Object *result(Value who)
{
	Object *r = make<Result>();
	as<Result>(r).who = who;
	return r;
}

void luaBegin(Call &c)
{
	Value v = c[0];
	Rng rng { c[1] };
	for (size_t i = F(v).ails ? F(v).ails.obj()->size() : 0; i >= 1; i--) {
		Value one = F(v).ails ? F(v).ails.obj()->at(i) : Value();
		if (!one) continue;
		Ail &a = as<Ail>(one);
		if (!a.turns) continue;
		if (a.turns.num() <= 0) lose(v, i);
		else a.turns = a.turns.num() - 1;
	}
	for (Value one : items(F(v).ails))
		if (get(as<Ail>(one).def, STOPS).num(0) >= rng(100)) return c.ret(one);
}

void luaFinish(Call &c)
{
	Value v = c[0];
	Fighter &m = F(v);
	Stats &s = as<Stats>(m.stats);
	Object *r = list();
	for (Value x : copyOf(m.ails)) {
		Ail &one = as<Ail>(x);
		Value t = get(one.def, TURN);
		if (t && m.hp.num() > 0) {
			double hp = get(t, K.hp) ? amount(get(t, K.hp), s.hp.num(), one.n.num()) : 0, mp = get(t, MP) ? amount(get(t, MP), s.sp.num(), one.n.num()) : 0;
			if (hp < 0) {
				Value kills = get(one.def, KILLS);
				double n = std::min(-hp, kills.isBool() && !kills ? m.hp.num() - 1 : 9999);
				m.hp = std::max(0.0, m.hp.num() - n);
				if (n > 0) {
					Object *e = result(v);
					as<Result>(e).damage = n;
					as<Result>(e).down = m.hp.num() == 0;
					r->push(e);
				}
			} else if (hp > 0) {
				double n = std::min(s.hp.num() - m.hp.num(), hp);
				m.hp = m.hp.num() + n;
				if (n > 0) {
					Object *e = result(v);
					as<Result>(e).heal = n;
					r->push(e);
				}
			}
			if (mp != 0 && m.sp.num(-1) >= 0) {
				double n = clamp(m.sp.num() + mp, 0, s.sp.num()) - m.sp.num();
				m.sp = m.sp.num() + n;
				if (n > 0) {
					Object *e = result(v);
					as<Result>(e).sp = n;
					r->push(e);
				}
			}
		}
		if (Value f = get(one.def, TURNED); f && m.hp.num() > 0) call(f, { v, x });
	}
	m.hp = clamp(m.hp.num(), 0, s.hp.num());
	c.ret(r);
}

void luaLand(Call &c)
{
	std::vector<Value> targets;
	for (Value t : items(c[3])) targets.push_back(t);
	land(c[0], c[1], c[2], targets, c.obj(4), Rng { c[5] }, (bool) c[6]);
}
void luaNames(Call &c)
{
	Object *out = list();
	for (Value x : items(listOf(c[0]))) {
		Ail &one = as<Ail>(x);
		std::string s(get(one.def, K.name).str()->view());
		if (one.n.num() > 1) s += " x" + std::to_string((int) one.n.num());
		out->push(Value(s));
	}
	c.ret(out);
}

Register part { { "src.ails",
	{ { "find",
		  [](Call &c) {
			  size_t i;
			  Value one = find(c[0], c[1], &i);
			  if (one) c.ret(one, i);
		  } },
		{ "drop", [](Call &c) { c.ret(drop(c[0], c[1])); } }, { "guard", [](Call &c) { c.ret(guard(c[0], c[1], c[2])); } },
		{ "give", [](Call &c) { c.ret(give(c[0], c[1], c[2], c[3])); } },
		{ "stat", [](Call &c) { c.ret(stat(c[0], Key(c[1].str()->s), c[2].num())); } }, { "resist", [](Call &c) { c.ret(resist(c[0], c[1])); } },
		{ "damage", [](Call &c) { c.ret(damage(c[0], c[1], c[2].num())); } }, { "begin", luaBegin }, { "finish", luaFinish }, { "land", luaLand },
		{ "curable", [](Call &c) { c.ret(curable(c[0])); } }, { "cure", [](Call &c) { c.ret(cure(c[0])); } }, { "names", luaNames } },
	{}, nullptr, nullptr } };
} // namespace

Value find(Value m, Value id, size_t *at)
{
	size_t i = 0;
	for (Value one : items(listOf(m))) {
		i++;
		if (get(as<Ail>(one).def, K.id) == id) {
			if (at) *at = i;
			return one;
		}
	}
	return {};
}

double stat(Value m, const Key &key, double v)
{
	double more = 0;
	for (Value x : items(listOf(m))) {
		Ail &one = as<Ail>(x);
		Value all = get(one.def, STATS), s = all ? get(all, key) : Value();
		if (s) more += one.n.num() * (get(s, ADD).num(0) + whole(v * get(s, K.percent).num(0) / 100));
	}
	return more == 0 ? v : std::max(1.0, v + more);
}

double resist(Value m, Value element)
{
	double n = 0;
	for (Value x : items(listOf(m))) {
		Ail &one = as<Ail>(x);
		if (Value r = get(one.def, RESIST)) n += one.n.num() * (get(r, element).num(0) + get(r, K.all).num(0));
	}
	return n;
}

double damage(Value a, Value d, double n)
{
	double share = 100;
	for (Value x : items(listOf(a))) share += as<Ail>(x).n.num() * get(as<Ail>(x).def, DEALS).num(0);
	for (Value x : items(listOf(d))) share += as<Ail>(x).n.num() * get(as<Ail>(x).def, TAKES).num(0);
	if (share == 100) return n;
	return share <= 0 ? 0 : clamp(std::floor(n * share / 100), 1, 9999);
}

bool curable(Value m)
{
	for (Value x : items(listOf(m)))
		if (get(as<Ail>(x).def, KIND) == Value("status")) return true;
	return false;
}

bool cure(Value m)
{
	m = body(m);
	bool any = false;
	for (size_t i = F(m).ails ? F(m).ails.obj()->size() : 0; i >= 1; i--)
		if (get(as<Ail>(F(m).ails.obj()->at(i)).def, KIND) == Value("status")) {
			lose(m, i);
			any = true;
		}
	return any;
}

void land(Value content, Value a, Value what, const std::vector<Value> &targets, Object *results, const Rng &rng, bool attack)
{
	std::vector<std::pair<Value, double>> sum; // those that were hit, in that order
	for (Value x : items(results)) {
		Result &r = as<Result>(x);
		if (!r.damage || body(r.who) == body(a)) continue;
		auto at = std::find_if(sum.begin(), sum.end(), [&](auto &s) { return s.first == r.who; });
		if (at == sum.end()) sum.push_back({ r.who, r.damage.num() });
		else at->second += r.damage.num();
	}
	auto hit = [&](Value m) { return std::any_of(sum.begin(), sum.end(), [&](auto &s) { return s.first == m; }); };
	for (auto &[m, n] : sum)
		for (Value x : copyOf(F(m).ails)) {
			Value def = as<Ail>(x).def;
			if (Value f = get(def, STRUCK)) call(f, { m, x, n, a });
			if (F(m).hp.num() > 0 && get(def, WAKES).num(0) >= rng(100)) drop(m, get(def, K.id));
		}
	for (Value g : items(get(what, GIVES))) {
		std::vector<Value> done, own { a };
		Value def = get(g, DEF);
		bool itself = (bool) get(g, ITSELF);
		for (Value m : itself ? own : targets) {
			m = body(m);
			if (std::find(done.begin(), done.end(), m) != done.end() || F(m).hp.num() <= 0 || !(itself || !attack || hit(m))) continue;
			done.push_back(m);
			double chance = get(g, CHANCE).num(100) * (100 - (get(def, KIND) == Value("buff") ? 0 : guard(content, m, get(def, K.id)))) / 100;
			if (chance >= rng(100)) {
				give(m, def, get(g, K.turns), a);
				Object *r = result(m);
				as<Result>(r).ail = def;
				results->push(r);
			} else if (!attack) {
				Object *r = result(m);
				as<Result>(r).miss = true;
				results->push(r);
			}
		}
	}
	for (Value id : items(get(what, CURES)))
		for (Value m : targets)
			if (drop(m, id)) {
				Object *r = result(body(m));
				as<Result>(r).cured = true;
				results->push(r);
			}
}

} // namespace dgms::ails
