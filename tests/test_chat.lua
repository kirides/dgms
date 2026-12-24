-- What Digimon on the farm say without a favour, with an invented table: luajit tests/test_chat.lua
package.path = "./?.lua;" .. package.path
love = love or { math = { random = math.random } }
local C, F = require("src.chat"), require("src.farm")
local own = { lines = {}, weights = { 38, 46, 54, 62, 68, 74, 80, 82, 87, 92, 100 }, gifts = { 1, 2, 3, 4, 5 } }
for t = 0, 0x49 do
  own.lines[t] = { 10 * t, 10 * t + 1, 10 * t + 2, 10 * t + 3, 10 * t + 4 }
end

local function species(race, stage)
  return { base = { race = race }, name = "S" .. race, evolutions = {}, stage = stage }
end
local content = {
  game = {
    races = { [0] = "Dragon", "Beast" },
    stages = { { 2, 0 }, { 9, 2 } },
    farm = { talk = { stress = 15, friendship = 4 }, max = 4, places = 8, start = {} },
  },
  species = { species(0), species(1) },
  itemName = tostring,
  items = {
    { category = "use" },
    { category = "use" },
    { category = "use" },
    { category = "use" },
    { category = "use" },
  },
  farm = {
    chat = { files = 8, [0] = own },
    foodByStage = { [0] = 5, 5, 5, 5, 5, 5 },
    types = {
      [0] = {
        id = 0,
        name = "Plain",
        good = 0,
        bad = 1,
        digimon = { 4 },
        goods = { 4 },
        exp = { 0 },
        food = { 0 },
        rate = {},
      },
      { id = 1, name = "Hill", good = 1, digimon = { 4 }, goods = { 4 }, exp = { 0 }, food = { 0 }, rate = {} },
    },
    goods = {
      [3] = { levels = { { effect = { what = "atk" } } } },
      [4] = { levels = { { effect = { what = "exp", race = 0 } } } },
    },
  },
}
local function fresh()
  local s = {
    party = {},
    reserve = {},
    farm = {},
    flags = {},
    items = {},
    goods = {},
    owned = { [1] = true, [2] = true },
    time = 3 * 3600 + 7 * 60,
    food = 1000,
    rank = 9,
  }
  s.farms = { { type = 0, digimon = 1, goods = 1, exp = 1, food = 1 } }
  local m = { id = 1, name = "Ada", level = 1, loyalty = 60, stress = 30, farm = 1 }
  s.farm[1] = m
  return s, m
end
local said
local function text(file, i, ins)
  assert(file == 8)
  said = ins
  return i
end

