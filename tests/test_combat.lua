-- Rules of a fight (src/combat.lua), with invented Digimon; needs no ROM.
local C = require("src.combat")
local Rules = require("data.rules")
local function rngOf(v)
  return function(n) return math.max(1, math.min(n, v)) end
end -- 1 = every chance works
local yes, no = rngOf(1), rngOf(1e9)
local function mon(name, spd, enemy, place)
  return {
    name = name,
    level = 10,
    enemy = enemy,
    place = place or 3,
    hp = 100,
    sp = 50,
    skills = {},
    stats = { hp = 100, sp = 50, atk = 40, def = 20, spirit = 20, spd = spd },
  }
end

local function sk(t)
  t.name, t.sp, t.element, t.kind = "x", t.sp or 0, 0, t.kind or 0
  t.hits, t.targets, t.acc, t.crit, t.turns = t.hits or 1, t.targets or 4, 99, 0, t.turns or 0
  return t
end

-- turn order: twice as fast acts twice as often; at most five times as often
local a, b = mon("a", 100), mon("b", 50, true)
local units, n = { a, b }, { a = 0, b = 0 }
for _ = 1, 300 do
  local m = C.next(units)
  n[m.name] = n[m.name] + 1
end
assert(math.abs(n.a - 200) <= 1, "twice as fast")
a, b = mon("a", 1000), mon("b", 10, true)
units, n = { a, b }, { a = 0, b = 0 }
for _ = 1, 600 do
  local m = C.next(units)
  n[m.name] = n[m.name] + 1
end
assert(math.abs(n.a - 500) <= 1, "five times at most")
local plan = C.preview(units, 5)
for i = 1, 5 do
  assert(C.next(units) == plan[i], "preview")
end
a.hp = 0
assert(C.next(units) == b and C.next(units) == b, "a fallen party member does not act")

-- support: only on the player's side for those directly beside it, and only while the one who gives it stands
do
  local c = {
    traits = { [7] = { bonus = { atk = 20 } }, [8] = { bonus = { scan = 5 } } },
    species = { { base = { support = 7 } }, { base = { support = 8 } } },
  }
  local l, m, r, foe, foe2 =
    mon("l", 50, nil, 1), mon("m", 50, nil, 2), mon("r", 50, nil, 4), mon("f", 50, true, 2), mon("g", 50, true, 3)
  l.id, m.id, r.id, foe.id, foe2.id = 1, 1, 1, 1, 1
  local all = { l, m, r, foe, foe2 }
  for _, x in ipairs(all) do
    x.lends = C.lends(c, x)
  end
  C.steps(all)
  assert(Rules.stat(l, "atk") == 60 and Rules.stat(m, "atk") == 60, "side by side")
  assert(Rules.stat(r, "atk") == 40, "a gap")
  assert(Rules.stat(foe, "atk") == 40 and Rules.stat(foe2, "atk") == 40, "enemies lend each other nothing")
  r.place = 3
  C.steps(all)
  assert(Rules.stat(m, "atk") == 80, "from both sides")
  l.hp = 0
  C.steps(all)
  assert(Rules.stat(m, "atk") == 60, "one is down")
  C.clear(all)
  assert(Rules.stat(m, "atk") == 40)
  assert(next(C.lends(c, { id = 2 })) == nil, "a trait that is no support")
end

-- a stat change lasts as many own turns as the skill says and counts from the base value
a, b = mon("a", 50), mon("b", 50, true)
C.use(a, sk({ kind = 1, own = true, turns = 2, effects = { { type = 5, percent = true, value = 50 } } }), { a }, yes)
assert(Rules.stat(a, "atk") == 60)
C.beginTurn(a, yes)
C.beginTurn(a, yes)
assert(Rules.stat(a, "atk") == 60, "two turns")
C.beginTurn(a, yes)
assert(Rules.stat(a, "atk") == 40, "over")

-- sleep: no turn, a hit wakes
local sleep = sk({ kind = 1, turns = 2, effects = { { type = 0x0E, value = 900 } } })
C.use(a, sleep, { b }, no)
assert(not b.status, "missed")
C.use(a, sleep, { b }, yes)
assert(b.status.id == C.SLEEP and C.beginTurn(b, yes) == "asleep")
local hit = sk({ effects = { { type = 1, value = 3 } } })
C.use(a, hit, { b }, yes)
assert(b.hp < 100 and not b.status, "woken")

-- poison: a tenth of the full HP
C.use(a, sk({ kind = 1, turns = 1, effects = { { type = 0x0C, value = 900 } } }), { a }, yes)
a.hp = 5
assert(C.endTurn(a) == 10 and a.hp == 0 and a.loyalty == Rules.loyalty - 5)

