// src/items.lua: carrying, buying, selling, wearing and using things
#include "rules.h"
#include <algorithm>

namespace dgms {
namespace {
using namespace dgms::rules;
using List = std::vector<Value>;

const Key WEAPON("weapon"), ARMOR("armor"), RING("ring"), SHOPS("shops"), CARRY("carry"), TOGETHER("together"), GEAR("gear"), EACH("each"), FARM("farm"),
	AS_ITEMS("asItems"), GOODS("goods"), STOCK("stock"), RARE("rare"), ROLL("roll"), BANDS("bands"), CATEGORY("category"), FROM("from"), TO("to"),
	WEAPONS("weapons"), RINGS("rings"), FIXED("fixed"), FLAG("flag"), SETS("sets"), REDUCE("reduce"), IMMUNE("immune"), DROP("drop"), SET("set");
const Key *const SLOTS[] = { &WEAPON, &ARMOR, &RING };

Hook onCount { "count", {} }, onRoom { "room", {} }, onFree { "free", {} }, onBonus { "bonus", {} }, onResist { "resist", {} }, onWear { "canWear", {} },
	onHelps { "helps", {} }, onAdd { "add", {} }, onRemove { "remove", {} }, onPay { "pay", {} };

bool isGear(Value category)
{
	for (auto *k : SLOTS)
		if (category == Value(k->s)) return true;
	return false;
}
Value itemOf(Value content, Value id)
{
	Value all = get(content, K.items);
	return all ? get(all, id) : Value();
}
// Those of mods may have fields that a function in Lua answers, and then stay with Lua
Item thing(Value v)
{
	if (v.isObject()) return as<Item>(v);
	Item i;
	Value *to = &i.id;
	for (String *name : Item::shape().keys) *to++ = get(v, Value(name));
	return i;
}
template <class T> void everybody(Game &s, T f)
{
	for (Value l : { s.party, s.reserve, s.farm })
		for (Value m : items(l)) f(m);
}

double countOf(Value state, Value id) { return onCount ? call(onCount.f, { state, id }).num() : get(as<Game>(state).items, id).num(0); }
List wearers(Value state, Value id)
{
	List out;
	everybody(as<Game>(state), [&](Value m) {
		if (Value e = F(m).equip) e.obj()->each([&](Value, Value worn) {
			if (worn == id) out.push_back(m);
		});
	});
	return out;
}
double freeOf(Value state, Value id) { return onFree ? call(onFree.f, { state, id }).num() : countOf(state, id) - (double) wearers(state, id).size(); }

double ownRoom(Value state, Value content, Value id)
{
	Value it = itemOf(content, id);
	if (!it) return 0;
	Value category = thing(it).category;
	if (category == Value("use") || !isGear(category)) return std::max(0.0, get(numbers().carry, EACH).num() - countOf(state, id));
	Value shops = get(get(content, K.game), SHOPS), carry = shops ? get(shops, CARRY) : Value();
	if (!carry) carry = numbers().carry;
	bool together = (bool) get(carry, TOGETHER);
	double n = 0;
	as<Game>(state).items.obj()->each([&](Value other, Value c) {
		Value o = itemOf(content, other);
		if (o && (thing(o).category == category || (together && isGear(thing(o).category)))) n += c.num();
	});
	return std::max(0.0, get(carry, GEAR).num() - n);
}
double room(Value state, Value content, Value id) { return onRoom ? call(onRoom.f, { state, content, id }).num() : ownRoom(state, content, id); }

double ownAdd(Value state, Value content, Value id, Value many)
{
	Value farm = get(content, FARM), most = farm ? get(farm, AS_ITEMS) : Value();
	double n = many.num(1);
	if (most && id.num() <= most.num() && get(get(farm, GOODS), id)) { // farm goods count as things there
		for (double k = 1; k <= n; k++)
			if (!call(lua("src.farm", "gain"), { state, content, id })) return k - 1;
		return n;
	}
	n = std::min(n, room(state, content, id));
	Game &s = as<Game>(state);
	if (n > 0) s.items.obj()->set(id, countOf(state, id) + n);
	Value it = itemOf(content, id);
	if (it && thing(it).flag) s.flags.obj()->set(thing(it).flag, true);
	return n;
}
double add(Value state, Value content, Value id, Value n) { return onAdd ? call(onAdd.f, { state, content, id, n }).num(0) : ownAdd(state, content, id, n); }

void ownRemove(Value state, Value id, Value n)
{
	double left = countOf(state, id) - n.num(1);
	as<Game>(state).items.obj()->set(id, left > 0 ? Value(left) : Value());
}
void remove(Value state, Value id, Value n)
{
	if (onRemove) call(onRemove.f, { state, id, n });
	else ownRemove(state, id, n);
}
void ownPay(Value state, double n)
{
	Value &money = as<Game>(state).money;
	money = clamp(money.num(0) + n, 0, numbers().maxMoney.num());
}
void pay(Value state, double n)
{
	if (onPay) call(onPay.f, { state, n });
	else ownPay(state, n);
}

void luaBuy(Call &c) // buy(state, content, id, n)
{
	Value it = itemOf(c[1], c[2]), price = it ? thing(it).price : Value();
	double n = c.num(3, 1);
	if (!price) return c.ret(false, "price");
	if (as<Game>(c[0]).money.num(0) < price.num() * n) return c.ret(false, "money");
	if (room(c[0], c[1], c[2]) < n) return c.ret(false, "room");
	pay(c[0], -price.num() * n);
	add(c[0], c[1], c[2], n);
	c.ret(true);
}
void luaSell(Call &c)
{
	Value it = itemOf(c[1], c[2]), price = it ? thing(it).sell : Value();
	double n = c.num(3, 1);
	if (!price) return c.ret(false, "price");
	if (freeOf(c[0], c[2]) < n) return c.ret(false, "none");
	remove(c[0], c[2], n);
	pay(c[0], price.num() * n);
	c.ret(true);
}

// What a shop sells ----------------------------------------------------------------
Object *draw(Value content, Value shop, double rank, const Rng &rng, const Key &category)
{
	Value shops = get(get(content, K.game), SHOPS), rare = get(shop, RARE), cfg = get(get(shops, STOCK), rare ? rare : Value(false)), range;
	auto tier = [&]() -> Value {
		double n = rng(get(get(cfg, ROLL), Value(clamp(rank, 0, 5))).num()) - 1;
		for (Value b : items(get(cfg, BANDS)))
			if (n < get(b, Value(1)).num()) return get(b, Value(2));
		return {};
	};
	for (Value g : items(get(shops, GEAR)))
		if (get(g, CATEGORY) == Value(category.s)) range = g;
	Object *out = list();
	for (int race = 0; race < 8; race++) {
		Value a = tier(), b = tier();
		while (b == a) b = tier();
		if (b.num() < a.num()) std::swap(a, b);
		for (Value t : { a, b })
			for (double id = get(range, FROM).num(), last = get(range, TO).num(); id <= last; id++) {
				Value it = itemOf(content, id);
				if (it && thing(it).race == Value(race) && thing(it).tier == t) {
					out->push(id);
					break;
				}
			}
	}
	return out;
}

Value join(Value a, Value b)
{
	Object *out = list();
	for (Value l : { a, b })
		for (Value id : items(l)) out->push(id);
	return out;
}

void luaStock(Call &c) // stock(state, content, kind, rng)
{
	Value state = c[0], content = c[1], kind = c[2], shops = get(content, SHOPS), shop = shops ? get(shops, kind) : Value();
	if (!shop) return c.ret(Value());
	Rng rng { c[3] };
	Value type = get(shop, K.type), farm = get(content, FARM);
	bool goods = type == Value(GOODS.s) && farm;
	if (type == Value(K.items.s) && !get(shop, WEAPONS)) return c.ret(get(shop, K.items));
	if (Value g = get(shop, GOODS)) return c.ret(record({ { "goods", g } }));
	if (get(shop, FIXED)) {
		Value rings = get(shop, RINGS);
		return c.ret(record({ { "items", get(shop, K.items) }, { "weapons", get(shop, WEAPONS) }, { "armor", get(shop, ARMOR) },
			{ "rings", rings ? rings : Value(list()) } }));
	}
	if (!(type == Value(GEAR.s)) && !goods) return c.ret(Value());
	Game &s = as<Game>(state);
	Value flag = get(get(get(get(content, K.game), SHOPS), STOCK), FLAG);
	if (!s.shops || !get(s.flags, flag) || !get(s.shops, kind)) {
		s.shops = record();
		shops.obj()->each([&](Value k, Value one) {
			Value t = get(one, K.type);
			if (t == Value(GEAR.s)) {
				Object *weapons = draw(content, one, s.rank.num(0), rng, WEAPON), *armor = draw(content, one, s.rank.num(0), rng, ARMOR);
				s.shops.obj()->set(k, record({ { "weapons", weapons }, { "armor", armor } }));
			} else if (t == Value(GOODS.s) && farm)
				s.shops.obj()->set(k, record({ { "goods", call(lua("src.farm", "draw"), { state, content, rng.f }) } }));
		});
		s.flags.obj()->set(flag, true);
	}
	Value drawn = get(s.shops, kind);
	if (type == Value(GOODS.s)) return c.ret(drawn);
	c.ret(record({ { "weapons", join(get(shop, WEAPONS), get(drawn, WEAPONS)) }, { "armor", join(get(shop, ARMOR), get(drawn, ARMOR)) },
		{ "rings", get(shop, RINGS) } }));
}

// Wearing -----------------------------------------------------------------------------
Value ownResist(Value content, Value it)
{
	Item i = thing(it);
	return i.named && call(lua("src.fixes", "on"), { get(content, K.game), "gear" }) ? i.named : i.resist;
}
Value resist(Value content, Value it) { return onResist ? call(onResist.f, { content, it }) : ownResist(content, it); }

Value sum(Value a, Value b) { return Value(a.num(0) + b.num()); }
void addTo(Value to, Value from)
{
	if (!from) return;
	Object *o = to.obj();
	from.obj()->each([&](Value k, Value v) { o->set(k, sum(o->get(k), v)); });
}

Object *ownBonus(Value content, Value m)
{
	Object *o = make<Gear>();
	Gear &b = as<Gear>(o);
	for (Value *v : { &b.resist, &b.statusResist, &b.skills, &b.immune, &b.reduce, &b.shares }) *v = record();
	b.set = false;
	Value e = get(m, K.equip), traits = get(content, K.traits);
	for (Value id : items(get(m, K.traits))) {
		Value tv = traits ? get(traits, id) : Value();
		if (!tv) continue;
		Trait &t = as<Trait>(tv);
		addTo(o, t.bonus);
		addTo(b.resist, t.resist);
		addTo(b.statusResist, t.statusResist);
		addTo(b.reduce, t.reduce);
		if (t.immune) t.immune.obj()->each([&](Value s, Value) { b.immune.obj()->set(s, true); });
		for (Value from : { t.bonus, t.reduce })
			if (from) from.obj()->each([&](Value k, Value v) {
				Object *shares = b.shares.obj();
				Value l = shares->get(k);
				if (!l) shares->set(k, l = list());
				l.obj()->push(v);
			});
	}
	Value all = get(content, K.items);
	if (!all) return o;
	Value worn[3];
	for (int i = 0; i < 3 && e; i++) worn[i] = get(e, *SLOTS[i]);
	for (Value s : items(get(content, SETS)))
		if (get(s, WEAPON) == worn[0] && get(s, ARMOR) == worn[1] && get(s, RING) == worn[2]) b.set = true;
	for (Value id : worn) {
		Value iv = id ? get(all, id) : Value();
		if (!iv) continue;
		Item it = thing(iv);
		addTo(o, it.bonus);
		addTo(b.resist, resist(content, iv));
		addTo(b.statusResist, it.statusResist);
		if (b.set) addTo(o, it.set);
		if (it.skill) b.skills.obj()->push(it.skill);
	}
	return o;
}
Value bonus(Value content, Value m) { return onBonus ? call(onBonus.f, { content, m }) : Value(ownBonus(content, m)); }

const char *ownWhy(Value content, Value mv, Value id) // nullptr: it can
{
	Value iv = itemOf(content, id);
	if (!iv || !isGear(thing(iv).category)) return "item";
	Item it = thing(iv);
	Fighter &m = F(mv);
	if (m.level.num() < it.level.num(0)) return "level";
	Value sp = get(get(content, K.species), m.id), base = get(sp, K.base), race = base ? get(base, K.race) : Value();
	if (!race) race = get(sp, K.race);
	if (it.race && !(it.race == race)) return "race";
	if (it.races && !bit(it.races.num(), (int) race.num())) return "race";
	return nullptr;
}
bool canWear(Value content, Value m, Value id, Value *why = nullptr)
{
	if (onWear) return (bool) call(onWear.f, { content, m, id }, why);
	const char *w = ownWhy(content, m, id);
	if (w && why) *why = w;
	return !w;
}

bool wear(Value state, Value content, Value mv, Value slot, Value id, Value refresh, Value &why)
{
	Fighter &m = F(mv);
	if (id) {
		if (!canWear(content, mv, id, &why)) return false;
		if (!(thing(itemOf(content, id)).category == slot)) return why = "item", false;
		if (!((m.equip ? get(m.equip, slot) : Value()) == id) && freeOf(state, id) < 1) return why = "none", false;
	}
	if (!m.equip) m.equip = record();
	m.equip.obj()->set(slot, id);
	call(refresh, { content, mv });
	return true;
}

Object *tryOn(Value content, Value m, Value slot, Value id)
{
	Object *worn = record(), *with = record(), *out = record();
	if (Value e = F(m).equip) e.obj()->each([&](Value k, Value v) { worn->set(k, v); });
	worn->set(slot, id);
	with->set(K.equip, worn);
	with->sides()->proto = m.obj();
	Value now = bonus(content, m), then = bonus(content, with);
	for (const Key *k : { &K.atk, &K.def, &K.spirit, &K.spd })
		if (Value v = get(F(m).stats, *k)) out->set(*k, v.num() - get(now, *k).num(0) + get(then, *k).num(0));
	return out;
}

void luaStrongest(Call &c) // strongest(state, content, m, slots, refresh)
{
	Value state = c[0], content = c[1], m = c[2];
	for (Value slot : items(c[3])) {
		Value best = F(m).equip ? get(F(m).equip, slot) : Value();
		auto worth = [&](Value id) {
			Value v = tryOn(content, m, slot, id);
			return 1000 * get(v, slot == Value(ARMOR.s) ? K.def : K.atk).num(0) + get(v, K.atk).num(0) + get(v, K.def).num(0) + get(v, K.spd).num(0);
		};
		double most = worth(best);
		get(content, K.items).obj()->each([&](Value id, Value it) {
			if (!(thing(it).category == slot) || !(freeOf(state, id) > 0) || !canWear(content, m, id)) return;
			double w = worth(id);
			if (w > most || (w == most && best && id.num() < best.num())) {
				best = id;
				most = w;
			}
		});
		Value why;
		wear(state, content, m, slot, best, c[4], why);
	}
}

// Using -------------------------------------------------------------------------------
int cures(Value effect)
{
	static const std::pair<Value, int> l[] = { { "confusion", 1 }, { "paralysis", 3 }, { "poison", 0 }, { "sleep", 4 } };
	for (auto &x : l)
		if (x.first == effect) return x.second;
	return -1;
}

void luaReach(Call &c) // reach(state, it, m)
{
	Game &s = as<Game>(c[0]);
	Value m = c[2], side[6], place = F(m).place;
	int last = 5;
	if (place) {
		for (Value p : items(s.party)) {
			Value at = F(p).place;
			if (at.isNumber() && at.num() >= 1 && at.num() <= 5) side[(int) at.num()] = p;
		}
	} else {
		last = 3;
		int i = 0;
		for (Value r : items(s.reserve)) {
			if (++i <= 5) side[i] = r;
			if (r == m) place = i;
		}
	}
	if (!place) return c.ret(list({ m }));
	double mask = get(c[1], K.targets).num(0);
	if (mask == 0) mask = 4;
	int low = 5, high = 1, best = 0;
	bool any = false;
	for (int b = 0; b < 5; b++)
		if (bit(mask, b)) {
			low = std::min(low, 5 - b);
			high = std::max(high, 5 - b);
		}
	for (int at = 4 - low; at <= last + 3 - high; at++)
		if (!any || std::abs(at - place.num()) < std::abs(best - place.num())) {
			best = at;
			any = true;
		}
	Object *out = list();
	for (int i = 1; i <= last; i++) {
		int b = (any ? best : 3) + 2 - i;
		if (side[i] && (!any || (b >= 0 && b <= 4 && bit(mask, b)))) out->push(side[i]);
	}
	c.ret(out);
}

bool ownHelps(Value iv, Value mv, bool battle)
{
	Item it = thing(iv);
	Fighter &m = F(mv);
	auto below = [&](Value now, const Key &k) { return now.num() < get(m.stats, k).num(); };
	auto is = [&](const char *e) { return it.effect == Value(e); };
	if (is("revive")) return m.hp.num() <= 0;
	if (m.hp.num() <= 0) return false;
	if (it.gives && battle) return true; // of a mod
	for (Value id : items(it.cures))
		if (ails::find(mv, id)) return true;
	if (is("exp")) return battle;
	if (is("hp")) return below(m.hp, K.hp);
	if (is("sp")) return below(m.sp, K.sp);
	bool ill = !m.status.nil() || (!m.ails.nil() && ails::curable(mv));
	if (is("cure")) return ill;
	if (is("stress")) return m.stress.num(0) > 0;
	if (is("full")) return below(m.hp, K.hp) || below(m.sp, K.sp) || ill;
	int id = cures(it.effect);
	return id >= 0 && !m.status.nil() && as<Status>(m.status).id == Value(id);
}
bool helps(Value it, Value m, Value battle) { return onHelps ? (bool) call(onHelps.f, { it, m, battle }) : ownHelps(it, m, battle == Value(true)); }

void luaUse(Call &c) // use(state, content, id, targets, battle)
{
	Value state = c[0], content = c[1], id = c[2], iv = itemOf(content, id);
	if (!iv || !(thing(iv).category == Value("use")) || countOf(state, id) < 1) return c.ret(Value());
	Item it = thing(iv);
	Object *r = list();
	auto result = [&](Value who) -> Result & {
		Object *o = make<Result>();
		as<Result>(o).who = who;
		r->push(o);
		return as<Result>(o);
	};
	auto is = [&](const char *e) { return it.effect == Value(e); };
	for (Value mv : items(c[3])) {
		if (!helps(iv, mv, c[4])) continue;
		if (is("exp")) { // once, whomever it reaches (0x02258584)
			result(mv).exp = it.value;
			break;
		}
		Fighter &m = F(mv);
		Stats &stats = as<Stats>(m.stats);
		auto heal = [&](Value &now, Value most) {
			double n = std::min(most.num() - now.num(), rules::heal(iv, most.num()));
			now = now.num() + n;
			return n;
		};
		if (it.gives || it.cures) ails::land(content, mv, iv, { mv }, r, chance(), false);
		if (is("revive")) {
			result(mv).revived = true;
			double n = heal(m.hp, stats.hp);
			result(mv).heal = n;
		} else if (is("sp")) {
			double n = heal(m.sp, stats.sp);
			result(mv).sp = n;
		} else if (is("stress")) {
			double n = std::min(m.stress.num(), rules::heal(iv, 100));
			m.stress = m.stress.num() - n;
			result(mv).stress = n;
		} else if (is("hp")) {
			double n = heal(m.hp, stats.hp);
			result(mv).heal = n;
		} else {
			bool all = is("cure") || is("full"), cured = m.status && (all || cures(it.effect) >= 0);
			if (cured) m.status = Value();
			if (all && ails::cure(mv)) cured = true;
			if (cured) result(mv).cured = true;
			if (is("full")) {
				double n = heal(m.hp, stats.hp);
				result(mv).heal = n;
				n = heal(m.sp, stats.sp);
				result(mv).sp = n;
			}
		}
	}
	if (!r->size()) return c.ret(Value());
	remove(state, id, {});
	c.ret(r);
}

Register part { { "src.items",
	{ { "count", [](Call &c) { c.ret(get(as<Game>(c[0]).items, c[1]).num(0)); } },
		{ "wearers",
			[](Call &c) {
				Object *o = list();
				for (Value m : wearers(c[0], c[1])) o->push(m);
				c.ret(o);
			} },
		{ "free", [](Call &c) { c.ret(countOf(c[0], c[1]) - (double) wearers(c[0], c[1]).size()); } },
		{ "room", [](Call &c) { c.ret(ownRoom(c[0], c[1], c[2])); } }, { "add", [](Call &c) { c.ret(ownAdd(c[0], c[1], c[2], c[3])); } },
		{ "remove", [](Call &c) { ownRemove(c[0], c[1], c[2]); } },
		{ "lose",
			[](Call &c) {
				Value it = itemOf(c[1], c[2]), flag = it ? thing(it).flag : Value();
				remove(c[0], c[2], flag ? countOf(c[0], c[2]) : 1);
				if (flag) as<Game>(c[0]).flags.obj()->set(flag, Value());
			} },
		{ "pay", [](Call &c) { ownPay(c[0], c[1].num()); } },
		{ "points",
			[](Call &c) {
				Value &p = as<Game>(c[0]).points;
				p = clamp(p.num(0) + c[1].num(), 0, numbers().maxPoints.num());
			} },
		{ "buy", luaBuy }, { "sell", luaSell }, { "stock", luaStock }, { "resist", [](Call &c) { c.ret(ownResist(c[0], c[1])); } },
		{ "bonus", [](Call &c) { c.ret(ownBonus(c[0], c[1])); } },
		{ "canWear",
			[](Call &c) {
				const char *why = ownWhy(c[0], c[1], c[2]);
				if (why) c.ret(false, why);
				else c.ret(true);
			} },
		{ "wear",
			[](Call &c) {
				Value why;
				if (wear(c[0], c[1], c[2], c[3], c[4], c[5], why)) c.ret(true);
				else c.ret(false, why);
			} },
		{ "try", [](Call &c) { c.ret(tryOn(c[0], c[1], c[2], c[3])); } }, { "strongest", luaStrongest }, { "reach", luaReach },
		{ "helps", [](Call &c) { c.ret(ownHelps(c[0], c[1], c[2] == Value(true))); } }, { "use", luaUse } },
	{ &onCount, &onRoom, &onFree, &onBonus, &onResist, &onWear, &onHelps, &onAdd, &onRemove, &onPay } } };
} // namespace
} // namespace dgms
