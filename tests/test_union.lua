-- The quests of the unions in Dawn and Dusk with invented records. No ROM needed.
local Bytes = require("src.rom.bytes")
local Reader = require("src.rom.dwquests")
local Union = require("src.union")
local App = require("src.app")

local function u16(...)
  local o = {}
  for i, v in ipairs({ ... }) do
    o[i] = string.char(v % 256, math.floor(v / 256) % 256)
  end
  return table.concat(o)
end
local cfg = { address = 0x1000, count = 2, noFlag = 0x5B6, people = 100, texts = { title = 1, about = 2, needs = 3 } }
local lists = 0x1000 + 2 * 68
local steps, looks, takes = u16(1, 500, 41, 2, 501, 42), u16(200, 1, 201, 0, 0xFFFF), u16(9, 0xFFFF)
local function quest(area, kind, first, who, done, after, bits)
  return u16(
    0xEC + 7,
    3 + 256 * area,
    2 + 256 * kind,
    40 + 256 * 2,
    2,
    0,
    lists,
    0,
    lists + #steps,
    0,
    0,
    0,
    lists + #steps + #looks,
    0,
    750,
    0,
    12,
    0,
    30,
    0,
    first,
    first + 1,
    first + 2,
    first + 3,
    first + 4,
    who,
    9999,
    0,
    done,
    after,
    0xFFFF,
    0,
    bits,
    0
  )
end
local code = quest(4, 0, 40, 100, 0, 0xFFFF, 255) .. quest(5, 1, 60, 8, 1, 77, 2) .. steps .. looks .. takes
assert(#code == 2 * 68 + #steps + #looks + #takes)
local list = Reader.load(
  code,
  0x1000,
  Bytes.new(u16(200, 203, 0xFFFF)),
  0,
  cfg,
  function(file, id) return file .. ":" .. id end
)
local a, b = list[0], list[1]
assert(
  a.map == 7
    and a.trigger == 3
    and a.area == 4
    and a.stars == 2
    and a.kind == 0
    and a.title == "1:0"
    and b.needs == "3:1"
)
assert(
  #a.steps == 2
    and a.steps[2].text == 501
    and a.steps[2].flag == 42
    and #a.looks == 2
    and a.looks[2][2] == false
    and a.takes[1] == 9
)
assert(
  a.money == 750
    and a.item == 12
    and a.points == 30
    and a.flags.started == 40
    and a.flags.done == 44
    and a.person == 100
)
assert(
  b.species == 8
    and b.person == nil
    and b.done == 1
    and #b.after == 1
    and b.after[1] == 77
    and b.one == 40
    and b.most == 2
)
assert(#list.first == 2 and list.first[2] == 203)

-- The scripts of both games call the first counter 0; in the second game (kinds 5 to 9) it has the quests of kind 5.
assert(
  Union.counter({ game = { union = { kinds = { 0, 4 } } } }, 1) == 1
    and Union.counter({ game = { union = { kinds = { 5, 9 } } } }, 0) == 5
)

local content = {
  union = list,
  items = { [12] = { category = "key" } },
  game = {
    union = {
      count = 2,
      kinds = { 0, 4 },
      main = { 0 },
      open = 300,
      finished = 320,
      looks = { from = 200, count = 4, gone = 2, come = 2, step = 50 },
    },
  },
}
local s = {
  party = { { id = 8, personality = 0 } },
  reserve = {},
  farm = {},
  flags = {},
  vars = {},
  items = { [9] = 1 },
  money = 0,
  points = 0,
}
App.content, App.state = content, s
local f = s.flags
Union.new(s, content)
assert(f[200] and f[250] and f[203] and f[253])
assert(Union.offered(s, content, a) and select(2, Union.offered(s, content, b)) == "story")

Union.begin(s, content, 0)
assert(
  f[40]
    and f[200]
    and not f[201]
    and s.items[9] == nil
    and #Union.steps(s, a) == 0
    and select(2, Union.steps(s, a)) == 500,
  "the first step is what to do now"
)
assert(not Union.cancel(s, content) and not Union.ready(s, content) and Union.report(s, content) == nil)
f[41], f[43], f[200], f[202] = true, true, nil, true -- the place changes with it
assert(
  #Union.steps(s, a) == 1
    and Union.steps(s, a)[1] == 500
    and select(2, Union.steps(s, a)) == 501
    and Union.ready(s, content)
)
assert(Union.report(s, content) == a and s.money == 750 and s.points == 30 and s.items[12] == 1)
assert(
  f[44]
    and f[324]
    and s.vars.quest == -1
    and not f[250]
    and not f[200]
    and f[252]
    and f[202]
    and Union.count(s, content) == 1
)

f[77] = true
assert(select(2, Union.offered(s, content, b)) == "client") -- its personality is not the one that asks
s.party[1].personality = 1
b.link = 1 -- a connection to another player is not asked for
assert(
  Union.offered(s, content, b)
    and #Union.list(s, content, 1) == 1
    and Union.list(s, content, 0)[1].state == "done"
    and #Union.list(s, content) == 0
)
Union.begin(s, content, 1)
f[61], f[305], f[66] = true, true, true
assert(Union.list(s, content)[1].state == "active")
assert(Union.cancel(s, content) and not f[60] and not f[61] and not f[66] and not f[305] and s.vars.quest == -1)

-- A quest of the other city in an old save is dropped, also one of the story; the own ones stay
Union.begin(s, content, 0)
Union.repair(s, content)
assert(s.vars.quest == 0)
content.game.union.kinds = { 5, 9 }
Union.repair(s, content)
assert(s.vars.quest == -1 and not f[40])
print("union tests passed")