-- reviving finds the fallen only, then heals
b = mon("b", 50, false, 4)
local up = sk({
  kind = 2,
  own = true,
  all = true,
  targets = 31,
  effects = { { type = 0x12, value = 999 }, { type = 0x10, percent = true, value = 50 } },
})
local r = C.reach({ a, b }, up)
assert(#r == 1 and r[1] == a)
C.use(b, up, r, yes)
assert(a.hp == 50, "half of the HP")

-- instant knock-out, stagger, thrown back damage, SP cost, several hits
b = mon("b", 50, true)
b.clock, b.step = 100, 40
C.use(a, sk({ sp = 7, stagger = 30, hits = 2, effects = { { type = 1, value = 3 } } }), { b }, yes)
assert(a.sp == 43 and b.status.id == C.STAGGER and b.clock == 140)
b.mods = { counter = { add = 50, turns = 1 } }
local before = a.hp
local res = C.use(a, hit, { b }, yes)
assert(#res == 2 and before - a.hp == math.floor(res[1].damage / 2))
C.use(a, sk({ turns = 3, effects = { { type = 1, value = 3 }, { type = 0x0A, value = 70 } } }), { b }, yes)
assert(b.hp == 0)

-- a boss on three places: every part is hit with its own defence, one has the HP and the status, all have turns
local boss = mon("boss", 50, true, 3)
boss.hp, boss.stats.hp = 1000, 1000
local left, right = mon("left", 100, true, 2), mon("right", 50, true, 4)
left.main, right.main, left.hp, right.hp, right.stats.def = boss, boss, -1, -1, 60
boss.parts = { [2] = left, [4] = right }
a = mon("a", 50)
local three = sk({ targets = 14, effects = { { type = 1, value = 30 } } })
local got3 = C.reach({ boss }, three, boss)
assert(#got3 == 3 and #C.whole(got3) == 1 and C.whole(got3)[1] == boss)
-- one aims at each part, from the left to the right, at first at the one with the HP; a hit there meets that part's
-- defence only
do
  local small, gone = mon("small", 50, true, 5), mon("gone", 50, true, 1)
  gone.hp = 0
  local list, at = C.aims({ gone, boss, small })
  assert(#list == 4 and list[1] == left and list[2] == boss and list[3] == right and list[4] == small and at == 2)
  local one = C.reach({ boss, small }, sk({ effects = { { type = 1, value = 30 } } }), right)
  assert(#one == 1 and one[1] == right and one.one)
  local fallen = boss.hp
  boss.hp = 0
  assert(#C.aims({ boss, small }) == 1)
  boss.hp = fallen
  -- a skill for several places is moved as a whole, stays on the field, begins where the most stand and may have an
  -- empty place in its middle
  local function foe(place) return { place = place, hp = 1, enemy = true, stats = { hp = 1 } } end
  local function show(side, skill)
    local l, from = C.places(side, skill)
    local o = {}
    for i, t in ipairs(l) do
      local c, s = C.covers(skill, t), ""
      for p = 1, 5 do
        if c[p] then s = s .. p end
      end
      o[i] = (i == from and "*" or "") .. s
    end
    return table.concat(o, " "), l
  end
  local p2, p4 = foe(2), foe(4)
  local s, l = show({ p2, p4 }, { targets = 14 })
  assert(
    s == "123 *234 345"
      and l[2].place == 3
      and l[2].over
      and #C.reach({ p2, p4 }, { targets = 14, effects = {} }, l[2]) == 2,
    s
  )
  assert(l[1] == p2 and l[3] == p4, "whoever stands in the middle is the target")
  s = show({ foe(1), foe(5) }, { targets = 4 })
  assert(s == "*1 5", s)
  s = show({ foe(3), foe(4) }, { targets = 6 })
  assert(s == "23 *34 45", s)
  s = show({ foe(1), foe(5) }, { targets = 31 })
  assert(s == "*12345", s)
  s = show({ foe(1), foe(2) }, { targets = 21, all = true })
  assert(s == "*135", s)
  s = show({ foe(2) }, { targets = 21, all = true })
  assert(s == "", "it would reach nobody")
  assert(
    C.aimOn({ p2, l[2], p4 }, { targets = 14 }, p4) == 3
      and C.aimOn({ p2, l[2] }, { targets = 14 }, p4) == 2
      and C.aimOn({ p2 }, nil, p4) == nil
  )
end
res = C.use(a, three, got3, yes)
assert(#res == 3 and res[1].who == boss and res[3].who == boss)
assert(boss.hp == 1000 - res[1].damage - res[2].damage - res[3].damage and left.hp == -1)
assert(
  math.min(res[1].damage, res[2].damage, res[3].damage) < math.max(res[1].damage, res[2].damage, res[3].damage),
  "the right part takes less"
)
C.use(a, sk({ kind = 1, turns = 1, targets = 14, effects = { { type = 6, value = -5 } } }), got3, yes)
assert(boss.mods.def.add == -5 and left.mods.def.add == -5 and right.mods.def.add == -5)
C.beginTurn(left, yes)
assert(left.mods.def.turns == 1)
C.beginTurn(boss, yes)
assert(left.mods.def.turns == 0, "counted on the turns of the main part")
C.use(a, sk({ kind = 1, turns = 1, effects = { { type = 0x0C, value = 900 } } }), { left }, yes)
assert(boss.status.id == C.POISON and not left.status)
assert(not C.endTurn(left) and C.endTurn(boss) == 100)
do
  local all, n = { boss, left, right }, { boss = 0, left = 0, right = 0 }
  C.clear(all)
  for _, m in ipairs(C.preview(all, 3)) do
    assert(m == boss, "shown as one")
  end
  for _ = 1, 40 do
    local m = C.next(all)
    n[m.name] = n[m.name] + 1
  end
  assert(n.left == 20 and n.boss == 10 and n.right == 10)
  local hp = boss.hp
  boss.hp = 0
  assert(C.next(all) == nil and #C.reach({ boss }, three, boss) == 1)
  boss.hp = hp
end

-- the level of the target does not matter for the chance to hit
do
  local x, y = mon("x", 50), mon("y", 50, true)
  y.level = 90
  local function at(v)
    return function(n) return n == 1000 and v or 1 end
  end
  assert(Rules.damage(x, y, hit, 3, at(989)) and Rules.damage(x, y, hit, 3, at(1000)) == nil)
end

-- Damage against the program: made-up fighters and skills, their results worked out by its own routine (DS 0x0224D8D4,
-- run outside the game)
do
  -- level, atk, spirit of the attacker; def, spirit, resistance, eva of the target; element, power, critical, added
  -- damage; rolls of 1000, 100, 11; result
  local list = {
    { 45, 186, 87, 330, 418, 906, 2, 7, 89, 16, 0, 92, 63, 5, 1 },
    { 47, 338, 361, 670, 651, 526, 7, 7, 52, 40, 0, 37, 54, 8, 1 },
    { 76, 582, 208, 298, 459, 591, 6, 7, 12, 20, 20, 502, 35, 3, 296 },
    { 64, 25, 652, 456, 75, 899, 4, 2, 77, 33, 0, 154, 24, 10, 299 },
    { 9, 699, 69, 123, 221, 564, 1, 5, 101, 29, 0, 140, 93, 6, 1214 },
    { 47, 201, 570, 294, 251, 500, 7, 0, 121, 8, 22, 464, 100, 11, 974 },
    { 5, 204, 115, 259, 387, 500, 3, 0, 76, 13, 0, 589, 4, 8, 1 },
    { 94, 631, 172, 367, 288, 544, 3, 3, 96, 27, 0, 829, 32, 11, 1103 },
    { 52, 18, 413, 601, 625, 500, 4, 0, 174, 29, 39, 388, 23, 11, 1 },
    { 81, 78, 367, 580, 534, 1090, 3, 7, 133, 6, 0, 55, 21, 7, 1 },
    { 56, 486, 83, 459, 587, 500, 1, 0, 6, 18, 8, 429, 30, 9, 15 },
    { 40, 665, 311, 613, 368, 500, 4, 0, 9, 31, 0, 121, 53, 9, 227 },
  }
  for i, v in ipairs(list) do
    local x, y = mon("x", 50), mon("y", 50, true)
    x.level, x.stats.atk, x.stats.spirit, x.gear = v[1], v[2], v[3], { damage = v[11] }
    y.stats.def, y.stats.spirit, y.resist, y.eva = v[4], v[5], { v[6], v[6], v[6], v[6], v[6], v[6], v[6] }, v[7]
    local k = sk({})
    k.element, k.crit = v[8], v[10]
    local at = 11
    local got = Rules.damage(x, y, k, v[9], function()
      at = at + 1
      return v[at]
    end)
    assert(got == v[15], ("damage %d: %s, the program has %d"):format(i, tostring(got), v[15]))
  end
end

-- the last change of a stat is the one whose turns are counted, an earlier one of another kind stays
do
  local x = mon("x", 50)
  local function change(type, value)
    C.use(x, sk({ kind = 1, own = true, turns = 1, effects = { { type = type, value = value } } }), { x }, yes)
  end
  change(5, 10)
  change(6, 7)
  for _ = 1, 4 do
    C.beginTurn(x, yes)
  end
  assert(Rules.stat(x, "atk") == 50 and Rules.stat(x, "def") == 20)
  change(5, 3)
  assert(Rules.stat(x, "atk") == 43)
  x.mods.counter = { add = 50, turns = 3 }
  change(6, 7)
  assert(not x.mods.counter, "striking back ends with the next change")
end

-- what comes back to an attacker comes after all hits; a part of a boss that is not the one with the HP gives nothing
-- to drain and costs 1
do
  local x, k = mon("x", 50), sk({ targets = 14, effects = { { type = 1, value = 30 }, { type = 2, value = 50 } } })
  x.hp = 50
  boss.hp = 1000
  local list = C.use(x, k, { left }, yes)
  assert(list[1].damage > 1 and x.hp == 49)
  list = C.use(x, k, { boss }, yes)
  assert(x.hp == math.min(100, 49 + math.floor(list[1].damage / 2)))
  x.hp = 50
  C.use(x, sk({ effects = { { type = 2, value = 40 } } }), { boss }, yes)
  assert(x.hp > 50, "a skill that only drains is an attack as well")
end

-- a boss is asleep: only a hit on the part with the HP wakes it
do
  boss.hp, boss.status = 1000, { id = C.SLEEP, turns = 3 }
  C.use(a, hit, { left }, yes)
  assert(boss.status and boss.status.id == C.SLEEP)
  C.use(a, hit, { boss }, yes)
  assert(not boss.status)
end

-- a change of speed leaves the next turn where it is
do
  local x, y = mon("x", 100), mon("y", 100, true)
  C.steps({ x, y })
  local was = x.clock
  x.mods = { spd = { add = 100, turns = 3 } }
  C.steps({ x, y })
  assert(x.clock == was and x.step == 1000)
end

-- Digivolve Disk: a skill by race and stage, without MP, stronger with its traits
do
  local content = {
    game = { disk = { first = 230 } },
    skills = {
      [236] = sk({ sp = 9, own = true, all = true, targets = 31, kind = 2, effects = { { type = 0x10, value = 10 } } }),
      [237] = sk({ effects = {} }),
    },
  }
  local s = C.diskSkill(content, 3, 1)
  assert(s.disk and s.sp == 0 and s.own and C.diskSkill(content, 3, 2).effects == content.skills[237].effects)
  local x = mon("x", 50)
  x.hp, x.gear = 10, { disk = 20 }
  C.use(x, s, { x }, yes)
  assert(x.hp == 22 and x.sp == 50)
end

-- Dawn and Dusk: sleep does not replace poison, poison replaces sleep
do
  local x = mon("x", 50)
  x.statusStays = true
  local function give(type)
    C.use(a, sk({ kind = 1, turns = 1, effects = { { type = type, value = 900 } } }), { x }, yes)
    return x.status.id
  end
  assert(give(0x0E) == C.SLEEP and give(0x0D) == C.SLEEP and give(0x0C) == C.POISON and give(0x0E) == C.POISON)
end

-- Dawn and Dusk, compared with the original damage routine (0x02248DDC) in an interpreter
do
  local function dawn(name, spd, enemy, place)
    local m = mon(name, spd, enemy, place)
    m.affinity, m.statusStays = {}, true
    return m
  end
  local strike = { type = 1, value = 3 }
  -- a skill for one place goes on to the next one standing when its target has fallen, one for several does not
  local function hits(targets)
    local x, p, q = dawn("x", 50), dawn("p", 50, true, 2), dawn("q", 50, true, 3)
    p.hp = 1
    local s = sk({ hits = 2, targets = targets, effects = { strike } })
    C.use(x, s, C.reach({ p, q }, s, p), yes, { p, q })
    return p.hp, q.hp
  end
  local p, q = hits(4)
  assert(p == 0 and q < 100, "goes on")
  p, q = hits(8 + 4)
  assert(p == 0 and q == 100, "covers a second place where nobody is")
  -- lowering all resistances is passed over in an attack; the one for Wind is noted, but its value is not
  local x, y = dawn("x", 50), dawn("y", 50, true)
  y.mods = { resist4 = { add = 141 }, counter = { add = 5, turns = 3 } }
  C.use(x, sk({ effects = { strike, { type = 0x0F, value = -50, idle = true } } }), { y }, no)
  C.use(x, sk({ turns = 3, effects = { strike, { type = 0x0F, value = -50, idle = true } } }), { y }, yes)
  assert(not y.mods.resist and y.mods.counter)
  C.use(x, sk({ turns = 3, effects = { strike, { type = 0x0F, element = 4, value = -50, void = true } } }), { y }, yes)
  assert(y.mods.resist4.add == 141 and not y.mods.counter)
  -- who sleeps wakes up after the skill has asked for its status: no paralysis, but a changed stat first lets it
  -- stagger
  local function woken(effect)
    local z = dawn("z", 50, true)
    z.status = { id = C.SLEEP, turns = 3 }
    C.use(x, sk({ stagger = 100, turns = 3, effects = { strike, effect } }), { z }, yes)
    return z.status and z.status.id
  end
  assert(woken({ type = 0x0D, value = 1000 }) == nil and woken({ type = 5, value = -5 }) == C.STAGGER)
  -- a trait against all elements does nothing against Wind; the own element makes critical hits likelier with each hit
  -- that landed
  local function hurts(element)
    local z = dawn("z", 50, true)
    z.gear = { reduce = { all = 50 }, statusResist = {} }
    return (Rules.damage(x, z, { element = element, acc = 99, crit = 0, hits = 1 }, 60, yes))
  end
  assert(hurts(4) > hurts(3))
  x.affinity = { [2] = true }
  local function crit(landed)
    return select(
      2,
      Rules.damage(
        x,
        y,
        { element = 2, acc = 99, crit = 0, hits = 1 },
        60,
        function(n) return n == 100 and 8 or 1 end,
        landed
      )
    )
  end
  assert(not crit(0) and crit(1))
end

-- wild choices follow the weights; healing when someone is weak
local s1, s2 =
  sk({ id = 1, effects = { { type = 1, value = 3 } } }), sk({ id = 2, effects = { { type = 1, value = 9 } } })
boss.skills, boss.weights = { s1, s2 }, { [1] = 25, [2] = 75 }
local two = 0
for _ = 1, 4000 do
  if C.choose(boss, { boss }, { a }, s1, math.random) == s2 then two = two + 1 end
end
assert(math.abs(two / 4000 - 0.75) < 0.04, "weights")
-- help goes to the weakest, what weakens to the strongest or where it reaches the most; fixed places only when somebody
-- is there
do
  local p, q, r2 = mon("p", 50, nil, 1), mon("q", 50, nil, 2), mon("r", 50, nil, 5)
  q.stats.atk, p.level = 90, 30
  local foe, friend = mon("f", 50, true, 1), mon("g", 50, true, 3)
  friend.stats.def = 5
  local function pick(s)
    foe.skills = { s }
    local got, t = C.choose(foe, { foe, friend }, { p, q, r2 }, hit, math.random)
    return t, got
  end
  assert(pick(sk({ kind = 1, own = true, effects = { { type = 6, value = 5 } } })) == friend)
  assert(
    pick(sk({ kind = 1, effects = { { type = 5, value = -5 } } })) == q
      and pick(sk({ kind = 1, effects = { { type = 0x0E, value = 5 } } })) == p
  )
  p.level, q.level, r2.level = 10, 20, 30 -- whoever was the highest so far stays in the draw
  local drawn = {}
  for _ = 1, 200 do
    drawn[(pick(sk({ kind = 1, effects = { { type = 0x0E, value = 5 } } })))] = true
  end
  assert(drawn[p] and drawn[q] and drawn[r2])
  for _ = 1, 20 do
    local wide = sk({ kind = 1, targets = 6, effects = { { type = 8, value = -5 } } })
    assert(#C.reach({ p, q, r2 }, wide, (pick(wide))) == 2)
  end
  assert(select(2, pick(sk({ all = true, targets = 8, effects = { { type = 1, value = 3 } } }))).targets == 8)
  assert(
    select(2, pick(sk({ all = true, targets = 4, effects = { { type = 1, value = 3 } } }))) == hit,
    "nobody in the middle"
  )
end

-- an attack on several places is never cut off at the edge, reaches over a gap, and one on two places takes either side
do
  local strike = { type = 1, value = 3 }
  local function reached(skill, side, times)
    local foe, seen = mon("f", 50, true, 1), {}
    foe.skills = { skill }
    for _ = 1, times or 400 do
      local s, t = C.choose(foe, { foe }, side, hit, math.random)
      local names = {}
      for _, m in ipairs(C.reach(side, s, t)) do
        if m.hp > 0 then names[#names + 1] = m.name end
      end
      table.sort(names)
      local key = table.concat(names)
      seen[key] = (seen[key] or 0) + 1
    end
    return seen
  end
  local three, two = sk({ targets = 14, effects = { strike } }), sk({ targets = 6, effects = { strike } })
  local p, q, r3 = mon("p", 50, nil, 1), mon("q", 50, nil, 3), mon("r", 50, nil, 2)
  local got = reached(three, { p, q })
  assert(got.pq and got.q and not got.p, "aimed at the edge it moves inwards and reaches both")
  p.place, q.place, r3.place, r3.hp = 2, 4, 3, 0
  got = reached(three, { p, q, r3 })
  assert(
    got.pq and got.p and got.q and got.pq > 60 and got.pq < 145,
    "a quarter over the gap, the others at one of them"
  )
  got = reached(two, { mon("a", 50, nil, 2), mon("b", 50, nil, 3), mon("c", 50, nil, 4) })
  assert(got.ab and got.bc and got.a and got.c, "to the left or to the right")
end

-- a heal among the usual skills: the original does the action of the turn before once more
do
  local strike = sk({ targets = 6, effects = { { type = 1, value = 3 } } })
  local p, q, foe, foe2 = mon("p", 50, nil, 2), mon("q", 50, nil, 3), mon("f", 50, true, 2), mon("g", 50, true, 5)
  local all = { p, q, foe, foe2 }
  foe.skills = { sk({ kind = 2, own = true, effects = { { type = 0x10, value = 30 } } }) }
  assert(C.choose(foe, { foe, foe2 }, { p, q }, hit, math.random) == nil)
  local last = { who = p, skill = strike, target = foe2, place = 5 }
  local who, s, t = C.again(last, all)
  assert(who == p and s == strike and t.place == 5)
  foe2.hp = 0
  assert(C.again(last, all) == nil, "nobody left there")
  last = { who = p, skill = foe.skills[1], target = q, place = 3 }
  assert(select(3, C.again(last, all)).place == 3, "a heal of the own side")
  p.hp = 0
  assert(C.again(last, all) == nil and C.again(nil, all) == nil)
end
boss.healSkill, boss.hp, boss.stats.hp = up, 30, 100
local s, t = C.choose(boss, { boss }, { a }, s1, yes)
assert(s == up and t == boss)

-- running: 75 of 106 when faster, 50 of 106 when not
local got = 0
for _ = 1, 4000 do
  if C.canRun(mon("x", 60), { mon("y", 50, true) }, math.random) then got = got + 1 end
end
assert(math.abs(got / 4000 - 75 / 106) < 0.04)
-- Moving is free and trades places; protecting covers a place until the protector acts again, but not from critical
-- hits
do
  local C, R = require("src.combat"), require("data.rules")
  local function mon(place, enemy)
    return {
      place = place,
      enemy = enemy,
      hp = 50,
      level = 10,
      loyalty = 100,
      stats = { hp = 50, atk = 100, def = 20, spirit = 20, spd = 50 },
      lends = { atk = 10 },
    }
  end
  local a, b, c, foe = mon(1), mon(2), mon(4), mon(2, true)
  local all = { a, b, c, foe }
  C.support(all)
  assert(a.support.atk == 10 and b.support.atk == 10 and not c.support)
  assert(
    C.move(all, a, 3) and a.place == 3 and b.place == 2 and a.support.atk == 20 and c.support.atk == 10,
    "an empty place"
  )
  assert(C.move(all, a, 2) and a.place == 2 and b.place == 3 and foe.place == 2, "trading; the other side stays")
  assert(not C.move(all, a, 2) and not C.move(all, a, 6) and not C.move(all, a, 0))
  C.protect(all, a, 3)
  assert(b.guarding and not a.guarding and not foe.guarding)
  C.move(all, b, 5)
  assert(not b.guarding, "it is the place that is protected")
  C.move(all, b, 3)
  local skill = { acc = 200, crit = 0, element = 0 }
  local function hit(d, crit)
    return (
      R.damage(
        foe,
        d,
        setmetatable({ crit = crit }, { __index = skill }),
        30,
        function(n) return n == 1000 and 1 or n == 11 and 6 or 50 end
      )
    )
  end
  assert(hit(b, 0) == math.floor(hit(c, 0) / 2) and hit(b, 100) == hit(c, 100))
  C.beginTurn(b, function() return 1 end)
  C.guards(all)
  assert(b.guarding)
  C.beginTurn(a, function() return 1 end)
  C.guards(all)
  assert(not b.guarding, "until the protector acts again")
end

-- Wild Digimon with traits (Dawn and Dusk): stats, then the random part of the speed, resistances and what counts
-- during the battle
do
  local St, trait = require("src.state"), require("src.rom.evolve").trait
  local traits = {
    [0] = trait(1, 30),
    trait(4, 20),
    trait(0x14, 9),
    trait(0x1B, 10),
    trait(0x31, 9999),
    trait(5, 150, { resist = { [5] = 2 }, reduce = {}, count = 8 }),
  }
  local function wild(list)
    return {
      name = "W",
      wild = {
        level = 9,
        hp = 50,
        sp = 40,
        atk = 20,
        def = 20,
        spirit = 20,
        spd = 90,
        eva = 1,
        resist = { 500, 400, 500, 500, 500, 500, 500, 500 },
        skills = {},
        weights = {},
        traits = list,
      },
    }
  end
  local content = {
    game = { elements = { 1, 2, 3, 4, 5, 6, 7, 8 } },
    traits = traits,
    species = { wild(), wild({ 0, 1, 2, 5 }), wild({ 3, 4 }) },
  }
  local function most(n) return n end
  local plain, strong, tough =
    St.newWild(content, 1, nil, most), St.newWild(content, 2, nil, most), St.newWild(content, 3, nil, most)
  assert(
    plain.stats.atk == 20 and plain.stats.spd == 99 and plain.eva == 1 and plain.resist[2] == 400 and not plain.gear
  )
  assert(
    strong.stats.atk == 50
      and strong.stats.spd == math.floor(110 * 104 / 100)
      and strong.eva == 10
      and strong.resist[2] == 550
      and strong.resist[3] == 500
  )
  assert(content.species[2].wild.resist[2] == 400 and content.species[2].wild.atk == 20, "the record stays as it is")
  assert(require("src.combat").cost(tough, { sp = 20 }) == 18 and tough.gear.immune[1] and tough.hp == 50)
end

-- Percentages of traits, as the program takes them: worked out by its own routine (DS 0x0224CE70, 0x02080740,
-- 0x0224E640, 0x02080C64)
do
  local I, trait = require("src.items"), require("src.rom.evolve").trait
  local traits = {
    [0] = trait(0x26, 20),
    trait(0x2B, 20),
    trait(0x1B, 15),
    trait(0x1B, 10),
    trait(0x2C, 20),
    trait(0x31, 0),
    trait(0x12, 120),
  }
  local function worn(...) return I.bonus({ traits = traits }, { traits = { ... } }) end
  assert(
    Rules.share(worn(2, 3), "cost", 39) == 5 + 3 and Rules.share({}, "cost", 39, 25) == 9,
    "each cuts off its own rest"
  )
  assert(C.cost({ gear = worn(2, 3) }, { sp = 39 }) == 31)
  local function hit(element, ...)
    local d = mon("d", 10, true)
    d.gear = worn(...)
    return (
      Rules.damage(
        mon("a", 10),
        d,
        { acc = 200, crit = 0, element = element },
        60,
        function(n) return n == 1000 and 1 or n == 11 and 6 or 100 end
      )
    )
  end
  local plain, fire = hit(0), hit(3)
  assert(hit(0, 0, 1) == plain, "an attack without an element is not weakened, not even by the trait against all")
  assert(
    hit(3, 0) == fire - math.floor(fire / 5) and hit(3, 0, 1) == fire - 2 * math.floor(fire / 5) and hit(4, 0) == hit(4)
  )
  -- what cannot get a status is not reported to have it, and for a skill that is no attack the second roll is not made
  local e, rolls = mon("e", 10, true), 0
  e.gear = worn(5)
  local r = C.use(
    mon("a", 10),
    sk({ kind = 1, turns = 3, effects = { { type = 0x0E, value = 900 } } }),
    { e },
    function(n)
      rolls = rolls + 1
      return 1
    end
  )
  assert(not e.status and #r == 1 and r[1].miss and rolls == 1)
  r = C.use(
    mon("a", 10),
    sk({ stagger = 90, effects = { { type = 1, value = 3 }, { type = 0x0E, value = 900 } } }),
    { e },
    function() return 2 end
  )
  for _, x in ipairs(r) do
    assert(not x.status)
  end
  e.gear = worn(6) -- protection from all counts twice against being thrown back
  C.use(mon("a", 10), sk({ stagger = 90, effects = { { type = 1, value = 3 } } }), { e }, function() return 2 end)
  assert(e.gear.statusResist[5] == 240 and not e.status)
  local h, t = mon("h", 10), mon("t", 10)
  h.gear, t.sp = worn(4), 0
  C.use(h, sk({ kind = 2, own = true, effects = { { type = 0x11, value = 30 } } }), { t }, yes)
  assert(t.sp == 36, "the trait for healing counts for MP as well")
end

-- a large boss that changes: below the share of its HP, one step after the other; a part has no HP of its own and
-- changes at once
do
  local steps = { [7] = { { 50, { "resist" } }, { 30, { "atk", "def", "spirit" } } } }
  local b = mon("b", 10, true)
  b.id, b.stats.hp, b.hp = 7, 1001, 500
  b.stats.atk, b.stats.def, b.stats.spirit, b.resist = 109, 50, 9, { 1, 2, 3, 4, 5, 6, 7, 8 }
  local n, battle = 0, {}
  local function rng(k)
    n = n + 1
    return n % k + 1
  end
  assert(
    not C.change(b, steps, battle, rng) and n == 0 and not C.change(b, nil, battle, rng),
    "500 of 1001 is not below half"
  )
  b.hp = 499
  local own = b.resist
  assert(C.change(b, steps, battle, rng) and n == 32 and battle.changes == 1 and b.stats.atk == 109 and own[1] == 1)
  local sum = 0
  for e = 1, 8 do
    sum = sum + 2 ^ b.resist[e]
  end
  assert(sum == 510, "shuffled, none lost")
  assert(not C.change(b, steps, battle, rng), "the next step waits for its own share")
  local part = mon("p", 10, true)
  part.id, part.main = 8, b
  part.stats.atk, part.stats.def, part.stats.spirit = 109, 50, 9
  assert(
    C.change(part, steps, battle, rng)
      and part.stats.atk == 119
      and part.stats.def == 55
      and part.stats.spirit == 9
      and b.stats.atk == 109
  )
  b.hp = 1
  assert(not C.change(b, steps, battle, rng), "no step is left")
end

-- checked against the routines of the originals in an instrumented melonDS (OPEN_QUESTIONS.md)
do
  local function pair(late)
    local x, y = mon("x", 50), mon("y", 50, true)
    x.gear, y.gear = { turns = 2, immune = {}, statusResist = {} }, { immune = {}, statusResist = {} }
    if late then
      x.affinity, x.statusStays, y.statusStays = {}, true, true
    end
    return x, y
  end
  local x, y = pair()
  C.use(x, sk({ kind = 1, own = true, turns = 2, effects = { { type = 5, value = 9 } } }), { x }, yes)
  C.use(x, sk({ kind = 1, turns = 2, effects = { { type = 0x0E, value = 900 } } }), { y }, yes)
  assert(x.mods.atk.turns == 2 and y.status.turns == 4, "the trait makes only a status last longer")

  -- an attack that knocks out by chance: src/fixes.lua "ko"
  local deadly = sk({ turns = 3, effects = { { type = 1, value = 3 }, { type = 0x0A, value = 70 } } })
  x, y = pair()
  C.use(x, deadly, { y }, yes, nil, { ko = false })
  assert(y.hp > 0 and y.status.id == C.FAINT, "as in the original")
  x, y = pair()
  y.gear.immune = { ko = true }
  C.use(x, deadly, { y }, rngOf(1), nil, {})
  assert(y.hp > 0 and not y.status)

  -- all resistances: src/fixes.lua "resist"
  local all = sk({ kind = 1, own = true, turns = 2, effects = { { type = 0x0F, value = 50 } } })
  local one = sk({ kind = 1, own = true, turns = 2, effects = { { type = 0x0F, element = 3, value = -20 } } })
  for _, on in ipairs({ true, false }) do
    x = pair(true)
    C.use(x, all, { x }, yes, nil, { resist = on })
    assert(Rules.resistChange(x, 1) == (on and 50 or 0) and Rules.resistChange(x, 3) == 50)
    C.use(x, one, { x }, yes, nil, { resist = on })
    assert(Rules.resistChange(x, 3) == -20 and Rules.resistChange(x, 4) == 50, "instead of its share")
    C.use(x, all, { x }, yes, nil, { resist = on })
    assert(Rules.resistChange(x, 3) == 50 and not x.mods.resist3)
  end

  -- further hits go on to the next one each time (Dawn and Dusk)
  x = pair(true)
  local side = {}
  for i = 1, 3 do
    side[i] = mon("s" .. i, 50, true, i)
    side[i].hp = 1
  end
  local hits = sk({ hits = 3, effects = { { type = 1, value = 90 } } })
  C.use(x, hits, C.reach(side, hits, side[1]), yes, side)
  assert(side[1].hp + side[2].hp + side[3].hp == 0)

  -- each hit at the place chosen for it. The second of three goes on to the choice for the third, the first of the side
  -- only comes after that
  hits.effects[1].value = 3
  for i = 1, 3 do
    side[i].hp = 60
  end
  local function at(...)
    local reach = C.reach(side, hits, side[(...)])
    reach.picks = {}
    for i, n in ipairs({ ... }) do
      reach.picks[i] = C.reach(side, hits, side[n])
    end
    return C.use(x, hits, reach, yes, side)
  end
  side[2].hp = 1
  local r = at(2, 2, 3)
  assert(C.hits(hits) == 3 and #r.strikes == 3 and side[1].hp == 60 and side[3].hp < 60 and side[2].hp == 0)
  assert(r.strikes[2].on[1] == side[3] and r.strikes[3].on[1] == side[3])
  assert(r.strikes[2].after[2].hp > side[3].hp and r.strikes[3].after[2].hp == side[3].hp, "one after the other")
  -- World DS loses the hits on one that has fallen
  x = pair(false)
  for i = 1, 3 do
    side[i].hp, side[i].statusStays = 60, nil
  end
  side[2].hp = 1
  r = at(2, 2, 1)
  assert(#r.strikes == 2 and side[1].hp < 60 and side[3].hp == 60 and r.strikes[2].on[1] == side[1])

  -- an attack in the place of the healing skill is never used
  local w, friend = mon("w", 50, true, 1), mon("v", 50, true, 2)
  friend.hp, w.healSkill = 1, sk({ id = 9, effects = { { type = 1, value = 3 } } })
  assert(C.choose(w, { w, friend }, { x }, deadly, rngOf(1e9)) == deadly)
  w.healSkill = sk({ id = 9, kind = 2, own = true, targets = 14, effects = { { type = 0x10, value = 3 } } })
  friend.place = 5
  local skill, target = C.choose(w, { w, friend }, { x }, deadly, yes)
  assert(skill == w.healSkill and target.place == 4, "it moves inwards")

  -- a skill that stands there twice counts once with the weight of both
  local s1, s2 = sk({ id = 1 }), sk({ id = 2 })
  w.healSkill, w.skills, w.weights = nil, { s1, s2, s2 }, { 60, 40 }
  local of
  C.choose(w, { w }, { x }, deadly, function(m)
    of = of or m
    return 1
  end)
  assert(of == 100)

  -- those that are down count for the steps, and two never have the same clock in Dawn and Dusk
  local slow, fast = mon("slow", 10, true), mon("fast", 100)
  slow.hp = 0
  C.steps({ slow, fast })
  assert(fast.step == 4081, "as five times as fast, not 2000")
  x, y = pair(true)
  assert(C.next({ x, y }) == x and x.clock == 8000 and y.clock == 4001)
end
-- those who wait: their clocks run and their speed counts, but their turns pass; who comes in keeps its clock
do
  local x, y, foe = mon("x", 100, nil, 2), mon("y", 100, nil, 3), mon("f", 100, true)
  local w, slow = mon("w", 50), mon("slow", 10)
  local all = { x, y, foe }
  all.reserve = { w, slow, { egg = 1 } }
  local plan2 = C.preview(all, 4)
  for i = 1, 4 do
    local m = C.next(all)
    assert(m ~= w and m ~= slow and (i == 1 or #plan2 == 0 or m == plan2[i]), "a turn for one that waits")
  end
  assert(x.step == 4081 and slow.step == 20000, "the slowest counts though it waits: five times as fast at most")
  local clock = w.clock
  assert(clock > w.step, "its clock ran on")
  x.hp, x.protects = 0, 3
  C.guards(all)
  assert(y.guarding)
  all.reserve[1] = x
  w.place, x.place = 2, nil
  C.replace(nil, all, x, w)
  assert(all[1] == w and w.clock == clock and not y.guarding)
  local seen
  for _, m in ipairs(C.preview(all, 6)) do
    seen = seen or m == w
    assert(m ~= x and m ~= slow)
  end
  assert(seen, "it is in the order at once")
  w.clock, y.clock, foe.clock = 1, 5, 5
  assert(C.next(all) == w, "it acts when its own clock says so")
end

print("combat tests passed")
