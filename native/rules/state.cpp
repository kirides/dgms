// src/state.lua: the team, the reserve and the farm, and the text of a save. What makes a new game and completes a loaded one stays in Lua, as it
// asks nearly every other part of the game; the state that comes out of it belongs to C++ from then on (`adopts`).
#include "rules.h"
#include <algorithm>
#include <cstdio>

namespace dgms {
namespace {
const Key FRONT("front"), RESERVE("reserve"), ALL("all"), AWAY("away"), JOB("job"), BARE("bareFarm"), FARM("farm"), CARRY("carry"), PROGRESS("progress"),
	TIERS("tiers");
const char STATE[] = "src.state";

Value *listsOf(Game &s, int i) { return i == 0 ? &s.party : i == 1 ? &s.reserve : &s.farm; }
const char *const NAMES[] = { "party", "reserve", "farm" };
double sizeOf(Value l) { return (double) l.obj()->size(); }
double most(const Key &k) { return get(rules::numbers().partySize, k).num(); }

double centred(double i, double n) { return i + std::ceil((5 - n) / 2); }

void arrange(Value party)
{
	auto &l = party.obj()->list();
	uint32_t taken = 0;
	bool ok = true;
	for (Value m : l) {
		Value p = F(m).place;
		if (!p || p.num() < 1 || p.num() > 5 || taken >> (int) p.num() & 1) {
			ok = false;
			break;
		}
		taken |= 1u << (int) p.num();
	}
	if (!ok)
		for (size_t i = 0; i < l.size(); i++) F(l[i]).place = centred((double) i + 1, (double) l.size());
	std::stable_sort(l.begin(), l.end(), [](Value a, Value b) { return F(a).place.num() < F(b).place.num(); });
}

double firstFree(Value party)
{
	for (int p = 1;; p++) {
		bool taken = false;
		for (Value o : items(party)) taken = taken || F(o).place == Value(p);
		if (!taken) return p;
	}
}

void luaJoin(Call &c) // join(s, content, id, level, m)
{
	Value sv = c[0], content = c[1], m = c[4];
	Game &s = as<Game>(sv);
	if (sizeOf(s.party) + sizeOf(s.reserve) + sizeOf(s.farm) >= most(ALL)) return c.ret(Value());
	if (!m) {
		m = call(lua(STATE, "newMon"), { content, c[2], c[3] });
		Value friendly = call(lua(STATE, "friendship"), { content });
		F(m).loyalty = friendly;
	}
	if (sizeOf(s.party) < most(FRONT)) {
		F(m).place = firstFree(s.party);
		s.party.obj()->push(m);
		arrange(s.party);
		return c.ret(m, "party");
	}
	bool reserve = sizeOf(s.reserve) < most(RESERVE);
	(reserve ? s.reserve : s.farm).obj()->push(m);
	if (!reserve && s.farms && get(content, FARM)) call(lua("src.farm", "place"), { sv, content, m });
	c.ret(m, reserve ? "reserve" : "farm");
}

void undress(Value content, Value mv)
{
	Fighter &m = F(mv);
	Value game = content ? get(content, K.game) : Value();
	if (!m.equip || m.equip.obj()->empty() || !game || !get(game, BARE)) return;
	m.equip = Value();
	call(lua(STATE, "refresh"), { content, mv });
	Stats &stats = as<Stats>(m.stats);
	m.hp = std::min(m.hp.num(), stats.hp.num());
	m.sp = std::min(m.sp ? m.sp.num() : stats.sp.num(), stats.sp.num());
}

void trade(Value a, Value b, const Key &k)
{
	Value was = get(a, k);
	a.obj()->set(k, get(b, k));
	b.obj()->set(k, was);
}

bool swap(Value sv, Value a, Value b, Value toName, Value content)
{
	Game &s = as<Game>(sv);
	auto find = [&](Value m, size_t &at) {
		for (int l = 0; l < 3; l++) {
			auto &all = listsOf(s, l)->obj()->list();
			for (at = 0; at < all.size(); at++)
				if (all[at] == m) return l;
		}
		fail("this one belongs to nobody");
	};
	if (!a) std::swap(a, b);
	if (F(a).favor || (b && F(b).favor)) return false;
	size_t ia, ib = 0;
	int la = find(a, ia), lb = b ? find(b, ib) : -1, to = -1;
	for (int l = 0; l < 3; l++)
		if (toName == Value(NAMES[l])) to = l;
	if ((F(a).egg && (to == 0 || lb == 0)) || (b && F(b).egg && la == 0)) return false;
	if (!b) {
		if (la == to || (la == 0 && sizeOf(s.party) == 1)) return false;
		if ((to == 0 && sizeOf(s.party) >= most(FRONT)) || (to == 1 && sizeOf(s.reserve) >= most(RESERVE))) return false;
		if (to == 2 && s.farms && content && get(content, FARM) && !call(lua("src.farm", "place"), { sv, content, a })) return false;
		auto &from = listsOf(s, la)->obj()->list();
		from.erase(from.begin() + (ptrdiff_t) ia);
		F(a).place = Value();
		if (to != 2) {
			F(a).farm = Value();
			a.obj()->set(AWAY, Value());
			a.obj()->set(JOB, Value());
		} else
			undress(content, a);
		if (to == 0) F(a).place = firstFree(s.party);
		if (to < 0) fail("no such list");
		listsOf(s, to)->obj()->push(a);
	} else {
		listsOf(s, la)->obj()->list()[ia] = b;
		listsOf(s, lb)->obj()->list()[ib] = a;
		for (const Key *k : { &K.place, &FARM, &AWAY, &JOB }) trade(a, b, *k);
		struct {
			Value m;
			int from, to;
		} both[] = { { a, la, lb }, { b, lb, la } };
		for (auto &x : both) {
			if (x.to == 2) undress(content, x.m);
			if (x.to == 2 && x.from != 2 && F(x.m).farm && s.farms && content) call(lua("src.chat", "arrived"), { sv, content, x.m, F(x.m).farm });
		}
	}
	arrange(s.party);
	return true;
}

void luaCount(Call &c) // count(s, content, what, of)
{
	Game &s = as<Game>(c[0]);
	Value content = c[1], what = c[2], of = c[3];
	auto is = [&](const char *w) { return what == Value(w); };
	if (is("points")) return c.ret(s.points ? s.points : Value(0));
	if (is("money")) return c.ret(s.money ? s.money : Value(0));
	if (is("scan")) return c.ret(get(s.scan, of).num(0));
	if (is("farm")) return c.ret(sizeOf(s.farm));
	if (is("all")) return c.ret(sizeOf(s.party) + sizeOf(s.reserve) + sizeOf(s.farm));
	if (is("goodsRoom")) {
		Value farm = get(get(content, K.game), FARM);
		return c.ret(farm ? get(farm, CARRY).num() - (s.goods ? sizeOf(s.goods) : 0) : 0);
	}
	if (is("tier")) {
		double n = 0;
		for (Value t : items(get(get(get(content, K.game), PROGRESS), TIERS))) {
			if (s.points.num(0) < t.num()) break;
			n++;
		}
		return c.ret(n);
	}
	if (is("stage")) {
		Value step = lua("src.evolve", "step"), wanted = of == Value(5) ? Value(3) : of;
		double n = 0;
		for (int l = 0; l < 3; l++)
			for (Value m : items(*listsOf(s, l))) n += call(step, { content, F(m).id }) == wanted;
		return c.ret(n);
	}
}

void luaShift(Call &c) // shift(party, m, by)
{
	Fighter &m = F(c[1]);
	double to = m.place.num() + c[2].num();
	if (to < 1 || to > 5) return;
	for (Value o : items(c[0]))
		if (F(o).place == Value(to)) {
			F(o).place = m.place;
			break;
		}
	m.place = to;
	arrange(c[0]);
}

// The text of a save ----------------------------------------------------------------
struct Foreign {};
void number(std::string &out, double n)
{
	char s[40];
	if (n != n) out += "nan";
	else if (std::isinf(n)) out += n < 0 ? "-inf" : "inf";
	else out.append(s, (size_t) snprintf(s, sizeof s, "%.14g", n));
}
void quoted(std::string &out, std::string_view s) // as %q of string.format
{
	out += '"';
	for (size_t i = 0; i < s.size(); i++) {
		auto ch = (unsigned char) s[i];
		if (ch == '"' || ch == '\\' || ch == '\n') {
			out += '\\';
			out += (char) ch;
		} else if (ch < 32 || ch == 127) {
			char code[8];
			bool digit = i + 1 < s.size() && s[i + 1] >= '0' && s[i + 1] <= '9';
			snprintf(code, sizeof code, digit ? "\\%03d" : "\\%d", ch);
			out += code;
		} else
			out += (char) ch;
	}
	out += '"';
}
void write(std::string &out, Value v, size_t depth)
{
	if (v.isObject()) {
		if (v.obj()->foreign) throw Foreign();
		out += "{\n";
		v.obj()->each([&](Value k, Value x) {
			out.append(depth * 2 + 2, ' ');
			out += '[';
			if (k.isNumber()) number(out, k.raw());
			else if (k.isString()) quoted(out, k.str()->view());
			else throw Foreign();
			out += "] = ";
			write(out, x, depth + 1);
			out += ",\n";
		});
		out.append(depth * 2, ' ');
		out += '}';
	} else if (v.isString())
		quoted(out, v.str()->view());
	else if (v.isNumber())
		number(out, v.raw());
	else if (v.isBool())
		out += v ? "true" : "false";
	else
		throw Foreign();
}
void luaText(Call &c)
{
	std::string out = "return ";
	try {
		write(out, c[0], 0);
	} catch (Foreign &) { // something only Lua knows
		return c.ret(call(original(STATE, "text"), { c[0] }));
	}
	out += '\n';
	lua_pushlstring(c.L, out.data(), out.size());
	c.returned++;
}

Register part { { STATE,
	{ { "arrange", [](Call &c) { arrange(c[0]); } }, { "join", luaJoin }, { "swap", [](Call &c) { c.ret(swap(c[0], c[1], c[2], c[3], c[4])); } },
		{ "count", luaCount },
		{ "rest",
			[](Call &c) {
				for (Value m : items(c[0])) {
					F(m).hp = as<Stats>(F(m).stats).hp;
					F(m).sp = as<Stats>(F(m).stats).sp;
				}
			} },
		{ "centred", [](Call &c) { c.ret(centred(c[0].num(), c[1].num())); } }, { "shift", luaShift }, { "text", luaText } },
	{}, nullptr, nullptr, { "new", "restore", "newMon", "newWild" } } };
// What the readers make of a ROM, and the invented data of the demo: species, skills, things, maps
Register games { { "src.games", {}, {}, nullptr, nullptr, { "load", "guest" } } };
Register library { { "src.library", {}, {}, nullptr, nullptr, { "open", "guest" } } };
Register demo { { "src.demo", {}, {}, nullptr, nullptr, { "load" } } };
} // namespace
} // namespace dgms