-- rolls: what the dice show, one after the other. Returns topic, the texts and the talk itself
local function talk(s, m, rolls, answer)
  local n = 0
  local t = C.talk(s, content, m, text, function(k)
    n = n + 1
    local v = rolls[n] or 1
    assert(v <= k)
    return v
  end)
  local out, q = {}, t:resume()
  while q.type ~= "stop" do
    if q.type == "say" then
      out[#out + 1] = q.text
      q = t:resume()
    else
      out[#out + 1] = q.options
      q = t:resume(answer)
    end
  end
  return t.topic, out, t
end

local s, m = fresh()
local topic, out = talk(s, m, { 1, 8 })
-- small talk; the first talk does it good
assert(topic == 7 and #out == 5 and out[1] == 70 and m.talked and m.loyalty == 64 and m.stress == 15)
assert(talk(s, m, { 39 }) == 0x11 and m.loyalty == 64 and talk(s, m, { 47 }) == 0x13)
assert(talk(s, m, { 55 }) == 0x19 and talk(s, m, { 63 }) == 0x1F) -- plenty of food; the highest rank
s.food = 0
assert(talk(s, m, { 55 }) == 0x17)
assert(
  talk(s, m, { 69 }) == 0x20 and said[0] == " 3" and said[1] == " 7" and talk(s, m, { 75 }) == 0x21 and said[0] == "  2"
)
assert(talk(s, m, { 93 }) == 0x29 and talk(s, m, { 81, 3 }) == 2 and not next(s.items)) -- nothing given twice a day

-- presents and questions
s, m = fresh()
topic, out = talk(s, m, { 81 })
assert(topic == 0x22 and s.items[5] == 1)
s, m = fresh()
topic, out = talk(s, m, { 83, 1 }, 0) -- right answer first
assert(topic == 0x23 and out[2][1] == 351 and out[3] == 353 and s.items[1] == 1)
s, m = fresh()
topic, out = talk(s, m, { 83, 2 }, 0)
assert(out[2][1] == 352 and out[3] == 354 and not next(s.items))
s, m = fresh()
m.id = 2
topic = talk(s, m, { 83, 2 }, 1)
assert(topic == 0x24 and s.items[2] == 1)
s, m = fresh()
topic = talk(s, m, { 88, 1 }, 1)
assert(topic == 0x27 and m.stress == 20) -- +5 for the wrong one, -15 for the talk
s, m = fresh()
talk(s, m, { 81 })
assert(m.news.plain and talk(s, m, { 9 }) == 8 and not m.news.plain, "small talk once after a present")
assert(talk(s, m, { 55 }) >= 0x17, "then by chance again")

-- news, each once
s, m = fresh()
local n = { id = 2, name = "Bo", loyalty = 60 }
s.farm[2] = n
assert(F.place(s, content, n) and n.news.intro and m.news.mon)
assert(talk(s, n, {}) == 0x2A and talk(s, n, {}) == 0)
assert(talk(s, m, {}) == 0x3F and said[0] == "Bo" and talk(s, m, {}) == 0)
F.put(s, content, { kind = 4, level = 1 }, 1)
s.goods[1] = { kind = 4, farm = 1, place = 1 }
assert(talk(s, m, {}) == 0x41 and talk(s, n, {}) == 0) -- good for its race only
F.add(s, content, 1)
assert(talk(s, m, {}) == 0x3C and said[0] == "Hill" and talk(s, n, {}) == 0x3A)
m.loyalty = 5
assert(talk(s, m, {}) == 0x38 and talk(s, m, {}) == 0)
m.loyalty = 15
assert(talk(s, m, {}) == 0x39)
-- Dawn and Dusk: trainings and the island's own food count, there is no stress, the right answer to a wish is good for
-- the friendship
local I = require("src.islands")
content.farm.chat.trains, content.farm.music, content.farm.needs = true, {}, { [0] = 10, 10, 10, 10, 10, 10 }
content.game.farm =
  { rules = "src.islands", talk = { friendship = 4 }, max = 4, places = 8, start = {}, trainings_a_day = 5 }
content.farm.goods[5] = { size = 0, levels = { { effect = { what = "food", value = 10 } } } }
s, m = fresh()
m.stress = nil
assert(
  talk(s, m, { 47 }) == 0x13 and m.loyalty == 64 and m.talked and m.stress == nil,
  "no training yet; the first talk"
)
m.trained = 2
assert(talk(s, m, { 47 }) == 0x14 and m.loyalty == 64)
m.trained = 4
assert(talk(s, m, { 47 }) == 0x15)
m.trained = 5
assert(talk(s, m, { 47 }) == 0x16)
assert(talk(s, m, { 55 }) == 0x17, "nothing to eat there")
s.goods = { { kind = 5, farm = 1, place = 1, level = 1 } }
assert(talk(s, m, { 55 }) == 0x18, "just enough")
s.goods[2] = { kind = 5, farm = 1, place = 2, level = 1 }
assert(talk(s, m, { 55 }) == 0x19)
content.farm.goods[5].levels[1].effect.value = 8
assert(talk(s, m, { 55, 3 }) == 2, "in between: small talk")
s, m = fresh()
assert(talk(s, m, { 88, 1 }, 1) == 0x27 and m.loyalty == 59, "-5 for the wrong answer, +4 for the talk")
s, m = fresh()
assert(talk(s, m, { 93, 6 }) == 5, "nothing it could become: small talk")
own.own = { [2] = 1 }
s, m = fresh()
m.news = { intro = true }
assert(talk(s, m, {}) == 0x2E and not m.news.intro, "its own introduction")

content.farm.chat = nil
assert(C.talk(s, content, m, text) == nil)
-- the reader: one personality, two topics
do
  local Bytes = require("src.rom.bytes")
  local function h(...)
    local o = {}
    for i, v in ipairs({ ... }) do
      v = v % 65536
      o[i] = string.char(v % 256, math.floor(v / 256))
    end
    return table.concat(o)
  end
  local code = h(116, 0, 136, 0, 158, 0, 168, 0)
    .. h(7, 8, -1, -1, -1)
    .. h(1, 2, 3, 4, 5)
    .. h(1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11)
    .. h(21, 22, 23, 24, 25)
    .. h(98, -1, 30)
  local t = require("src.rom.farm").chat(
    Bytes.new(code),
    100,
    { address = 100, count = 1, topics = 2, files = 1, own = 3, trains = true }
  )
  assert(
    t.files == 1
      and t.trains
      and #t[0].lines[0] == 2
      and t[0].lines[1][5] == 5
      and t[0].weights[11] == 11
      and t[0].gifts[5] == 25
  )
  assert(t[0].own[0] == 98 and t[0].own[1] == nil and t[0].own[2] == 30)
end
print("chat: ok")
