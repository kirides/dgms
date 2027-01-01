-- Digimon Story: Lost Evolution: script machine, trees, items, quests, farm and battle rules, with records made up
-- here.
package.path = "./?.lua;" .. package.path
local Bytes = require("src.rom.bytes")
local floor = math.floor
local function le(v, n)
  local s = ""
  v = v % 256 ^ n
  for _ = 1, n do
    s = s .. string.char(v % 256)
    v = floor(v / 256)
  end
  return s
end
local function pack(n, ...)
  local s = ""
  for _, v in ipairs({ ... }) do
    s = s .. le(v, n)
  end
  return s
end
local function u32(...) return pack(4, ...) end
local function s16(...) return pack(2, ...) end
local function u8(...) return pack(1, ...) end

-- archives: one file as it is, one packed file of literals
do
  local lzss = u32(4) .. "\255abcd"
  local pak = u32(2) .. "2.01" .. ("\0"):rep(8)
  pak = pak .. u32(48, 5, 5, 0x80000000) .. u32(53, 4, #lzss, 0) .. "hello" .. lzss
  local p = require("src.rom.lepak").open(Bytes.new("??" .. pak), 2)
  assert(p.count == 2 and p.read(0) == "hello" and p.read(2) == nil)
  assert(p.read(1) == "abcd", p.read(1))
end

-- pictures in another language: what differs from the ROM, and only for the file it was made from
do
  local delta = require("src.rom.delta")
  local old = ("abcdefghijklmnopqrstuvwxyz"):rep(4)
  local new = old:sub(1, 30) .. "new words" .. old:sub(20, 90)
  local s = delta.pack({ { "SPR", 3, old, new }, { "SPR", 7, old, "short" }, { "FONT", 3, "x", old } })
  local change = delta.open(s)
  assert(change("SPR", 3, old) == new and change("SPR", 7, old) == "short" and change("FONT", 3, "x") == old)
  assert(change("SPR", 3, new) == new and change("SPR", 4, old) == old and change("BG", 3, old) == old)
  assert(change("SPR", 9, nil) == nil)
end

-- scripts: flags, locals, tests, zones beyond 100, what a team can do, questions about the player
do
  local lescript = require("src.rom.lescript")
  local code, at = "", {}
  local function op(...) code = code .. u32(...) end
  local LOCAL = 0x80000000
  op(0, 0) -- never at 0: a script does not jump there
  local start = #code
  op(136, 4, 0) -- the first that can dig
  op(19, 1, LOCAL)
  op(45, 500)
  op(133, 5, 2, 0xFFFFFFFF) -- finished quests
  op(47, 0, 500, 0) -- not set? then go on, else to the place filled in below
  at.jump = #code - 12
  op(45, 501)
  at.over = #code
  op(116, 3, 0) -- the ports
  op(119, 4)
  op(0)
  code = code:sub(1, at.jump) .. u32(at.over) .. code:sub(at.jump + 5)
  local flags = { [300] = true, [302] = true, [330] = true, [332] = true, [360] = true, [362] = true }
  local asked = {}
  local ports = {}
  for i = 0, 25 do
    ports[i] = { name = "P" .. i, about = "", x = 10 * i, y = 300 - 10 * i }
  end
  local host = {
    own = function(_, what, a)
      if what == "questPort" then return 1 end
      asked[#asked + 1] = what .. a
      return what == "able" and 88 or 7
    end,
  }
  local vm = lescript.new({
    code = Bytes.new(code),
    start = start,
    flags = flags,
    vars = {},
    items = {},
    points = {},
    zones = {},
    host = host,
    portName = function(i) return "port " .. i end,
    ports = { ports = ports, goals = { { x = 7, y = 8, second = false } } },
    place = 1,
  })
  local r = vm:resume()
  assert(r.type == "choice" and #r.options == 3, r.type)
  assert(r.options[1] == "port 53" and r.options[2] == "port 55" and r.question == "port 0")
  local map = r.areas
  assert(#map == 2 and map[2].k == 2 and map[2].x == 20 and map[1].new and #map.unknown == 10, "the ports on the map")
  assert(map.goal.x == 7 and not map.second and map.ports, "where the quest leads to")
  assert(vm.locals[0] == 88 and vm.locals[1] == 88 and vm.locals[2] == 7)
  assert(flags[500] and not flags[501], "a test that fails jumps")
  assert(table.concat(asked, " ") == "able4 query5")
  r = vm:resume(1)
  assert(vm.locals[3] == 2, "the number of the port, not of the row")
  assert(flags[330] and not flags[332], "one has been there")
  assert(
    r.type == "choice" and #r.options == 3 and r.options[2] == "port 2" and r.areas[2].part == 2,
    "the base and one continent"
  )
  vm:resume(2) -- back
  assert(vm.locals[4] == -1)
  vm.areas[800], vm.talks[3] = 4, 8
  assert(vm:answers(800) and vm:answers(vm.TALK + 3) and not vm:answers(vm.TALK + 4))
end

-- who joins: commands 0x8F, 0x9C, 0x91 and 0x9D speak of the new Digimon, not of the one before; people have a depth
-- and a layer; the player leaves the map while others play him
do
  local lescript = require("src.rom.lescript")
  local code = u32(0, 0)
  local start = #code
  code = code .. u32(143, 80, 1) .. u32(156) .. u32(157, 100) .. u32(143, 82, 1) .. u32(145) .. u32(84)
  code = code .. u32(53, 5, 0, 9, 1, 3, 2, 12, 1, 0, 0, 0)
  code = code .. u32(53, 5, 0, 10, 1, 3, 3, 12, 1, 0, 0, 0) .. u32(0) -- the same, but in the way of the player
  local told = {}
  local host = setmetatable({
    own = function(_, what, a) told[#told + 1] = what .. (a or "") end,
    show = function(_, slot, on) told[#told + 1] = "show" .. slot .. tostring(on) end,
    remove = function(_, slot) told[#told + 1] = "gone" .. slot end,
    place = function(_, slot, o)
      told[#told + 1] = ("%d:%d,%d,%d%s"):format(slot, o.depth, o.layer, o.pose, o.open and " open" or "")
    end,
  }, {
    __index = function()
      return function() end
    end,
  })
  lescript
    .new({
      code = Bytes.new(code),
      start = start,
      flags = {},
      vars = {},
      items = {},
      points = { [5] = { 1, 2 } },
      zones = {},
      person = function() return { sprite = 1 } end,
      host = host,
      place = 1,
    })
    :resume()
  told = table.concat(told, " ")
  assert(
    told == "fresh80 settle friendship100 fresh82 join show0false gone1 gone2 gone3 9:-5,1,103 open 10:-5,1,103",
    told
  )
end

-- scripts: one at the side reads and writes the numbers of the main one, sounds are waited for, a battle tells who won
do
  local lescript = require("src.rom.lescript")
  local code = u32(0, 0)
  local kid = #code
  code = code .. u32(29, 2, 5) .. u32(28, 3, 9) .. u32(0)
  local start = #code
  code = code
    .. u32(19, 2, 7)
    .. u32(22, 0, kid)
    .. u32(27, 0)
    .. u32(11, 5)
    .. u32(43, 131)
    .. u32(44, 131)
    .. u32(43, 10131)
  code = code .. u32(96) .. u32(181, 4) .. u32(0)
  local told, flags, vars, asked = {}, { [101] = true }, {}, 0
  local host = {
    sound = function(_, n) told[#told + 1] = n end,
    hush = function(_, n) told[#told + 1] = -n end,
    soundLeft = function()
      asked = asked + 1
      if asked < 3 then return 0.03, true end -- still being made
      return 0.5
    end,
  }
  local vm = lescript.new({
    code = Bytes.new(code),
    start = start,
    flags = flags,
    vars = vars,
    items = {},
    points = {},
    zones = {},
    host = host,
  })
  local r, waited = vm:resume(), 0
  local side = vm.slots[0]
  while r.type == "wait" do
    waited = waited + r.ticks
    r = vm:resume()
  end
  assert(side.locals[5] == 7 and vm.locals[3] == 9)
  assert(waited == 37, waited)
  assert(told[1] == 131 and told[2] == -131)
  assert(r.type == "battle", r.type)
  r = vm:resume("win")
  assert(flags[100] and not flags[101])
  assert(r.name == "password")
  vars.password = 3
  vm:resume()
  assert(vm.locals[4] == 3 and not vars.password)
end

-- a bubble over somebody: 82 waits until it is gone
do
  local lescript = require("src.rom.lescript")
  local code, told = u32(0, 0) .. u32(81, 7, 5, 0) .. u32(82, 7, 0) .. u32(0), nil
  local vm = lescript.new({
    code = Bytes.new(code),
    start = 8,
    flags = {},
    vars = {},
    items = {},
    points = {},
    zones = {},
    host = { emote = function(_, slot, n) told = slot .. "/" .. n end },
  })
  local r = vm:resume()
  assert(told == "7/5" and r.type == "arrive" and r.bubble == 7, "bubble")
end

-- walls: words of 32 pixels, the highest bit is the leftmost
do
  local blocked, w, h = require("src.rom.lemaps").mask(u32(32, 2, 32, 8, 0x80000001, 0x40000000))
  assert(w == 32 and h == 2)
  assert(blocked(0, 0) and blocked(31, 0) and not blocked(1, 0) and not blocked(0, 1) and blocked(1, 1))
  assert(blocked(-1, 0) and blocked(0, 2))
end

-- wild ones: a condition 0 is none
do
  local rec = s16(5, 0, 1216, 0, 0xFFFF, 0xFFFF, 0, 0, 0, 0, 60, 0, 3, 0)
  local g = require("src.rom.lemaps").group(u32(60, 90, 1, 16) .. rec, { [14] = 3, [15] = 20 }, 100)
  local p = g.pick[1]
  assert(p.species == 105 and p.percent == 60 and p.loot.list == 3)
  assert(p.when[1][1] == 1216 and p.when[1][2] and not p.when[2] and not p.when[3])
end

-- items ---------------------------------------------------------------------------------------------------------------
local function named(i) return "thing " .. i, "id/" .. i end
local items
do
  local base = 0
  local records = {
    [0] = { 1000, 10 },
    { 1100, 34 },
    { 1200, 34 },
    { 1300, 22 },
    { 1400, 4 },
    { 1500, 4 },
    { 1600, 4 },
  }
  local rows = {
    { 0, 1, 50, 0 }, -- a bandage
    { 1, 2, 200, 0 }, -- a weapon for one race
    { 3, 1, 0, 0 },
    { 5, 0, 30, 0 }, -- a dirty plate
    { 4, 0, 0, 0 },
    { 6, 0, 0, 0 },
  }
  local list = ""
  for i, r in ipairs(rows) do
    list = list .. u8(r[1], 0) .. s16(r[2], i, i) .. u32(r[3], r[4])
  end
  local mem = list .. ("\0"):rep(1000 - #list)
  mem = mem .. u8(0, 1) .. s16(3, 1, 600, 4 * 2048)
  mem = mem .. ("\0"):rep(1100 - #mem) .. s16(7, 2, 55, 15, 0, 0, 0, 0, 0, 0, 0, 0, 100, 0, 0, 0, 0)
  mem = mem .. ("\0"):rep(1500 - #mem) .. s16(4, 0)
  mem = mem .. ("\0"):rep(1600 - #mem) .. s16(2540, 0) .. ("\0"):rep(40)
  local cfg = { items = base, count = 6, records = records }
  items = require("src.rom.leitems").items(
    Bytes.new(mem),
    cfg,
    named,
    function(i) return "help " .. i, "help/" .. i end
  )
  assert(items[0].effect == "hp" and items[0].value == 300 and not items[0].percent and items[0].targets == 4)
  assert(items[0].price == 50 and items[0].sell == 25 and items[0].battle)
  assert(items[1].category == "weapon" and items[1].races == 2 and items[1].bonus.atk == 55)
  assert(items[3].category == "bug" and items[3].plate == 4 and items[4].category == "plate")
  assert(items[5].category == "key" and items[5].flag == 2540)
end

-- the player ----------------------------------------------------------------------------------------------------------
local Items = require("src.items")
local species = {
  [77] = { name = "A", base = { race = 1, stage = 2, ability = 4 } },
  [78] = { name = "B", base = { race = 3, stage = 5, ability = 0 } },
}
local function player()
  return {
    items = {},
    flags = {},
    vars = {},
    party = {},
    reserve = {},
    farm = {},
    farms = {},
    goods = {},
    money = 0,
    points = 0,
  }
end
local content = {
  game = {
    shops = { carry = { gear = 99 }, tools = { 5, 5 } },
    special = "src.leworld",
    union = { rules = "src.lequests" },
    evolve = require("data.games.lostevo.evolve"),
    races = { [0] = "none", "one", "two", "three" },
  },
  items = items,
  species = species,
  union = {},
}
do
  local World = require("src.leworld")
  local st = player()
  content.items[20] = { id = 20, category = "goods", name = "Leftover Plate" }
  Items.add(st, content, 5, 1)
  assert(st.flags[2540], "things of the story set their flag")
  -- a Bug Plate is gone as soon as one begins with it; it can break, and the best result is kept
  assert(World.quality(st, content, 4) == 0, "a DigiPlate that one does not have")
  for _, try in ipairs({
    { 0, "broken", 0 },
    { 60, "new", 60 },
    { 50, "worse", 60 },
    { 60, "worse", 60 },
    { 90, "better", 90 },
  }) do
    Items.add(st, content, 3, 1)
    assert(#World.bugs(st, content) == 1 and World.bugs(st, content)[1].id == 3)
    World.take(st, 3)
    assert(Items.count(st, 3) == 0 and #World.bugs(st, content) == 0)
    assert(World.repaired(st, content, 3, try[1]) == try[2], try[1])
    assert(World.quality(st, content, 4) == try[3], try[1])
  end
  assert(Items.count(st, 20) == 2, "a spare plate each time it was not better")
  assert(World.query(st, content, 6, 3) == 5 and World.query(st, content, 2, 4) == 1)
  -- a save from before plates were set: all it has are; a new one begins with none
  content.items[6] = { id = 6, category = "plate" }
  World.set(st, content, 6)
  assert(st.vars.set[4] and st.vars.set[6] and not st.vars.set[5], "only plates are in trees")
  st.vars.set = {}
  assert(#World.loose(st, content) == 1 and World.loose(st, content)[1].id == 4, "what can be put into a tree")
  assert(World.query(st, content, 1, 4) == 1 and World.query(st, content, 2, 4) == 0 and not World.isSet(st, 4))
  content.plates = { [77] = { 4 }, [78] = { 4, 6 } }
  assert(World.percent(st, content, 77) == 0, "nothing is learnt from a plate that is not in its tree")
  World.bring(st, content, 78)
  assert(World.isSet(st, 4) and World.quality(st, content, 4) == 90 and World.quality(st, content, 6) == 1)
  assert(World.percent(st, content, 78) == 45)
  st.items[6], st.vars.set, content.items[6] = nil, nil, nil
  -- both plates of a Digimon count for what it can learn, half each
  content.plates = { [77] = { 4 }, [78] = { 4, 6 } }
  assert(World.percent(st, content, 77) == 90 and World.percent(st, content, 78) == 45)
  assert(World.percent(st, content, 79) == 100, "without plates it knows everything")
  st.vars.repaired = nil
  assert(World.percent(st, content, 77) == 100, "a plate from before this was counted")
  -- Lopmon: better by a quarter of what is missing, or a little worse
  local function always(n)
    return function(most) return n or most end
  end
  assert(World.lopmon(st, content, 60, always(1)) == 71 and World.lopmon(st, content, 100, always()) == 100)
  assert(World.lopmon(st, content, 60, always()) == 55 and World.lopmon(st, content, 3, always()) == 0)
  content.plates, content.items[20] = nil, nil
  st.party, st.reserve = { { id = 78 } }, { { id = 77 } }
  assert(World.able(st, content, 4) == 77 and World.able(st, content, 5) == -1)
  Items.lose(st, content, 5)
  assert(not st.flags[2540])
end

-- quests --------------------------------------------------------------------------------------------------------------
do
  local Q = require("src.lequests")
  for id = 0, 51 do
    content.union[id] = {
      id = id,
      flags = { started = 1000 + 10 * id, met = 1001 + 10 * id, done = 1005 + 10 * id },
      listed = 900,
      after = {},
      done = id == 1 and 1 or 0,
      steps = {
        { step = 1, flag = 1001 + 10 * id, text = "talk" },
        { step = 2, flag = 1002 + 10 * id, text = "one" },
        { step = 2, flag = 1003 + 10 * id, text = "other" },
      },
      last = 2,
      clears = { 1004 + 10 * id },
      takes = {},
      items = { { id = 0, n = 2 } },
      money = 100,
      points = 3,
      client = id == 1 and 77 or nil,
      personality = 2,
    }
  end
  local st, q = player(), content.union[0]
  assert(#Q.list(st, content, 0) == 0, "nobody has asked yet")
  st.flags[900] = true
  assert(select(2, Q.offered(st, content, content.union[1])) == "count")
  assert(Q.begin(st, content, 0) and not Q.begin(st, content, 2), "one at a time")
  assert(Q.state(st, q) == "talk")
  st.flags[1001] = true
  assert(Q.state(st, q) == "work")
  st.flags[1002] = true
  assert(Q.state(st, q) == "work", "both parts of a step are needed")
  st.flags[1003], st.flags[1004] = true, true
  assert(Q.state(st, q) == "report")
  Q.finish(st, content)
  assert(st.money == 100 and st.points == 3 and Items.count(st, 0) == 2)
  assert(st.flags[1005] and not st.flags[1000] and not st.flags[1003] and not st.flags[1004])
  assert(select(2, Q.offered(st, content, content.union[1])) == "client")
  st.party[1] = { id = 77, personality = 1 }
  assert(not Q.offered(st, content, content.union[1]), "another personality")
  st.party[1].personality = 2
  assert(Q.offered(st, content, content.union[1]) and Q.begin(st, content, 1) and st.party[1].favor)
  assert(Q.cancel(st, content) and not st.party[1].favor and not Q.active(st, content))
  assert(Q.count(st, content) == 1)
end

-- farm ----------------------------------------------------------------------------------------------------------------
do
  local cfg = {
    rules = "src.leislands",
    goods = { address = 0, count = 2, first = 0 },
    boards = 2,
    levels = 10,
    terrain = { list = 0, exp = 100, prices = 600 },
    music = { list = 40, exp = 1000, prices = 1500 },
    spots = { address = 1700, digimon = 8, goods = 6, firstGood = 9 },
    max = 2,
    price = 300,
    carry = 9,
    start = { digimon = 8, goods = 6 },
    day = 80,
    period = 10,
    quiet = { days = 3, friendship = 0 },
  }
  local function table_(first, step)
    local out = {}
    for i = 0, 19 do
      for r = 0, 8 do
        out[#out + 1] = first + step * i + r
      end
    end
    return s16(unpack(out))
  end
  local code = s16(2, 0, 10, 7, 1, 11)
  local function to(n) code = code .. ("\0"):rep(n - #code) end
  to(40)
  code = code .. s16(54, 0, 20, 0, 55, 0, 21, 0)
  to(100)
  code = code .. table_(100, 10)
  to(600)
  local prices = {}
  for i = 1, 20 do
    prices[i] = 100 * i
  end
  code = code .. u32(unpack(prices))
  to(1000)
  code = code .. table_(0, 1)
  to(1500)
  code = code .. u32(unpack(prices))
  to(1700)
  for i = 0, 21 do
    code = code .. s16(i, 100 + i)
  end
  local goods = u8(0, 0, 0, 0, 100, 0, 100, 0) .. s16(1, 4, 12, 3000, 648, 0, 0)
  goods = goods .. u8(0, 0, 0, 0, 100, 0, 100, 0) .. s16(9, 30, 60, 0xFFFF, 649, 0, 0)
  local own = { [0] = { id = 0, name = "Scales", price = 2000, sell = 1000 }, { id = 1, name = "Stump" } }
  local farm = require("src.rom.lefarm").load(
    Bytes.new(goods),
    Bytes.new(code),
    0,
    cfg,
    named,
    own,
    function(i) return i end
  )
  assert(farm.types[11].name == "thing 11" and farm.types[11].level == 2 and farm.types[11].price == 1200)
  assert(farm.types[11].picture[1] == 7 and farm.types[11].exp[3] == 100 + 110 + 3 and farm.music[10].tune == 55)
  assert(farm.maps[2].digimon[1][2] == 100 and farm.maps[2].goods[1][1] == 14 and farm.maps[2].goods[6][1] == 9)
  assert(farm.goods[0].levels[1].effect.what == "hp" and farm.goods[0].levels[1].effect.max == 3000)
  local e = farm.goods[1].levels[1].effect
  assert(e.what == "exp" and e.race == 3 and not e.max)

  content.farm, content.game.farm = farm, cfg
  local F, st = require("src.farm"), player()
  assert(F.add(st, content, 1) == 1 and st.farms[1].type == 10)
  assert(Items.add(st, content, 1, 1) == 1 and #st.goods == 1, "goods are kept apart from the bag")
  assert(F.put(st, content, st.goods[1], 1, 4) and st.goods[1].place == 4)
  local a, b = { id = 77, farm = 1 }, { id = 78, farm = 1 }
  st.farm = { a, b }
  local I = require("src.leislands")
  -- What somebody does: a roll for the island, what it is, which goods, whether, who, how well
  local function rolls(...)
    local list, n = { ... }, 0
    return function(k)
      n = n + 1
      return list[n] or k
    end
  end
  local own = content.species[b.id].base.race
  cfg.turns, cfg.bond, cfg.find = { most = 6 }, { { 0, 70 }, { 1, 100 } }, { { 1, 100 } }
  farm.turns = { [0] = { goods = 0, bond = 5, find = 4 }, { goods = 30, bond = 5, find = 4 } }
  local one = I.turn(st, content, 1, rolls(1, 30, 1, 100, 1, 1))
  assert(one.m == a and one.good == 1 and a.gained[0] == 30, "30 EXP for everybody")
  farm.goods[1].levels[1].effect.race = own
  assert(I.turn(st, content, 1, rolls(1, 31, 71, 1, 2)).m == b and b.gained[0] == 60, "twice for its own race")
  assert(not I.turn(st, content, 1, rolls(1, 40)), "mostly nothing")
  a.job, st.goods[1].farm = 4, nil
  assert(not I.turn(st, content, 1, rolls(1, 10)), "no goods, no luck")
  one = I.turn(st, content, 1, rolls(1, 5, 71, 1, 1))
  assert(one.good == 1 and one.m == b, "who works does nothing else")
  a.job, st.goods[1].farm = nil, 1
  -- behind an island without Digimon, and training for two races mixed up: src/fixes.lua "islands", "training"
  local Fixes, game = require("src.fixes"), content.game
  content.game = setmetatable({ id = "x", fixes = { { id = "islands" }, { id = "training" } } }, { __index = game })
  local farms, train = st.farms, I.trainings
  st.farms, a.farm, b.farm, st.goods[1].farm = { farms[1], farms[1] }, 2, 2, 2
  local effect = { what = "exp", race = own, asked = own + 1, weights = { 0, 0, 100, 0 }, values = { 0, 0, 10, 0 } }
  I.trainings = function() return { { id = 1, effect = effect } } end
  local roll = function() return 1 end
  cfg.trainings_a_day, cfg.trained = 5, 2
  assert(I.turn(st, content, 1, roll).farm == 2 and select(2, I.train(st, content, b, 1, roll)).value == 20)
  Fixes.set(content.game, "islands", false)
  Fixes.set(content.game, "training", false)
  assert(not I.turn(st, content, 1, roll) and select(2, I.train(st, content, b, 1, roll)).value == 10, "as it was")
  Fixes.off, content.game, st.farms, I.trainings = {}, game, farms, train
  a.farm, b.farm, st.goods[1].farm, a.gained, b.gained, b.trained, st.deeds, b.loyalty =
    1, 1, 1, nil, nil, nil, nil, nil
  -- its clock: every period a turn, however long the player was away
  cfg.day, cfg.period = 40, 10
  assert(not I.pass(st, content, 25, function() return 1 end) and #st.deeds == 2 and st.dayTime == 25)
  assert(not I.pass(st, content, 100, function() return 1 end) and st.dayTime == 40 and #st.deeds == 4)
  assert(I.pass(st, content, 0) and #st.deeds == 4, "the day ends after the last deed")
  do -- the Digivice draws among the islands with Digimon, not among the Digimon
    local z = { farms = { {}, {}, {} }, farm = { { farm = 3 }, { farm = 3 }, { farm = 1 } } }
    local most
    F.visit(z, content, function(n)
      most = n
      return 2
    end)
    assert(most == 2 and z.shown == 3)
  end
  st.dayTime, st.deeds, a.gained, b.gained = nil, nil, nil, nil
  assert(F.exp(st, content, 1, 1)[0] == 100 + 100 + 1)
  assert(not F.renovate(st, content, 1, "music", 10), "it costs something")
  st.money = 5000
  assert(F.renovate(st, content, 1, "music", 10) and st.money == 5000 - 1100)
  assert(F.exp(st, content, 1, 1)[0] == 201 + 11)
  assert(not F.renovate(st, content, 1, "terrain", 12), "one level after the other")
  assert(F.renovate(st, content, 1, "terrain", 11) and st.farms[1].type == 11)
  -- workshops, trainings and the Expedition Team
  do
    local race = content.species[a.id].base.race
    a.level, b.level = 5, 5
    local makes = {}
    for q = 1, 3 do
      makes[q] = { [race] = 70 + q }
    end
    content.items = content.items or {}
    content.farm.workshops = {
      stages = {},
      levels = {},
      [0] = {
        chance = 50,
        stat = "atk",
        max = 999,
        gain = { 3, 2, 1 },
        makes = makes,
        needs = {
          { { "luck", 50 }, { "level", 1 } },
          { { "luck", 20 }, { "level", 1 } },
          { { "level", 1 }, { "loyalty", 0 } },
        },
      },
    }
    content.farm.goods[1].workshop = 0
    local g = { kind = 1, level = 1, farm = 1, place = 5 }
    st.goods[#st.goods + 1] = g
    F.assign(st, content, g, a)
    assert(F.worker(st, content, g) == a and F.chance(st, content, g, a) == 50)
    F.assign(st, content, g, b)
    assert(F.worker(st, content, g) == b and not a.job, "one works at a time")
    F.assign(st, content, g, nil)
    assert(not F.worker(st, content, g))
    st.goods[#st.goods] = nil
    cfg.expedition = { count = 2, stages = 6, team = 1, least = 10, of = 120 }
    assert(F.send(st, content, a, true) and a.away and not a.farm and #F.team(st, content) == 1)
    assert(not F.send(st, content, b, true), "the team is full")
    assert(F.send(st, content, a, false, 1) and a.farm == 1 and not a.away)
    local t = { id = 0, effect = { what = "exp", race = race, weights = { 0, 0, 100, 0 }, values = { 0, 0, 25, 50 } } }
    content.farm.trainings[0], content.farm.goods[0].levels[1].training = t, 0
    cfg.trainings_a_day, cfg.trained = 1, 2
    st.goods[#st.goods + 1] = { kind = 0, level = 1, farm = 1, place = 4 }
    a.gained, a.trained = nil, nil
    assert(F.train(st, content, a, 0, function() return 1 end) and a.gained[0] == 50, "twice for its race")
    assert(a.loyalty == (require("data.rules").loyalty + 2), "it likes a training that went well")
    assert(select(2, F.train(st, content, a, 0, function() return 1 end)) == "stress")
    cfg.meal = { gives = { 1, 3, 5 }, moods = { { 67, 20, 60 }, { 0, 60, 35 } } }
    a.loyalty, a.trained = 66, 4
    assert(F.feed(st, content, a, function() return 60 end) == 1 and a.trained == 3)
    assert(select(2, F.feed(st, content, a)) == "fed")
    a.loyalty, a.fed = 67, nil
    assert(F.feed(st, content, a, function() return 81 end) == 3 and a.trained == 0)
    a.fed = nil
    assert(select(2, F.feed(st, content, a)) == "full" and not a.fed)
    st.goods[#st.goods], a.gained, a.trained = nil, nil, nil
  end
  local offers = F.offers(st, content)
  assert(#offers == 2 and F.buy(st, content, offers[1]) and #st.farms == 2 and #F.offers(st, content) == 0)
end

-- scan data and what more of it than needed is worth ----------------------------------------------------------------------
do
  local E = require("src.evolve")
  local st = { scan = {} }
  for _ = 1, 20 do
    local n = E.scanGain(st, content, 77, 0)
    assert(n >= 15 and n <= 20)
    n = E.scanGain(st, content, 78, 3)
    assert(n >= 7 and n <= 11)
  end
  st.scan[77] = 100
  for _ = 1, 20 do
    assert(E.scanGain(st, content, 77, 0) <= 2)
  end
end

-- battle --------------------------------------------------------------------------------------------------------------
do
  local L = require("src.lecombat")
  local function unit(id, spd, enemy)
    return {
      id = id,
      hp = 100,
      level = 10,
      loyalty = 100,
      enemy = enemy,
      stats = { hp = 100, spd = spd, atk = 1, def = 1 },
    }
  end
  local a, b, c = unit(77, 30), unit(78, 20), unit(78, 25, true)
  local units = { a, b, c }
  L.begin(content, units)
  local slow = function(n) return n end -- never twice in a row
  assert(L.next(units, slow) == a and L.next(units, slow) == c and L.next(units, slow) == b, "the fastest first")
  local soon = L.preview(units, 4)
  assert(soon[1] == a and soon[2] == c and soon[3] == b and soon[4] == a)
  units.last.ahead = 2
  assert(
    L.preview(units, 3)[2] == b and L.preview(units, 1, true)[1] == a,
    "the column of the original shows nobody twice"
  )
  units.last.ahead = nil
  b.hp = 0
  L.next(units, slow)
  assert(L.next(units, slow) == c and L.next(units, slow) == a, "who fell is left out")
  a.status, a.mods = { id = require("src.combat").POISON, turns = 2 }, { atk = { add = 5, turns = 1 } }
  assert(L.endTurn(a) == 10 and a.hp == 90 and a.status.turns == 2, "what lasts gets older when a turn begins")
  assert(not L.beginTurn(a, slow) and a.status.turns == 1 and not a.mods.atk)
  assert(not L.beginTurn(a, slow) and not a.status and not L.endTurn(a))
  a.ahead, a.again, a.status = 1, true, { id = require("src.combat").POISON, turns = 2 }
  assert(not L.beginTurn(a, slow) and a.ahead == 0 and a.status.turns == 2, "one turn, however much it does in it")
  a.stunned = true
  assert(L.beginTurn(a, slow) == "stunned" and not L.beginTurn(a, slow))
  a.loyalty = 10
  assert(L.beginTurn(a, function() return 1 end) == "disobeys")
end
do -- what a victory gives: traits first, then what they wear; who fell counts for nothing
  local L = require("src.lecombat")
  local function wears(hp, own, worn) return { hp = hp, gear = { exp = own + worn, shares = { exp = { own } } } } end
  assert(L.reward({ wears(5, 10, 0), wears(5, 0, 50), wears(0, 90, 90) }, "exp", 101) == 166)
  assert(L.reward({ wears(5, 0, 20), wears(5, 0, 10), wears(5, 0, 30) }, "exp", 100) == 150, "only what is more")
end
do -- "Auto": the cheapest attack it has the MP for, a best friend the strongest; without any it guards
  local L, C = require("src.lecombat"), require("src.combat")
  local function skill(id, sp, power)
    return { id = id, sp = sp, targets = 4, effects = { { type = 1, value = power } } }
  end
  local cheap, strong, dear = skill(1, 3, 10), skill(2, 9, 60), skill(3, 99, 90)
  local a = { hp = 9, sp = 20, loyalty = 50, place = 3, stats = { hp = 9 }, skills = { strong, cheap, dear } }
  local foe = { enemy = true, hp = 50, place = 2, stats = { hp = 50 } }
  local s, target = L.auto(a, { a }, { foe })
  assert(s == cheap and C.reach({ foe }, s, target)[1] == foe)
  a.loyalty = 100
  assert(L.auto(a, { a }, { foe }) == strong)
  a.sp = 0
  assert(not L.auto(a, { a }, { foe }))
  -- a confused one takes its weakest attack, still against the other side
  a.sp = 20
  s, target = L.confused(a, { a }, { foe }, function() return 1 end)
  assert(s == cheap and C.reach({ foe }, s, target)[1] == foe)
end
do -- what wild ones leave: weights out of 1000
  local loot = require("src.encounter").loot
  local list = { of = 1000, { weight = 300, item = 7 }, { weight = 100, item = 8 } }
  local function draws(v)
    return function(n)
      assert(n == 1000)
      return v
    end
  end
  assert(loot(list, nil, draws(300)) == 7 and loot(list, nil, draws(301)) == 8 and not loot(list, nil, draws(401)))
end
do -- a wild battle: a single one or the most of the place, each by its weight, only those that can come now
  local Encounter, seen = require("src.encounter"), {}
  local group = {
    area = { most = 2, one = 25 },
    pick = {
      { species = 1, percent = 90 },
      { species = 2, percent = 10 },
      { species = 3, percent = 50, when = { { 7, true }, false, { 8, false } } },
    },
  }
  local single = 0
  for _ = 1, 2000 do
    local f = Encounter.formation(group, nil, {}, math.random)
    assert(#f.members <= 2 and f.places[1] ~= f.places[2])
    if #f.members == 1 then single = single + 1 end
    for _, id in ipairs(f.members) do
      seen[id] = (seen[id] or 0) + 1
    end
  end
  assert(single > 380 and single < 620, single)
  assert(not seen[3] and seen[1] > 6 * seen[2] and seen[2] > 200)
  group.area.one, group.pick = 0, { group.pick[3] }
  assert(#Encounter.formation(group, nil, { [7] = true }, math.random).members == 2)
  group.pick[2] = { species = 1, percent = 1 }
  for _ = 1, 50 do
    assert(Encounter.formation(group, nil, { [7] = true, [8] = true }, math.random).members[1] == 1, "all have to hold")
  end
end
do -- strips of a talk: which edge, and that a scene's window at the top sends them down
  local Strip = require("src.ui.strip")
  local top, low = Strip.kind(0), Strip.kind(1)
  assert(not top.below and low.below and top.k == low.k and top.k.face == "right")
  assert(Strip.kind(2).k.face == "left" and Strip.kind(0, nil, true).below and Strip.kind(2, nil, true).k.over)
  assert(not Strip.kind(12, 0).below and Strip.kind(12, 18).below and Strip.kind(12, 9).middle)
end
do -- friendship after a battle, and what weakness is called
  local L = require("src.lecombat")
  local a, b = { hp = 10, loyalty = 40, stats = {} }, { hp = 0, loyalty = 3, stats = {} }
  local at = { stats = { atk = 100, def = 50, spd = 10 }, level = 5, hp = 9 }
  local to = { stats = { atk = 1, def = 5, spd = 10 }, level = 5, hp = 9, resist = { [4] = 400, [5] = 600 } }
  local function one() return 1 end
  local s4, s5, s1 = { element = 4, crit = 0 }, { element = 5, crit = 0 }, { element = 1, crit = 0 }
  local weak, m4 = L.damage(at, to, s4, 10, one)
  local less, m5 = L.damage(at, to, s5, 10, one)
  local usual, m1 = L.damage(at, to, s1, 10, one)
  assert(m4 == "weak" and m5 == "resist" and m1 == nil and weak > usual and usual > less)
  -- a battle that begins changes nothing of that; who comes from the reserve waits for the next round
  local c, d =
    { id = 1, hp = 5, loyalty = 7, stats = { spd = 9 } }, { id = 1, hp = 0, loyalty = 8, stats = { spd = 8 } }
  local foe = { id = 1, enemy = true, hp = 5, level = 1, stats = { spd = 1 } }
  local content = { species = { {} }, game = {} }
  local units = { c, foe }
  L.begin(content, units)
  assert(c.loyalty == 7 and L.next(units) == c)
  d.hp = 3
  L.replace(content, units, c, d)
  assert(units[1] == d and d.loyalty == 8 and L.next(units) == foe and L.next(units) == d)
  L.replace(content, units, d, c) -- away and back within one turn: it has had its turn
  L.replace(content, units, c, d)
  assert(units[1] == d and L.next(units) == foe)
  L.replace(content, units, d, c)
  L.replace(content, units, c, d)
  assert(L.next(units) == d, "had not acted yet")
  local law = require("src.lecombat").clear
  law({ a, b })
  assert(a.loyalty == 41 and b.loyalty == 1 and b.hp == 1)
end
do -- a hit ends a sleep; on several places it hurts at each, but the rest happens once; a changed defence with the fix
  local L, C = require("src.lecombat"), require("src.combat")
  local fixed = require("src.fixes")
  local game = require("data.games.lostevo.game")
  local function mon(enemy)
    local stats = { hp = 5000, atk = 60, def = 40, spd = 9 }
    return { id = 1, hp = 5000, level = 10, place = 3, enemy = enemy, stats = stats, resist = {} }
  end
  local content = { species = { { base = { stage = 3 } } }, game = game }
  local a, foe = mon(), mon(true)
  foe.parts = { [4] = setmetatable({ main = foe, place = 4, parts = false }, { __index = foe }) }
  L.begin(content, { a, foe })
  local lower = { type = 6, value = -50 }
  local hit = {
    element = 1,
    acc = 200,
    crit = 0,
    kind = 0,
    targets = 6,
    turns = 3,
    effects = { { type = 1, value = 30 }, lower },
  }
  foe.status = { id = C.SLEEP, turns = 3 }
  local function one() return 1 end
  local r = L.use(a, hit, C.reach({ foe }, hit, foe), one)
  local hurts, mods = 0, 0
  for _, x in ipairs(r) do
    hurts, mods = hurts + (x.damage and 1 or 0), mods + (x.mod and 1 or 0)
  end
  assert(hurts == 2 and mods == 1 and foe.mods.def.add == -20 and not foe.status, "awake")
  local open = L.damage(a, foe, hit, 30, one)
  fixed.set(game, "defence", false)
  L.begin(content, { a, foe })
  foe.mods = { def = { add = -20, turns = 3 } }
  local as = L.damage(a, foe, hit, 30, one)
  foe.mods = nil
  assert(open > as and as == L.damage(a, foe, hit, 30, one), "the original does not ask for it")
  fixed.set(game, "defence", true)
  hit.effects[2] = { type = 0x0E, value = 1000 }
  L.use(a, hit, C.reach({ foe }, hit, foe), one)
  assert(foe.status.id == C.SLEEP, "the second place does not wake it")
  L.use(a, hit, C.reach({ foe }, hit, foe), one)
  assert(not foe.status, "it had that one, so it wakes and stays awake")
  hit.effects = { { type = 0x0A, value = 1000 } }
  local function knock(who)
    a.hp = who
    L.use(a, hit, C.reach({ foe }, hit, foe), one, { foe }, nil, { { a }, { foe } })
    return foe.hp
  end
  assert(knock(0) > 0 and knock(1) == 0, "the last one standing is not knocked out at once")
end
do -- the cross of the menu: every way leads to a sign there is, every sign can be reached
  local menu, there, reached = require("data.games.lostevo.classic").menu, {}, { skill = true }
  for _, b in ipairs(menu) do
    there[b.id] = true
  end
  for _ = 1, #menu do
    for from in pairs(reached) do
      for _, ways in ipairs({ menu.cross[from] or {}, menu.cross.after[from] or {} }) do
        for _, to in pairs(ways) do
          assert(there[to], to)
          there[to] = "seen"
        end
      end
    end
    for id, seen in pairs(there) do
      if seen == "seen" then reached[id] = true end
    end
  end
  for id in pairs(there) do
    assert(reached[id], id)
  end
end
-- A figure that looks to the right is the one that looks to the left, mirrored by a scale below zero
do
  local nitro = require("src.rom.nitro")
  local function u16(...)
    local out = {}
    for i, v in ipairs({ ... }) do
      out[i] = string.char(v % 256, math.floor(v / 256) % 256)
    end
    return table.concat(out)
  end
  assert(nitro.mirrored and nitro.mirrored(1, u16(3, 0, 0xF000, 0xFFFF, 0x1000, 0), 0))
  assert(not nitro.mirrored(1, u16(3, 0, 0x1000, 0, 0x1000, 0), 0) and not nitro.mirrored(0, u16(3), 0))
  local f, B = {}, require("src.rom.bytes")
  nitro.shifted(1, B.new(u16(3, 0x4000, 0xF800, 0xFFFF, 0x800, 0, 0xFFFE, 5)), 0, f)
  assert(math.abs(f.turn - math.pi / 2) < 1e-9 and f.sx == 0.5 and f.sy == 0.5 and f.dx == -2 and f.dy == 5)
  f = {}
  nitro.shifted(1, B.new(u16(3, 0, 0xF000, 0xFFFF, 0x1000, 0, 0, 0)), 0, f)
  nitro.shifted(2, B.new(u16(3, 0, 0, 0)), 0, f)
  assert(next(f) == nil, "only mirrored")
end
-- The page of the forms: one step back and one on; what lacks a plate is only a shape and comes last
do
  local Evolve = require("src.evolve")
  local function sp(name, stage, more)
    more.name, more.stage = name, stage
    more.base = { level = 1, stage = stage, aptitude = 10, statType = 1 }
    return more
  end
  local content = {
    game = {
      evolve = { near = true, oneStep = true, isSet = require("src.leworld").isSet },
      conditions = {},
      ownStages = true,
    },
    evolve = {
      aptitude = setmetatable({}, {
        __index = function()
          return setmetatable({}, { __index = function() return 0 end })
        end,
      }),
    },
    plates = { [4] = { 900 } },
    species = {
      sp("a", 0, { evolutions = { { target = 3, level = 1, needs = {}, path = {} } } }),
      sp("b", 0, { evolutions = { { target = 3, level = 1, needs = {}, path = {} } } }),
      sp("c", 1, {
        evolutions = {
          { target = 4, level = 5, needs = {}, path = {} },
          { target = 5, level = 9, needs = {}, path = {} },
          { target = 6, level = 5, needs = {}, path = { 901 } },
        },
        before = { { id = 1, level = 5, needs = {}, path = {} }, { id = 2, level = 9, needs = {}, path = {} } },
      }),
      sp("d", 2, { evolutions = { { target = 7, level = 1, needs = {}, path = {} } } }),
      sp("e", 2, { evolutions = {} }),
      sp("f", 2, { evolutions = {} }),
      sp("g", 3, { evolutions = {} }),
    },
  }
  local m = { id = 3, level = 6, aptitude = 10, forms = { [0] = 1, [1] = 3 } }
  local state = { items = {}, party = { m }, flags = {}, vars = { set = {} } }
  local c = Evolve.columns(state, content, m, {}, 2)
  assert(#c == 3 and #c[1].forms == 2 and c[2].forms[1].now and #c[3].forms == 3, "one step each way")
  assert(c[1].forms[1].ok and not c[1].forms[2].ok, "going back has conditions")
  local first, second, third = unpack(c[3].forms)
  assert(first.id == 5 and first.open and not first.ok, "known, but its level is missing")
  assert(second.id == 4 and second.unknown and not second.ok and third.id == 6 and third.unknown)
  state.items[900] = 1
  assert(Evolve.columns(state, content, m, {}, 2)[3].forms[2].unknown, "a plate has to be in its tree")
  state.vars.set[900] = true
  c = Evolve.columns(state, content, m, { [3] = 5 }, 3)
  assert(c[3].forms[1].id == 4 and c[3].forms[1].ok and c[3].at == 2 and c[3].forms[3].unknown)
end

-- The gallery of the DigiEggs: texts and what hatches, FFFF ends the list
do
  local function u16(n) return string.char(n % 256, math.floor(n / 256)) end
  local rec = "\0\0" .. u16(9999) .. u16(1) .. u16(2079) .. u16(2133) .. u16(2187) .. ("\0"):rep(8)
  rec = rec .. u16(55) .. u16(40) .. u16(64) .. u16(60) .. u16(0xFFFF) .. ("\0"):rep(14)
  local kinds = require("src.rom.leeggs").load(require("src.rom.bytes").new("??" .. rec .. rec), 2, 2).kinds
  local e = kinds[2]
  assert(#rec == 44 and #kinds == 2 and e.hidden == 2079 and e.criteria == 2133 and e.hatch == 2187)
  assert(#e.born == 2 and e.born[1] == 55 and e.born[2] == 64)
end

-- Shadows: their size stands with the picture of somebody; colour behind a map only where the layers leave holes
do
  local Nitro, LeMaps, LostEvo = require("src.rom.nitro"), require("src.rom.lemaps"), require("src.rom.lostevo")
  local function u16(v) return string.char(v % 256, math.floor(v / 256) % 256) end
  local function u32(v) return u16(v % 65536) .. u16(math.floor(v / 65536)) end
  local data = u16(4) .. u16(1) .. u32(8) .. u32(24) .. u32(28) .. u32(32) .. u32(36)
  data = data .. u32(1) .. u32(3) .. u32(0) .. u32(0xFFFFFFDA)
  local block = u16(1) .. u16(0) .. u32(24) .. u32(0) .. u32(0) .. u32(0) .. u32(24) .. "TACU" .. u32(8 + #data) .. data
  local function file(b)
    return "RECN" .. u16(0xFEFF) .. u16(0x100) .. u32(24 + #b) .. u16(16) .. u16(1) .. "KBEC" .. u32(8 + #b) .. b
  end
  local m = Nitro.marks(file(block))
  assert(#m == 4 and m[1] == 1 and m[2] == 3 and m[3] == 0 and m[4] == -26, "written as decimal digits")
  assert(#Nitro.marks(file(block:sub(1, 20) .. u32(0))) == 0, "a picture without them")
  local all = { w = 8, h = 8, count = 3, rgba = "", anims = { [0] = "none", "small", "middle", "large" } }
  assert(
    LostEvo.shadow(all, 2).anims[0] == "middle" and LostEvo.shadow(nil, 2) == nil and LostEvo.shadow(all, 9) == nil
  )
  local a, b = { w = 4, h = 1, index = "\0\0\1\2" }, { w = 4, h = 1, index = "\0\3\0\3" }
  assert(
    LeMaps.open({ a }) == 0.5 and LeMaps.open({ a, b }) == 0.25 and LeMaps.open({ { w = 1, h = 1, index = "\1" } }) == 0
  )
end

-- the few px where no layer of a map shows anything get the colour behind, one that neither the picture nor a cycle uses
do
  local Lemaps = require("src.rom.lemaps")
  local function layer(index) return { w = 2, h = 2, index = index, palette = {} } end
  local a, b = layer("\0\255\0\1"), layer("\0\0\2\0")
  Lemaps.plug({ a, b }, { 1, 0, 0 }, { [254] = true })
  assert(a.index == "\253\255\0\1" and b.index == "\0\0\2\0")
  assert(a.palette[253] == "\255\0\0\255" and Lemaps.open({ a, b }) == 0)
end

print("Lost Evolution tests passed")
