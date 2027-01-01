-- Farms with invented tables: luajit tests/test_farm.lua
package.path = "./?.lua;" .. package.path
local Bytes = require("src.rom.bytes")
local Reader = require("src.rom.farm")
local F, St, E, Q = require("src.farm"), require("src.state"), require("src.evolve"), require("src.quests")
local function w(...)
  local o = {}
  for _, v in ipairs({ ... }) do
    v = v % 65536
    o[#o + 1] = string.char(v % 256, math.floor(v / 256))
  end
  return table.concat(o)
end

local function b(...)
  local o = {}
  for _, v in ipairs({ ... }) do
    o[#o + 1] = string.char(v % 256)
  end
  return table.concat(o)
end

-- reader: two farm types, one kind of goods, two trainings, one map
local t0 = w(100, 90, 80, 70, 60, 50, 40, 30)
  .. b(2, 3, -1, -1, -1)
  .. b(1, 2, -1, -1, -1)
  .. b(9, 0)
  .. w(5, 6, 7, -1, -1)
  .. w(50, 60, -1, -1, -1)
  .. b(0, 1, -1, -1, -1, 0)
  .. w(8, 8)
local t1 = w(150, 0, 0, 0, 0, 0, 0, 0)
  .. b(1, -1, -1, -1, -1)
  .. b(1, -1, -1, -1, -1)
  .. b(1, 0)
  .. w(9, -1, -1, -1, -1)
  .. w(10, -1, -1, -1, -1)
  .. b(2, -1, -1, -1, -1, 0)
  .. w(0, 2)
assert(#t0 == 58 and #t1 == 58)
local good = w(3, 402, 12, 1, 70, 80, 250, 120, 3, 544, -1, -1)
  .. w(5, 449, 20, 5, 100, 999, 0, 125, 3, 544, 545, -1)
  .. w(0, 449, 29, 2, 100, 999, 0, 130, 3, -1, -1, -1)
local training = b(12, 100, 13, 0)
  .. w(1)
  .. b(50, 0)
  .. w(999)
  .. b(2, 0)
  .. b(20, 100, 3, 0)
  .. w(10)
  .. b(70, 0)
  .. w(999)
  .. b(0, 0)
local map = w(7, 0) .. w(1, 2):rep(8) .. w(3, 4):rep(8) .. w(8, 9)
local ov = t0 .. t1 .. good .. training .. map .. w(1, 5, 10, 20, 50, 20) .. w(359, 115, 398, 135)
local function d(...)
  local o = {}
  for _, v in ipairs({ ... }) do
    o[#o + 1] = w(v % 65536, math.floor(v / 65536))
  end
  return table.concat(o)
end
local prices, levels = d(1000, 2000, 0, 0, 0, 0, 0, 0, 0, 70000, 11, 12), d(0, 300, 0, 0, 0, 0, 0, 0, 0, 0)
local offers = (b(9, 0, -1) .. b(0):rep(9)):rep(6)
local pool = w(0)
local rom = prices .. levels .. offers .. pool
local at = 1000
local cfg = {
  types = { address = at, count = 2, names = 0 },
  goods = { address = at + 116, count = 1, names = 1, text = 1, effect = 2, first = 399, none = 449 },
  trainings = { address = at + 188, count = 2, names = 2, text = 3, show = at + 296 },
  maps = { address = at + 212, count = 1 },
  foodByStage = at + 284,
  offers = #prices + #levels,
  prices = 0,
  packs = { [9] = 10 },
  renovate = { size = #prices, exp = #prices, food = #prices },
  pools = {},
}
for i = 0, 5 do
  cfg.pools[i] = { #rom - 2, 1 }
end
local farm = Reader.load(
  Bytes.new(rom),
  function(a) return a end,
  Bytes.new(ov),
  at,
  cfg,
  function(t, i) return "n" .. t .. i end,
  function(i) return "row" .. i end,
  function(f, i) return "t" .. f .. i end
)
local a, c = farm.types[0], farm.types[1]
assert(
  a.rate[7] == 30
    and #a.digimon == 2
    and a.goods[2] == 2
    and a.race == "all"
    and #a.exp == 3
    and #a.food == 2
    and a.picture[2] == 1
    and a.good == nil
)
assert(
  a.name == "row0" and a.price == 1000 and a.renovate.size[2] == 300 and c.race == 0 and c.good == 0 and c.bad == 2
)
local g = farm.goods[0]
assert(
  g.name == "n10"
    and g.category == 3
    and g.levels[1].days == 3
    and g.levels[1].training == 3
    and g.levels[1].effect.what == "atk"
    and g.levels[1].effect.chance == 70
)
assert(
  g.levels[2].effect.what == "rate"
    and g.levels[2].effect.race == 0
    and g.levels[2].training == nil
    and #g.levels[2].sprites == 2
)
assert(g.levels[3].days == nil and g.levels[3].effect.element == 4 and g.levels[3].text == "t22")
assert(
  farm.trainings[0].stress == 12
    and farm.trainings[0].effect.what == "def"
    and farm.trainings[1].effect.race == 0
    and farm.trainings[1].effect.value == 10
    and farm.trainings[0].show.picture == 359
    and farm.trainings[0].show.at == 2
    and farm.trainings[1].show.sound == 135
)
assert(
  farm.maps[7].goods[8][2] == 4
    and farm.maps[7].other[2] == 9
    and farm.scenes == nil
    and farm.maps[7].digimon[1][1] == 1
    and farm.foodByStage[4] == 50
)
assert(farm.packs[9].price == 70000 and #farm.offers[3] == 2 and farm.offers[0][1] == 9 and farm.pools[5][1] == 0)
for k = 0, 93 do
  assert(Reader.effect(k, 1, 1, 1).what)
end

-- rules
local function lv(e, days, tr) return { days = days, training = tr, effect = e, price = 100, sell = 50, sprites = {} } end
local function goods(id, e, tr)
  return { id = id, name = "g" .. id, levels = { lv(e, 2, tr), lv(e, 3, tr), lv(e, nil, tr) } }
end

local function eff(what, value, chance, more)
  local e = { what = what, value = value, chance = chance or 100, max = 999 }
  for k, v in pairs(more or {}) do
    e[k] = v
  end
  return e
end
local rates = { [0] = 100, 150, 100, 100, 100, 100, 100, 100 }
local content = {
  count = 3,
  species = {},
  traits = {},
  skills = {},
  evolve = { up = {}, scan = { [0] = { atk = 0, def = 0, spirit = 0, spd = 0, hp = 0, sp = 0, aptitude = 0 } } },
  game = {
    id = "x",
    starters = {},
    evolve = { convertAt = 100, maxScan = 999, maxAll = 99999, maxTraits = 4 },
    farm = {
      max = 4,
      places = 8,
      carry = 5,
      day = 100,
      battle = 40,
      hungry = 9,
      rest = 30,
      hunger = 10,
      lonely = { days = 4, friendship = 2 },
      slower = 20,
      talk = { stress = 15, friendship = 4 },
      maxStress = 100,
      onSale = 2,
    },
    quests = { count = 0, flags = {}, progress = {}, stages = { { 1, 0 }, { 99, 1 } } },
  },
  farm = {
    foodByStage = { [0] = 10, 50, 100, 200, 500, 200 },
    packs = { [9] = { kg = 10, price = 80 } },
    offers = { [0] = { 9 }, { 9, 1 }, { 9, 1 }, { 9, 1 }, { 9, 1 }, { 9, 1 } },
    pools = { [0] = { 0, 1 }, { 2 }, {}, {}, {}, {} },
    types = {
      [0] = {
        id = 0,
        rate = rates,
        digimon = { 2, 4 },
        goods = { 2, 3 },
        race = "all",
        exp = { 2, 10 },
        food = { 50, 100 },
        picture = { 0 },
        price = 1000,
        renovate = { size = { [2] = 700 }, exp = { [2] = 900 }, food = { [2] = 300 } },
      },
      {
        id = 1,
        rate = rates,
        digimon = { 1 },
        goods = { 1 },
        race = 1,
        exp = { 30 },
        food = { 0 },
        picture = { 1 },
        price = 2000,
        renovate = { size = {}, exp = {}, food = {} },
      },
    },
    goods = {
      [0] = goods(0, eff("atk", 2, 50, { max = 80 }), 0),
      goods(1, eff("rate", 15, 100, { race = 1 })),
      goods(2, eff("exp", 5, 100, { race = 0 })),
      goods(3, eff("food", 1000)),
      goods(4, eff("resist", 3, 100, { element = 4 })),
    },
    trainings = {
      [0] = { id = 0, stress = 40, effect = eff("aptitude", 1) },
      { id = 1, stress = 7, effect = eff("exp", 50, 100, { race = 1 }) },
    },
  },
}
for i = 0, 2 do
  content.species[i] = {
    id = i,
    name = "s" .. i,
    evolutions = {},
    base = { level = 5, statType = 0, growth = 0, race = i % 2, aptitude = 20, skills = {}, personalities = 1 },
  }
end
local yes, no = function() return 1 end, function(n) return n end

local s = St.new(content, true)
assert(#s.farms == 1 and s.farms[1].type == 0 and #s.farm == 0 and #s.party == 3, "a farm to begin with")
s.reserve = { St.newMon(content, 0), St.newMon(content, 1), St.newMon(content, 2) }
local m, where = St.join(s, content, 0)
assert(where == "farm" and m.farm == 1)
local n = St.join(s, content, 1)
assert(n.farm == 1 and F.room(s, content, 1) == 0)
local wait = St.join(s, content, 1)
assert(wait and wait.farm == nil, "no room: it waits")
s.scan[0] = 100
local none, why = E.convert(s, content, 0)
assert(not none and why == "full" and s.scan[0] == 100)
assert(not St.swap(s, s.reserve[1], nil, "farm", content), "nor for one of the reserve")
local r1 = s.reserve[1]
assert(St.swap(s, r1, n, nil, content) and r1.farm == 1 and n.farm == nil)
St.swap(s, n, r1, nil, content)
assert(n.farm == 1)

-- goods, rate, food, EXP; all grow slower while the food would not last another day
s.food = 5
assert(F.short(s, content) and F.rate(s, content, 1, 1) == 130)
s.food = 1000
assert(not F.short(s, content) and F.rate(s, content, 1, 1) == 150)
s.money = 100000
local ok, good1 = F.buyGood(s, content, 1)
assert(ok and s.money == 99900 and good1.left == 2 and good1.farm == nil)
assert(
  F.put(s, content, good1, 1)
    and good1.place == 1
    and F.rate(s, content, 1, 1) == 165
    and F.rate(s, content, 1, 0) == 100
)
local _, atk = F.buyGood(s, content, 0)
assert(F.put(s, content, atk, 1) and atk.place == 2)
local _, extra = F.buyGood(s, content, 2)
assert(not F.put(s, content, extra, 1), "two fit")
assert(F.places(s, content, 1) == 2, "places for goods")
assert(F.memory(s, content, 1) == nil, "no memory on the farms of World DS")
assert(F.put(s, content, atk, 1, 2) and not F.put(s, content, atk, 1, 1))
F.take(good1)
assert(F.put(s, content, extra, 1))
local x = F.exp(s, content, 1, 1)
assert(x[0] == math.floor(7 * 1.5) and x[3] == 3)
F.gain(s, content, 3)
F.gain(s, content, 4)
assert(not F.buyGood(s, content, 0) and #s.goods == 5, "as many as one can own")
local eat, yield = F.food(s, content)
assert(eat == 60 and yield == 50)

-- a day without enough food, then with enough
s.food = 5
m.stress, n.stress = 50, 50
local power = m.stats.atk
local rep = F.day(s, content, no)
assert(
  rep.hungry and s.food == 0 and not s.flags[9] and m.stress == 50 and m.loyalty == 23 and m.stats.atk == power,
  "hungry"
)
assert(m.raceExp[0] == math.floor(7 * 0.8) and n.raceExp[0] == math.floor(7 * 1.3), "slower growth after a hungry day")
assert(rep.digimon[1].m == m and rep.digimon[1].exp[0] == 5 and atk.age == 1 and atk.left == 1 and good1.age == 0)
s.food = 1000
rep = F.day(s, content, yes)
assert(
  rep.day == 2 and s.farmDays == 2 and rep.before == 1000 and rep.farms[1].yield == 50 and rep.farms[1].eaten == 60,
  "the report counts days and food"
)
local fed = 0
for _, n in pairs(rep.farms[1].stages) do
  fed = fed + n
end
assert(fed == 60)
assert(
  rep.digimon[1].farm == 1
    and rep.digimon[1].was.stats.atk == power
    and rep.digimon[1].now.stats.atk == power + 2
    and rep.digimon[1].rate,
  "before and after"
)
assert(
  not rep.hungry
    and s.food == 990
    and not s.flags[9]
    and m.stress == 20
    and m.loyalty == 23
    and m.stats.atk == power + 2
)
assert(rep.digimon[1].changes[1].what == "atk" and rep.digimon[1].changes[1].to == rep.digimon[1].changes[1].from + 2)
assert(#rep.goods == 2 and atk.level == 2 and atk.left == 3, "goods grow")
F.greet(s, content, n)
assert(n.loyalty == 27 and n.stress == 5 and not F.greet(s, content, n))
F.day(s, content, no)
F.day(s, content, no)
assert(m.loyalty == 21 and n.loyalty == 27 and n.alone == 1, "four days without a word")
for _ = 1, 40 do
  F.day(s, content, no)
end
assert(F.day(s, content, no) and atk.level == 3 and atk.left == nil and atk.age == 45)

-- training
s.food, m.stress, m.level, m.exp, s.points = 1000, 30, 5, 0, 0
assert(#F.trainings(s, content, 1) == 1)
local done, got = F.train(s, content, m, 0, yes)
assert(done and got.what == "aptitude" and got.to == 21 and m.stress == 70 and m.trained and s.points == 14)
done, why = F.train(s, content, m, 0, yes)
assert(not done and why == "stress")
m.stress = 0
local outcome
done, got, _, outcome = F.train(s, content, m, 0, no)
assert(done and got ~= nil and outcome == 3, "certain")
do -- without luck nothing changes, but the stress stays; at its best already it still went well, and only then the
  -- Digimon that asked for a training has had it
  local t, trained, called = content.farm.trainings[0].effect, Q.trained, 0
  Q.trained = function() called = called + 1 end
  m.stress, t.chance = 0, 50
  done, got, _, outcome = F.train(s, content, m, 0, no)
  assert(done and got == nil and outcome == 2 and m.stress == 40 and called == 0)
  m.stress = 0
  local most, was = t.max, m.aptitude
  t.chance, t.max = 100, was
  done, got, _, outcome = F.train(s, content, m, 0, yes)
  assert(done and got.what == "aptitude" and got.from == was and got.to == was and outcome == 3 and called == 1)
  t.max, Q.trained, m.stress = most, trained, 40
end
done, why = F.train(s, content, m, 1, yes)
assert(not done and why == "none")
done, why = F.train(s, content, wait, 0, yes)
assert(not done and why == "farm")
s.points = 0
assert(F.grow(s, content, m, { [0] = 40 + 46 }) == 2 and s.points == 3 + 4, "points for levels")
F.take(extra)
assert(F.put(s, content, s.goods[5], 1))
F.day(s, content, yes)
assert(m.resist[4] == 503 and m.resistOwn[4] == 3 and content.species[0].base.resist == nil)

-- the service
s.rank, s.money = 1, 5000
local list = F.offers(s, content)
assert(#list == 2 and list[1].food == 10 and list[2].type == 1 and list[2].price == 2000)
assert(
  F.buy(s, content, list[2]) and s.money == 3000 and #s.farms == 2 and wait.farm == 2,
  "the one that waited moves in"
)
s.food = 0
assert(F.buy(s, content, list[1]) and s.food == 10 and s.money == 2920)
local ren = F.renovations(s, content, 1)
assert(
  ren[1].price == 700
    and ren[1].now.digimon == 2
    and ren[1].next.goods == 3
    and F.renovations(s, content, 2)[1].price == nil
)
assert(F.sell(s, content, 1) == false and select(2, F.sell(s, content, 2)) == "room")
assert(
  F.renovate(s, content, 1, "size")
    and s.farms[1].digimon == 2
    and s.farms[1].goods == 2
    and s.farms[1].picture == 1
    and s.farms[1].spent == 700
)
assert(select(2, F.renovate(s, content, 1, "size")) == "best")
F.take(good1)
assert(F.put(s, content, good1, 2))
assert(
  F.worth(s, content, 2) == 1000
    and F.sell(s, content, 2)
    and #s.farms == 1
    and wait.farm == 1
    and good1.farm == nil
    and s.money == 3220
)
for _ = 1, 3 do
  assert(F.add(s, content, 1))
end
assert(F.add(s, content, 1) == nil, "four at most")
assert(#F.draw(s, content, yes) == 2)

-- time, saving, conditions of favours
assert(not F.pass(s, content, 60) and F.pass(s, content, 40))
F.day(s, content, no)
assert(s.dayTime == 0)

-- what they do by themselves
do
  local fc = content.game.farm
  fc.day, fc.battle = 80, 25
  fc.events = {
    period = 10,
    angry = 10,
    unhappy = 20,
    anger = 38,
    thanks = 3,
    chances = { [0] = { 0, 3, 6, 9 }, { 30, 33, 36, 39 }, { 60, 63, 66, 69 } },
    goods = { bond = 83, thanks = 84, nap = 85, rest = 86, find = 87, food = 91, unhappy = 92, angry = 93 },
  }
  for id, e in pairs({
    [83] = eff("loyalty", 10),
    [84] = eff("loyalty", 30),
    [85] = eff("stress", -50),
    [86] = eff("stress", -100),
    [87] = eff("money", 100),
    [88] = eff("money", 1000),
    [89] = eff("money", 10000),
    [91] = eff("event", 0, 100, { kind = 37 }),
    [92] = eff("event", 0, 100, { kind = 37 }),
    [93] = eff("event", 5, 50, { kind = 38 }),
  }) do
    content.farm.goods[id] = goods(id, e)
  end
  local z = St.new(content, true)
  z.food, z.money, z.reserve = 1000, 0, {}
  local a = St.join(z, content, 0)
  a.farm, a.loyalty, a.stress = 1, 50, 60
  z.farm = { a }
  local function rolls(...)
    local l, k = { ... }, 0
    return function(n)
      k = k + 1
      assert(l[k] and l[k] <= n, "one roll too many")
      return l[k]
    end
  end
  -- time: a deed at every eighth, also at the end of the day, which is over with the next step
  local over, d = F.pass(z, content, 9, rolls())
  assert(not over and not d)
  over, d = F.pass(z, content, 1, rolls(1, 9))
  assert(z.dayTime == 10 and d.good == 87 and d.kind == "money" and z.money == 100 and z.deeds[1] == d)
  z.dayTime = 79
  over, d = F.pass(z, content, 1, rolls(1, 9))
  assert(not over and d and z.dayTime == 80 and z.money == 200)
  over, d = F.pass(z, content, 1, rolls())
  assert(over and not d and z.dayTime == 80)
  z.dayTime = 79
  over, d = F.pass(z, content, 1, rolls(1, 100))
  assert(over and not d, "nobody did anything")
  -- a battle stops at the next eighth, the rest is lost; the turn comes afterwards, but not at the end of the day
  local fight = content.game.farm.battle
  content.game.farm.battle, z.dayTime = 25, 9
  F.fought(z, content, rolls())
  assert(z.dayTime == 10 and z.due)
  over, d = F.pass(z, content, 1, rolls(1, 9))
  assert(not over and d and z.dayTime == 10 and not z.due and z.money == 300)
  F.fought(z, content, rolls())
  assert(z.dayTime == 10 and z.due, "right at an eighth it takes no time, but brings a turn")
  z.due, z.dayTime = nil, 75
  F.fought(z, content, rolls())
  assert(z.dayTime == 80 and not z.due and F.pass(z, content, 1, rolls()))
  content.game.farm.battle, z.dayTime = 3, 12
  F.fought(z, content, rolls())
  assert(z.dayTime == 15 and not z.due)
  -- a battle before the first field step with a farm
  local was = z.dayTime
  z.dayTime = nil
  F.fought(z, content)
  local first, nothing = F.pass(z, content, 1, rolls(1, 100))
  assert(not first and not nothing and z.dayTime == 0 and not z.due)
  z.dayTime = was
  content.game.farm.battle, z.money, z.deeds = fight, 100, { d }
  a.loyalty, a.told = 9, 9
  assert(F.turn(z, content, 1, rolls(1, 100)) == nil, "it has complained in a talk")
  a.loyalty, a.told = 50, nil
  -- which: friendship, rest, finds by rank, nothing
  local function turn(...) return F.turn(z, content, 1, rolls(...)) end
  d = turn(1, 3)
  assert(d.good == 83 and a.loyalty == 60 and d.outcome == 3 and d.changes[1].to == 60)
  z.rank = 3
  assert(
    turn(1, 1).good == 84 and a.loyalty == 90 and turn(1, 6).good == 86 and a.stress == 0 and turn(1, 9).good == 88
  )
  z.rank = 4
  assert(turn(1, 9).good == 89 and z.money == 11100 and turn(1, 10) == nil)
  -- the goods there: at once, with their luck; growth counts at the end of the day
  z.goods = { { kind = 0, level = 1, farm = 1, place = 1, age = 0 } }
  local before = a.stats.atk
  d = turn(1, 30, 1, 50)
  assert(d.good == 0 and d.outcome == 3 and a.stats.atk == before + 2 and d.changes[1].what == "atk")
  d = turn(1, 1, 1, 51)
  assert(d.outcome == 2 and #d.changes == 0 and a.stats.atk == before + 2 and d.done == false)
  z.goods[1].kind = 3
  local kg = z.food
  turn(1, 1, 1)
  assert(z.food == kg + 1000)
  z.goods[1].kind = 1
  turn(1, 1, 1)
  assert(z.farms[1].spurt[0] == nil, "for another race")
  content.farm.goods[1].levels[1].effect.race = 0
  turn(1, 1, 1)
  assert(
    z.farms[1].spurt[0] == 15 and F.exp(z, content, 1, 0)[3] == math.floor(2 * 1.3),
    "for all of its race on the farm"
  )
  -- not enough food, a grudge, anger: once a day
  z.food, z.goods = 0, { { kind = 0, level = 1, farm = 1, place = 1 } }
  content.farm.types[0].food[1] = 0
  assert(turn(1).good == 91 and turn(1, 100) == nil)
  a.egg = {}
  assert(turn() == nil, "an egg does nothing")
  a.egg = nil
  a.loyalty, z.food = 15, 1000 -- without enough food their luck is worse
  z.farm[2] = St.newMon(content, 0)
  z.farm[2].farm, z.farm[2].loyalty = 1, 12
  d = turn(2)
  assert(d.good == 92 and d.m == z.farm[2] and d.m.moody and not a.moody, "any of those that hold a grudge")
  z.farm[2] = nil
  d = turn(1)
  assert(d.good == 92 and d.outcome == 2)
  a.loyalty, a.moody = 9, nil
  local hp = St.baseStats(content, a).hp
  d = turn(1, 50)
  assert(d.good == 93 and d.outcome == 2 and not d.done and St.baseStats(content, a).hp == hp)
  a.moody = nil
  d = turn(1, 52)
  assert(
    d.outcome == 1 and d.done and #d.changes > 0 and St.baseStats(content, a).hp == hp - math.floor(hp * 0.05),
    "it explodes"
  )
  local r = F.day(z, content, no)
  assert(#r.deeds == 1 and not z.deeds and not a.moody and not z.farms[1].spurt and not z.farms[1].warned)
  -- another farm with Digimon on view in another place
  F.add(z, content, 0)
  F.add(z, content, 0)
  local b2 = St.newMon(content, 0)
  b2.farm = 3
  z.farm[2] = b2
  z.shown = 1
  F.visit(z, content, rolls(1, 2))
  assert(z.shown == 3)
  F.visit(z, content, rolls(1))
  assert(z.shown == 1)
  fc.events, fc.day, fc.battle = nil, 100, 40
  content.farm.types[0].food[1], content.farm.goods[1].levels[1].effect.race = 50, 1
end
local old = love
local file
love = {
  filesystem = {
    write = function(_, text)
      file = text
      return true
    end,
    getInfo = function() return true end,
    read = function() return ("a"):rep(32) end, -- the id of the device
    load = function() return (loadstring or load)(file) end,
  },
}
s.dayTime = 33
assert(St.save(s, content))
local back = St.load(content)
assert(
  #back.farms == 4
    and back.farms[1].spent == 700
    and #back.goods == 5
    and back.dayTime == 33
    and back.farm[1].farm == 1
    and back.farm[1].resist[4] == m.resist[4]
)
file =
  "return { party = { { id = 0, level = 5, exp = 0, hp = 1 } }, farm = { { id = 1, level = 5, exp = 0, hp = 1 }, { id = 1, level = 5, exp = 0, hp = 1 }, { id = 1, level = 5, exp = 0, hp = 1 } }, scan = {}, flags = {} }"
back = St.load(content)
assert(
  #back.farms == 1 and back.farm[2].farm == 1 and back.farm[3].farm == nil and #back.goods == 0,
  "a save from before farms"
)
love = old
print("farm tests passed")
