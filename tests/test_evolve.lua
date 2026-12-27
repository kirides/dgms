-- Digivolving, degenerating, traits, scan data and EXP with invented records: luajit tests/test_evolve.lua
package.path = "./?.lua;" .. package.path
local Reader = require("src.rom.evolve")
local Rules = require("data.rules")
local E = require("src.evolve")
local St = require("src.state")

-- traits: the element is one off, as in the original
local t = Reader.trait(6, 50)
assert(t.resist[1] == 50)
assert(
  next(Reader.trait(5, 50).resist) == nil
    and Reader.trait(0xC, 200).resist[7] == 400
    and Reader.trait(0xC, 200).resist[1] == 200
)
assert(
  Reader.trait(0x0F, 100).statusResist.ko == 100
    and Reader.trait(0x1D, 999).immune[0]
    and Reader.trait(0x24, 10).reduce[1] == 10
)
assert(Reader.trait(1, 5).bonus.atk == 5 and Reader.trait(0x2F, 8).other == 0x2F)

local function row(n) return { atk = n, def = n, spirit = n, spd = n, hp = n, sp = n, aptitude = n } end
local function sp(id, level, apt, trait)
  return {
    id = id,
    name = "S" .. id,
    evolutions = {},
    base = {
      level = level,
      race = 1,
      hp = 100,
      sp = 50,
      atk = 20,
      def = 20,
      spirit = 20,
      spd = 20,
      aptitude = apt,
      resist = {},
      growth = 0,
      statType = 0,
      skills = {},
      trait = trait,
    },
  }
end
local content = {
  count = 5,
  species = { [0] = sp(0, 1, 10, 0), sp(1, 5, 30, 1), sp(2, 15, 40, 2), sp(3, 25, 50, 3), sp(4, 15, 45, 4) },
  growth = { exp = { [0] = {} }, gains = { [0] = {} } },
  evolve = {
    up = { [0] = row(110) },
    down = { [0] = row(82) },
    scan = { [0] = row(25) },
    aptitude = { [1] = { [0] = 1 }, [2] = { [0] = 5, 2 }, [3] = { [0] = 12, 8, 4 } },
  },
  traits = {
    [0] = Reader.trait(1, 5),
    Reader.trait(2, 5),
    Reader.trait(0x1D, 1),
    Reader.trait(0x2E, 5),
    Reader.trait(4, 5),
  },
  game = {
    conditions = require("data.games.dwds.conditions"),
    starters = {},
    quests = { stages = { { 1, 0 }, { 2, 1 }, { 3, 2 }, { 4, 3 }, { 9, 2 } }, count = 0, progress = {} },
    evolve = { maxTraits = 4, downFlag = 9, convertAt = 100, maxScan = 999, maxAll = 99999, obeys = { [0] = 1, 2, 3 } },
  },
}
for l = 1, 98 do
  content.growth.exp[0][l] = 100
end
for _, k in ipairs({ "hp", "sp", "atk", "def", "spirit", "spd" }) do
  content.growth.gains[0][k] = { min = 10, range = 1 }
end
local S = content.species
S[1].degeneratesTo, S[2].degeneratesTo, S[3].degeneratesTo = 0, 1, 2
S[1].evolutions = { { target = 2, level = 10, needs = { { type = 3, value = 20 }, { type = 0, value = 0 } } } }
S[2].evolutions = { { target = 3, level = 20, needs = { { type = 21, value = 4 } } } }

local s = { party = {}, reserve = {}, farm = {}, scan = {}, flags = {}, items = {}, rank = 0, time = 0 }
local m = St.newMon(content, 1)
s.party[1] = m
assert(
  m.stats.atk == 20 and m.stats.def == 25 and m.aptitude == 30 and m.forms[0] == 0 and m.forms[1] == 1,
  "trait and limit from the start"
)

-- EXP by race, and the level limit
assert(E.addExp(content, m, { [1] = 150, [2] = 100 }) == 2 and m.level == 7 and m.exp == 50 and m.raceExp[1] == 150)
local o = E.options(s, content, m)[1]
assert(
  not o.ok
    and not o.needs[1].ok
    and o.needs[2].have == 150
    and o.needs[2].want == 200
    and not E.digivolve(s, content, m, 2)
)
E.addExp(content, m, { [1] = 350 })
assert(m.level == 11 and E.options(s, content, m)[1].ok)

