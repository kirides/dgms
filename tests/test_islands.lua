-- Farm islands (Digimon World Dawn and Dusk) with invented tables: luajit tests/test_islands.lua
package.path = "./?.lua;" .. package.path
local Bytes = require("src.rom.bytes")
local Reader = require("src.rom.dwfarm")
local F, I, St = require("src.farm"), require("src.islands"), require("src.state")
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

local function d(...)
  local o = {}
  for _, v in ipairs({ ... }) do
    o[#o + 1] = w(v % 65536, math.floor(v / 65536))
  end
  return table.concat(o)
end

-- reader: two terrain boards, two of music, three goods, one training
local function terrain(n, picture, most, places, exp)
  return w(n, picture, most) .. w(1, 2):rep(8) .. w(places) .. w(3, 4):rep(8) .. w(9, 9) .. w(exp, 0, 0, 0, 0, 0, 0, 0)
end
local t = terrain(400, 50, 2, 2, 10) .. terrain(401, 51, 8, 8, 100)
assert(#t == 184)
local music = b(0, 0, 0, 0, 0, 0, 0, 0) .. b(30, -30, 0, 0, 0, 0, 0, 0)
local function good(size, training, kind, v, max, chances, price)
  return w(0)
    .. b(size, 3)
    .. w(training, kind, v[1], v[2], v[3], v[4], max)
    .. chances
    .. w(500, -1)
    .. d(price, price / 2)
    .. w(1, 5, 0, 0, 0, 0)
end
local goods = good(4, 0, 0x103, { -1, 0, 1, 2 }, 800, w(100) .. b(0, 0, 100, 0), 1000)
  .. good(8, 47, 0x41B, { 0, 0, 20, 0 }, -1, w(55) .. b(0, 0, 100, 0), 2000)
  .. good(4, 47, 0x312, { 0, 0, 7, 9 }, -1, w(100) .. b(0, 0, 0, 100), 1600)
assert(#goods == 144)
local training = w(0, 0) .. w(0x101, -1, 0, 5, 10, 8000, 100) .. b(0, 0, 100, 0) .. w(253, 115, 1, 0)
local needs = b(1, 2, 4, 6, 10, 0, 1, 2, 3, 4, 3)
local at = { goods = #t + #music, training = #t + #music + #goods, needs = #t + #music + #goods + #training }
local rom = t .. music .. goods .. training .. needs
local ov = d(24000, 24000)
  .. d(2400, 3600, 5400, 8100)
  .. d(4000, 6000, 9000)
  .. d(1)
  .. d(0, 3000)
  .. d(1)
  .. d(0, 4000)
local game = require("data.games.dawn.farm")
local cfg = {}
for k, v in pairs(game) do
  cfg[k] = v
end
cfg.goods, cfg.trainings = { address = at.goods, count = 3 }, { address = at.training, count = 1, names = 2 }
cfg.terrains, cfg.music, cfg.boards, cfg.needs =
  { address = 0, count = 2 }, { address = #t, count = 2, tunes = at.needs }, { names = 1, music = 17 }, at.needs
cfg.shop = { overlay = 9, island = 100, dpu = 108, memory = 124, music = { 136, 1, 140 }, terrain = { 148, 1, 152 } }
cfg.chat = nil -- see tests/test_chat.lua
cfg.max, cfg.start = 2, { digimon = 1, memory = 8 }
local farm = Reader.load(Bytes.new(rom), function(a) return a end, function(id)
  assert(id == 9)
  return ov, 100
end, cfg, function(n, i) return n .. ":" .. i end, function(i) return "good" .. i end)
local x = farm.types[1]
local show = farm.trainings[0].show
assert(show.picture == 253 and show.sound == 115 and show.at == 1)
assert(
  x.picture[1] == 51
    and x.digimon[1] == 8
    and x.goods[1] == 8
    and x.exp[0] == 100
    and x.name == "1:1"
    and x.price == 4000
    and not farm.types[0].price
)
assert(farm.maps[51].digimon[8][2] == 2 and farm.maps[51].goods[8][1] == 3 and #farm.maps[50].goods == 2)
assert(
  farm.music[1].rate[1] == -30
    and farm.music[1].name == "1:18"
    and farm.music[1].tune == 2
    and farm.music[1].price == 3000
)
assert(
  farm.goods[0].size == 4
    and farm.goods[0].levels[1].training == 0
    and farm.goods[0].levels[1].effect.what == "atk"
    and farm.goods[0].levels[1].price == 1000
    and farm.goods[0].levels[1].sell == 500
)
assert(
  farm.goods[1].levels[1].training == nil
    and farm.goods[1].levels[1].effect.what == "food"
    and farm.goods[1].levels[1].effect.value == 20
)
assert(farm.needs[0] == 1 and farm.needs[4] == 10 and farm.needs[5] == 6 and farm.prices.memory[3] == 9000)
assert(
  Reader.deed(0x211).element == "all"
    and Reader.deed(0x20B).element == 3
    and Reader.deed(0x319).race == 7
    and Reader.deed(0x51F).what == "anger"
)

-- the events, invented as well: all do nothing here
for k = 0x4E, 0x55 do
  farm.goods[k] = {
    name = "event",
    size = 0,
    levels = { { effect = { what = "event", values = { 0, 0, 0, 0 }, weights = { 0, 0, 100, 0 }, chance = 0 } } },
  }
end
farm.goods[0x55].levels[1].effect = { what = "anger", values = { 0, 0, 0, 0 }, weights = { 0, 100, 0, 0 }, chance = 0 }
local base = {
  level = 1,
  race = 0,
  hp = 1000,
  sp = 100,
  atk = 50,
  def = 50,
  spirit = 50,
  spd = 50,
  aptitude = 99,
  resist = {},
  skills = {},
  affinity = {},
  traits = {},
}
local content = {
  species = { [1] = { id = 1, name = "A", evolutions = {}, base = base } },
  farm = farm,
  game = { farm = cfg, elements = { [0] = "None", "One" }, stages = { { 9, 0 } } },
}
local function mon(loyalty)
  local m = St.newMon(content, 1)
  m.loyalty = loyalty or 50
  return m
end
local s = {
  party = { mon() },
  reserve = {},
  farm = {},
  flags = {},
  items = {},
  scan = {},
  vars = {},
  money = 100000,
  farms = {},
  goods = {},
}

-- room, memory, food
assert(F.add(s, content, 0) == 1 and s.farms[1].memory == 8)
s.farm = { mon(), mon() }
F.prepare(s, content)
assert(s.farm[1].farm == 1 and s.farm[2].farm == nil) -- only one place yet
local ok, sand = F.buyGood(s, content, 0)
assert(ok and s.money == 99000)
local _, food = F.buyGood(s, content, 1)
assert(F.put(s, content, sand, 1) and not F.put(s, content, food, 1) and food.farm == nil) -- 4 + 8 are more than 8
local taken, most = F.memory(s, content, 1)
assert(taken == 4 and most == 8, "memory of the island")
assert(
  I.mood(4, 0) == -20
    and I.mood(4, 3) == -10
    and I.mood(4, 4) == 0
    and I.mood(4, 5) == 10
    and I.mood(4, 7) == 20
    and I.mood(4, 9) == 30
)
local need, have = F.food(s, content)
assert(need == 1 and have == 0)
s.farm[1].egg = {}
assert(F.food(s, content) == 0, "eggs eat nothing")
s.farm[1].egg = nil
assert(F.rate(s, content, 1, 0) == 80 and F.exp(s, content, 1, 0)[0] == 8)

-- renovating
assert(
  F.renovate(s, content, 1, "digimon") and s.farms[1].digimon == 2 and s.farm[2].farm == 1 and s.money == 97000 - 2400
)
assert(select(2, F.renovate(s, content, 1, "digimon")) == "best") -- the ground has no more room
assert(F.renovate(s, content, 1, "memory") and s.farms[1].memory == 16 and F.put(s, content, food, 1))
local _, exp = F.buyGood(s, content, 2)
-- 4 + 8 + 4 are the 16, though the picture shows only two
assert(F.put(s, content, exp, 1) and #farm.maps[50].goods == 2)
assert(F.renovate(s, content, 1, "terrain", 1) and s.farms[1].type == 1)
local money = s.money
-- the picture shows two, all three count
assert(F.renovate(s, content, 1, "terrain", 0) and #F.goods(s, 1) == 3 and s.money == money)
assert(F.renovate(s, content, 1, "terrain", 1) and s.money == money)
assert(
  F.renovate(s, content, 1, "music", 1)
    and s.money == money - 3000
    and F.rate(s, content, 1, 0) == 160
    and F.rate(s, content, 1, 1) == 100
)
assert(F.renovate(s, content, 1, "music", 0) and s.money == money - 3000) -- back to none for free
assert(#F.offers(s, content) == 1 and F.offers(s, content)[1].price == 24000)

-- a turn: the good chosen by the numbers
local function numbers(...)
  local l, i = { ... }, 0
  return function(n)
    i = i + 1
    local v = l[i] or 1
    assert(v <= n, v .. " of " .. n)
    return v
  end
end
local m = s.farm[1]
local turn = I.turn(s, content, 1, numbers(1, 50, 1, 1, 50))
assert(
  turn.m == m
    and turn.good == 0
    and turn.outcome == 3
    and turn.changes[1].what == "atk"
    and turn.changes[1].to == turn.changes[1].from + 1
    and m.stats.atk == turn.changes[1].to
)
turn = I.turn(s, content, 1, numbers(1, 50, 3, 1, 50))
assert(turn.good == 2 and turn.outcome == 4 and m.gained[0] == 9)
assert(I.turn(s, content, 1, numbers(1, 50, 2, 56)) == nil) -- chance missed
s.farm[2].loyalty = 5
local hp = s.farm[2].stats.hp
turn = I.turn(s, content, 1, numbers(1))
assert(turn.m == s.farm[2] and turn.good == 0x55 and s.farm[2].stats.hp == math.floor(hp * 0.9))
assert(I.turn(s, content, 1, numbers(1, 50, 1, 1, 50)).m == m) -- once a day
do -- any of those that are cross, not always the first; an egg does nothing
  local was = m.loyalty
  m.loyalty, s.farm[2].moody = 5, nil
  assert(I.turn(s, content, 1, numbers(2, 1)).m == s.farm[2] and s.farm[2].moody and not m.moody)
  m.egg = {}
  turn = I.turn(s, content, 1, numbers(1, 50, 1, 1, 50))
  assert(not m.moody and (not turn or turn.m == s.farm[2]))
  m.egg, m.told, s.farm[2].moody = nil, 5, true
  I.turn(s, content, 1, numbers(1, 50, 1, 1, 50))
  assert(not m.moody, "it has said so in a talk")
  m.told, m.loyalty = nil, was
  assert(next(I.exp(s, content, 1, 8)) == nil, "without a race there is nothing to learn")
end

-- the clock: eight turns a day, then no more
local function one() return 1 end
s.dayTime = 7000 -- what a battle has left over after a turn is lost
assert(
  not I.pass(s, content, 1, one)
    and s.dayTime == 7001
    and not I.pass(s, content, cfg.battle, one)
    and s.dayTime == cfg.period
)
s.dayTime, s.deeds = 0, nil
for _, d in ipairs(s.farm) do
  d.moody = nil
end
for _ = 1, 15 do
  assert(not I.pass(s, content, cfg.battle, one))
end
assert(not I.pass(s, content, cfg.battle, one) and #s.deeds == 8, "the scene of the last deed comes before the report")
assert(I.pass(s, content, 1, one) and #s.deeds == 8 and s.dayTime == cfg.day)
do -- a battle: the turn waits for the field; right at a period it takes its whole time
  local z = { farms = s.farms, farm = s.farm, goods = s.goods, rank = s.rank, money = 0, dayTime = 7000 }
  F.fought(z, content)
  assert(z.due and z.dayTime == cfg.period and not z.deeds)
  assert(not I.pass(z, content, 1, one) and not z.due and #z.deeds == 1 and z.dayTime == cfg.period)
  F.fought(z, content)
  assert(z.dayTime == cfg.period + cfg.battle and not z.due)
  z.dayTime, z.farm = 100, {}
  assert(not I.pass(z, content, 1, one) and z.dayTime == 100, "the clock stands while nobody lives there")
end
local e = m.raceExp and m.raceExp[0] or 0
local r = F.day(s, content, one)
assert(r.day == 1 and r.farms[1].eaten >= 0 and r.digimon[1].was and r.digimon[1].now)
assert(
  #r.deeds == 8
    and s.deeds == nil
    and s.dayTime == 0
    and m.gained == nil
    and not s.farm[2].moody
    and #r.digimon == 2
    and not r.hungry
)
assert(m.raceExp[0] == e + 9 + math.floor((100 + 7) * 1.3))

-- training: five a day
for _ = 1, 5 do
  local done, got = F.train(s, content, m, 0, function() return 50 end)
  assert(done and got.what == "hp" and got.to - got.from == 5)
end
assert(select(2, F.train(s, content, m, 0, function() return 50 end)) == "stress")
assert(F.day(s, content, one) and F.train(s, content, m, 0, one))

-- things that are farm goods
local Items = require("src.items")
farm.asItems = 2
local count = #s.goods
assert(Items.add(s, content, 1) == 1 and #s.goods == count + 1 and s.items[1] == nil)
do -- another place shows the island of one of all Digimon there, an empty one only when all are
  local st = { farms = { {}, {}, {} }, farm = { { farm = 3 }, { farm = 1 }, { farm = 3 } }, shown = 2 }
  local function rolls(n, most)
    return function(m)
      assert(m == most, m)
      return n
    end
  end
  F.visit(st, content, rolls(1, 3))
  assert(st.shown == 1)
  F.visit(st, content, rolls(2, 3))
  assert(st.shown == 3)
  st.farm = {}
  F.visit(st, content, rolls(2, 3))
  assert(st.shown == 2)
  st.farms[3], st.farms[2] = nil, nil
  F.visit(st, content, rolls(9, 0))
  assert(st.shown == 1, "a single one needs no luck")
end
print("islands ok")