-- Dawn and Dusk count the races differently, do not divide EXP by ten and have a condition for speed
do
  local game, was = content.game, content.game.conditions
  game.conditions = require("data.games.dawn.conditions")
  local x = { id = 1, level = 5, raceExp = { [0] = 700, [2] = 30 }, extra = { spd = 100 }, loyalty = 60, aptitude = 30 }
  local ok, have, want = E.need(s, content, x, { type = 9, value = 700 })
  assert(ok and have == 700 and want == 700)
  ok, have = E.need(s, content, x, { type = 2, value = 31 })
  assert(not ok and have == 30)
  ok, have = E.need(s, content, x, { type = 10, value = 730 })
  assert(ok and have == 730)
  assert(
    E.need(s, content, x, { type = 13, value = 120 }) and not E.need(s, content, x, { type = 14, value = 120 }),
    "speed, spirit"
  )
  assert(
    E.need(s, content, x, { type = 18, value = 60 })
      and E.need(s, content, x, { type = 19, value = 60 })
      and not E.need(s, content, x, { type = 19, value = 59 })
  )
  assert(E.need(s, content, x, { type = 16, value = 9 }) and not E.need(s, content, x, { type = 99, value = 0 }))
  game.conditions = was
end

-- digivolving: 110 percent of its own stats (without traits and gear), level of the new species, gear comes off
m.equip, m.stress = {}, 40
local before = St.baseStats(content, m).atk
assert(before == 26)
local way = E.route(s, content, m)
assert(#way == 3 and way[2].now and way[3].up and way[3].ok and way[3].id == 2 and way[3].needs[1].ok)
local ok, left = E.digivolve(s, content, m, 2)
assert(
  ok
    and not left
    and m.id == 2
    and m.level == 15
    and m.stress == 0
    and not m.equip
    and m.aptitude == 40
    and s.owned[1]
    and s.owned[2]
)
assert(St.baseStats(content, m).atk == 28 and #m.traits == 2 and m.gear.immune[0] and m.hp == m.stats.hp)
m.level = 16
St.refresh(content, m)
assert(St.baseStats(content, m).atk == 29, "what it brought along stays")

-- a fifth trait has to replace one
m.traits, m.level = { 1, 2, 0, 4 }, 20
St.refresh(content, m)
assert(not E.options(s, content, m)[1].ok)
s.owned[4] = true
ok, left = E.digivolve(s, content, m, 3)
assert(ok and left == 3 and not E.learn(content, m, left))
assert(E.learn(content, m, left, 2) and m.traits[2] == 3 and #m.traits == 4 and m.gear.scan == 5)

-- going back two steps: 82 - 10 percent, limit raised by the table
assert(#E.earlier(s, content, m) == 0, "not allowed yet")
local way = E.route(s, content, m)
assert(
  #way == 4 and way[1].id == 0 and way[1].back and way[1].locked and not way[3].ok and way[4].now and way[4].id == 3,
  "shown, but closed"
)
s.flags[9] = true
way = E.route(s, content, m)
assert(way[3].id == 2 and way[3].back and way[3].ok and not way[3].locked)
local back = E.earlier(s, content, m)
assert(#back == 3 and back[1].id == 2 and back[2].id == 1 and back[2].aptitude == 58)
before = St.baseStats(content, m).atk
assert(
  E.degenerate(s, content, m, 1)
    and St.baseStats(content, m).atk == math.floor(before * 72 / 100)
    and m.level == 5
    and m.aptitude == 58
)
assert(m.forms[1] == 1 and not m.forms[2] and not m.forms[3] and not E.degenerate(s, content, m, 3))

-- the tree of forms: branches off its way, and what comes after them
do
  S[1].evolutions[2] = { target = 4, level = 3, needs = {} }
  S[4].evolutions = { { target = 3, level = 9, needs = {} } }
  local x =
    { id = 2, level = 12, forms = { [0] = 0, 1, 2 }, traits = {}, moves = {}, raceExp = {}, aptitude = 40, extra = {} }
  local function ids(c)
    local o = {}
    for i, f in ipairs(c.forms) do
      o[i] = f.id
    end
    return table.concat(o, ",") .. "@" .. c.at
  end
  local c = E.columns(s, content, x, {}, 3)
  assert(
    #c == 4 and ids(c[1]) == "0@1" and ids(c[2]) == "1@1" and ids(c[3]) == "2,4@1" and ids(c[4]) == "3@1",
    "its own way"
  )
  assert(
    #E.columns(s, content, x, {}, 2) == 3 and ids(E.columns(s, content, x, {}, 2)[3]) == "2,4@1",
    "what the chosen form can become"
  )
  assert(
    c[3].forms[1].now
      and c[3].forms[2].side
      and c[3].forms[2].from == 1
      and not c[3].forms[2].ok
      and c[3].forms[2].needs[1].ok
      and c[4].forms[1].up
  )
  c = E.columns(s, content, x, { 0, 1, 4 }, 3)
  assert(
    #c == 4 and ids(c[3]) == "2,4@2" and ids(c[4]) == "3@1" and c[4].forms[1].side and c[4].forms[1].from == 4,
    "what a branch leads to"
  )
  c = E.columns(s, content, x, {}, 1)
  assert(#c == 3 and ids(c[3]) == "2@1" and c[3].forms[1].now, "no branches further on")

  -- a Digimon knows forms one stage further than it ever got
  content.game.evolve.sees = require("data.games.dwds.evolve").sees
  local y =
    { id = 1, level = 12, forms = { [0] = 0, 1 }, traits = {}, moves = {}, raceExp = {}, aptitude = 40, extra = {} }
  E.prepare(content, y)
  do -- a new one knows the first skill of its species, however high its level
    local old, most = S[1].base.skills, content.game.evolve.maxMoves
    S[1].base.skills, content.game.evolve.maxMoves =
      { { id = 90, own = true, level = 0 }, { id = 91, level = 2 }, { id = 92, level = 5 } }, 4
    local z = { id = 1, level = 40, forms = {}, traits = {}, raceExp = {}, aptitude = 40, extra = {} }
    E.prepare(content, z)
    assert(#z.moves == 1 and z.moves[1] == 91)
    S[1].base.skills, content.game.evolve.maxMoves = old, most
  end
  assert(y.sees == 2 and y.highest == 1 and E.shown(content, y, 4) and not E.shown(content, y, 3))
  c = E.columns(s, content, y, { 0, 1, 4 }, 3)
  assert(#c == 3 and ids(c[3]) == "2,4@2", "what comes after the next stage stays hidden")
  E.turn(s, content, y, 2)
  assert(
    y.sees == 3 and y.highest == 2 and #E.columns(s, content, y, { 0, 1, 4 }, 3) == 4,
    "and is shown once it got there"
  )
  E.back(s, content, y, 0)
  assert(y.sees == 3 and y.highest == 2, "going back forgets nothing")
  E.turn(s, content, y, 1)
  assert(y.sees == 4 and y.highest == 1, "the original counts it like a third time")
  content.game.evolve.sees = nil
  S[1].evolutions[2], S[4].evolutions = nil, {}
end

-- scan data: less for higher stages, more with rank
assert(E.scanGain(s, content, 1) == 10 and E.scanGain(s, content, 0) == 15 and E.scanGain(s, content, 3) == 1)
s.rank = 2
assert(E.scanGain(s, content, 1) == 20 and E.scanGain(s, content, 1, 15) == 20)
s.rank = 0
assert(E.convert(s, content, 4) == nil)
E.addScan(s, content, 4, 2000)
assert(s.scan[4] == 999 and E.convertible(s, content)[1].id == 4)
local n = E.convert(s, content, 4)
assert(
  n
    and s.farm[1] == n
    and s.scan[4] == 0
    and St.baseStats(content, n).hp == 123
    and n.hp == n.stats.hp
    and n.aptitude == 55
    and n.loyalty == 33
) -- 999 less the 46 that are counted down: 100 * (1 + 953 * 25 / 100000)
for i = 1, 39 do
  s.farm[i] = n
end
s.scan[4] = 100
assert(select(2, E.convert(s, content, 4)) == "full" and s.scan[4] == 100)
assert(E.tooStrong(s, content, { id = 2 }) and not E.tooStrong(s, content, { id = 1 }))
s.rank = 3
assert(not E.tooStrong(s, content, { id = 3 }))

-- Dawn and Dusk: four learned skills that stay when it changes its form, that of the species besides them, and one step
-- back at a time
do
  local cfg, sp = content.game.evolve, content.species
  cfg.maxMoves, cfg.oneStep, content.skills = 4, true, {}
  for i = 0, 9 do
    content.skills[i] = { id = i, name = "K" .. i, sp = 1 }
  end
  local function list(own, ...)
    local l = { { id = own, level = 0, own = true } }
    for i, v in ipairs({ ... }) do
      l[i + 1] = { id = v[1], level = v[2] }
    end
    return l
  end
  sp[1].base.skills, sp[2].base.skills =
    list(0, { 1, 7 }, { 2, 6 }, { 3, 40 }), list(9, { 4, 16 }, { 2, 16 }, { 5, 17 }, { 6, 18 })
  local function ids(x)
    local o = {}
    for _, k in ipairs(x.skills) do
      o[#o + 1] = k.id
    end
    return table.concat(o, " ")
  end
  local x = St.newMon(content, 1)
  x.raceExp, x.aptitude = { [1] = 200 }, 99
  assert(ids(x) == "1 0", "the first one from the start, whatever its level")
  E.addExp(content, x, { [1] = 100 })
  assert(ids(x) == "1 2 0" and x.level == 6)
  E.addExp(content, x, { [1] = 400 })
  assert(x.level == 10 and E.digivolve(s, content, x, 2) and ids(x) == "1 2 9" and x.level == 15, "they stay")
  E.addExp(content, x, { [1] = 100 })
  assert(ids(x) == "1 2 4 9" and not x.wants)
  E.addExp(content, x, { [1] = 200 })
  assert(ids(x) == "1 2 4 5 9" and x.wants[1] == 6)
  s.reserve = { x }
  local who, what = E.undecided(s)
  assert(who == x and what == 6)
  E.decide(content, x, 2)
  assert(ids(x) == "1 6 4 5 9" and not x.wants and not E.undecided(s))
  s.flags[9], sp[2].degenerateNeeds =
    nil, { { type = 1, value = 19 }, { type = 0, value = 0 }, { type = 0, value = 0 } }
  local back = E.earlier(s, content, x)
  assert(#back == 1 and back[1].id == 1 and not back[1].ok and not E.degenerate(s, content, x, 1))
  x.level = 19
  St.refresh(content, x)
  assert(E.degenerate(s, content, x, 1) and ids(x) == "1 6 4 5 0")
  assert(#E.earlier(s, content, x) == 1, "without conditions it may go on")
  s.flags[9] = true
  cfg.maxMoves, cfg.oneStep, content.skills, s.reserve = nil, nil, nil, {}
  for i = 1, 2 do
    sp[i].base.skills = {}
  end
end

-- saving keeps all of it
local function copy(t)
  if type(t) ~= "table" then return t end
  local c = {}
  for k, v in pairs(t) do
    c[k] = copy(v)
  end
  return c
end
local fs, files = love and love.filesystem, {}
if fs then
  local w, i, l = fs.write, fs.getInfo, fs.load
  fs.write = function(f, d)
    files[f] = d
    return true
  end
  fs.getInfo = function(f) return files[f] and { type = "file" } end
  fs.load = function(f) return assert((loadstring or load)(files[f])) end
  content.game.id = "test"
  s.farm = { n }
  St.save(s, content)
  local again = St.load(content)
  -- saves from before traits, forms and stat limits: the very first ones had only these fields, later ones a few more
  files["save-test.lua"] =
    "return { party = { { id = 2, level = 60, exp = 7, hp = 9999 } }, scan = { [4] = 100 }, area = 'x', pos = { x = 1, y = 2 } }"
  local first = St.load(content)
  files["save-test.lua"] =
    "return { party = { { id = 1, level = 11, exp = 0, hp = 5, sp = 3, place = 2, loyalty = 40 } }, reserve = {}, farm = { { id = 3, level = 25, exp = 0, hp = 1, sp = 1 } }, scan = {}, flags = { [9] = true }, vars = {}, items = {}, rank = 0 }"
  local later = St.load(content)
  St.save(first, content)
  local resaved = St.load(content)
  fs.write, fs.getInfo, fs.load = w, i, l
  local a = first.party[1]
  assert(
    a.aptitude == 40 and a.traits[1] == 2 and #a.traits == 1 and a.forms[0] == 0 and a.forms[1] == 1 and a.forms[2] == 2
  )
  assert(
    a.level == 60 and a.hp == a.stats.hp and a.sp == a.stats.sp and a.personality and a.place == 3 and a.gear.immune[0]
  )
  assert(
    E.addExp(content, a, { [1] = 500 }) == 0 and a.level == 60 and a.raceExp[1] == 500,
    "above its limit it keeps its level but gains none"
  )
  assert(
    E.options(first, content, a)[1].needs[1].ok
      and E.convertible(first, content)[1].id == 4
      and #E.earlier(first, content, a) == 0
  )
  assert(E.convert(first, content, 4) and first.farm[1] and first.owned[4])
  local b = later.party[1]
  assert(b.hp == 5 and b.place == 2 and b.loyalty == 40 and later.farm[1].forms[2] == 2)
  E.addExp(content, b, { [1] = 200 })
  assert(E.digivolve(later, content, b, 2) and b.level == 15 and b.traits[2] == 2)
  assert(E.degenerate(later, content, b, 0) and b.id == 0 and not b.forms[1])
  assert(resaved.party[1].aptitude == 40 and resaved.party[1].forms[1] == 1)
  local x = again.party[1]
  assert(
    x.stats.atk == m.stats.atk
      and x.aptitude == 58
      and #x.traits == 4
      and x.raceExp[1] == m.raceExp[1]
      and x.forms[0] == 0
      and again.farm[1].stats.hp == n.stats.hp
      and again.owned[4]
  )
end

-- a level up rolls what every stat gains, within the range of the table; the average is not kept
do
  local gains = content.growth.gains[0]
  gains.atk = { min = 5, range = 40 }
  local x = St.newMon(content, 1, 10)
  x.aptitude = 99
  local was = St.baseStats(content, x)
  E.addExp(content, x, { [1] = 100 }, function(n) return n end) -- floor((5 + 39) / 10)
  assert(x.level == 11 and St.baseStats(content, x).atk == was.atk + 4 and St.baseStats(content, x).def == was.def + 1)
  E.addExp(content, x, { [1] = 100 }, function() return 1 end) -- floor(5 / 10)
  assert(x.level == 12 and St.baseStats(content, x).atk == was.atk + 4 and x.stats.atk == was.atk + 4)
  x.extra.atk = 999 - (was.atk - (x.extra.atk or 0)) + 50
  E.addExp(content, x, { [1] = 100 }, function(n) return n end)
  assert(St.baseStats(content, x).atk == 999)
  gains.atk = { min = 10, range = 1 }
end

-- Lost Evolution: the stages it went are counted up to its own limit, what it wears stays, the preview says what comes
do
  local game, was = content.game, content.game.evolve
  game.evolve =
    { maxTraits = 4, degrees = 100, keepsGear = true, floor = true, isSet = function(st, i) return st.set[i] end }
  local x = St.newMon(content, 1, 10)
  x.equip, x.degree = { 5 }, 99
  local p = E.preview(content, x, 2)
  E.turn(s, content, x, 2)
  assert(x.degree == 100 and p.degree == 100 and x.equip[1] == 5 and p.atk == St.baseStats(content, x).atk)
  assert(p.aptitude == x.aptitude)
  x.degreeMost = 177
  p = E.preview(content, x, 1, true)
  E.back(s, content, x, 1)
  assert(x.degree == 101 and p.degree == 101 and p.hp == St.baseStats(content, x).hp and p.aptitude == x.aptitude)
  local kept = St.copy({ party = { x } }).party[1]
  assert(kept.degree == 101 and kept.degreeMost == 177, "both are saved")
  -- what a species asks, line by line
  content.plates, S[2].asks = { [2] = { 7, 8 } }, { { type = 1, value = 10 }, { type = 11, value = 2 } }
  local lines, all = E.lines({ set = { [7] = true } }, content, { id = 1, level = 10 }, 2)
  assert(lines[1] and not lines[2] and not all)
  lines, all = E.lines({ set = { [7] = true, [8] = true } }, content, { id = 1, level = 10 }, 2)
  assert(lines[2] and all)
  content.plates, S[2].asks, game.evolve = nil, nil, was
end

-- why none can be made from scan data, and how often a species was met
do
  local Quests = require("src.quests")
  local game, was = content.game, content.game.evolve
  game.evolve = { convertAt = 100, refuses = function(st) return st.shut and "plates" end }
  local t = { party = {}, reserve = {}, farm = {}, scan = { [2] = 99 }, vars = {}, shut = true }
  assert(E.refused(t, content, 2) == "plates")
  t.shut = nil
  assert(E.refused(t, content, 2) == "scan")
  t.scan[2] = 100
  assert(E.refused(t, content, 2) == nil)
  for i = 1, require("data.rules").partySize.all do
    t.farm[i] = {}
  end
  assert(E.refused(t, content, 2) == "full")
  Quests.tally(t, content, 1, "met")
  assert(Quests.tallied(t, 1) == 0 and Quests.tallied(t, 2) == 1, "only where a game counts, scan data means met")
  game.counts = true
  Quests.tally(t, content, 1, "met")
  Quests.tally(t, content, 1, "won")
  local met, won = Quests.tallied(t, 1)
  assert(met == 1 and won == 1)
  game.counts, game.evolve = nil, was
end

-- Digimon Load: numbers of the original
do
  local game, was = content.game, content.game.evolve
  game.evolve = { degrees = 100, load = { alike = 5, most = 255 } }
  local function mon(id, level, v)
    local m = { id = id, level = level, extra = {}, loyalty = 100, exp = 0, aptitude = 30 }
    local usual = St.baseStats(content, m)
    for i, k in ipairs({ "hp", "sp", "atk", "def", "spd" }) do
      m.extra[k] = v[i] - usual[k]
    end
    return m
  end
  local a, b = mon(1, 30, { 7780, 7458, 192, 595, 301 }), mon(1, 1, { 2454, 7576, 495, 160, 725 })
  local n = E.loaded(content, a, b)
  assert(n.hp == 8093 and n.sp == 7916 and n.atk == 215 and n.def == 620 and n.spd == 334)
  assert(n.degreeMost == 115, "the same species is alike in all three")
  local t = { party = { a }, reserve = {}, farm = { b } }
  a.degreeMost = 250
  assert(E.loadRefused(t, a) == nil and E.loadRefused(t, b, a) == nil)
  assert(E.loadRefused({ party = { a }, reserve = { b }, farm = {} }, b, a) == "party", "all five are the party")
  assert(E.loadRefused(t, a, a) == "same" and E.loadRefused(t, a, b) == "party")
  b.loyalty = 99
  assert(E.loadRefused(t, b, a) == "friend")
  b.favor = true
  assert(E.loadRefused(t, b, a) == "favor", "the last reason counts")
  E.load(t, content, a, b)
  assert(#t.farm == 0 and a.degreeMost == 255 and St.baseStats(content, a).hp == 8093 and a.hp == a.stats.hp)
  assert(E.loadRefused(t, a) == "few")
  game.evolve = was
end

-- the lists of Digimon in the DigiLab
do
  package.loaded["src.app"] = package.loaded["src.app"] or {}
  local App, Order = require("src.app"), require("src.ui.digimonorder")
  App.content = { species = { { race = 2 }, { race = 1 } } }
  local function sorted(at)
    local rows = {
      { m = { id = 1, level = 3, name = "B" }, place = 1 },
      { m = { id = 2, level = 9, name = "C" }, place = 1 },
      { m = { id = 1, level = 5, name = "A" }, place = 0 },
    }
    Order.at = at
    Order.sort(rows)
    return rows[1].m.name .. rows[2].m.name .. rows[3].m.name
  end
  assert(sorted(1) == "ACB" and sorted(2) == "CAB" and sorted(3) == "CAB" and sorted(4) == "ABC")
  Order.at = 1
  local one, two = { m = { id = 1, level = 3, name = "B" } }, { m = { id = 1, level = 3, name = "A" } }
  local rows = { one, two }
  Order.sort(rows, true)
  assert(rows[1] == one, "the DigiLab takes all names for equal")
  Order.sort(rows)
  assert(rows[1] == two)
end
print("evolve tests passed")
