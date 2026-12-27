-- Favours with invented records and an invented talk: luajit tests/test_quests.lua
package.path = "./?.lua;" .. package.path
local Bytes = require("src.rom.bytes")
local Script = require("src.rom.mapscript")
local Reader = require("src.rom.quests")
local Q = require("src.quests")
local St = require("src.state")
local function w(...)
  local o = {}
  for _, v in ipairs({ ... }) do
    v = v % 65536
    o[#o + 1] = string.char(v % 256, math.floor(v / 256))
  end
  return table.concat(o)
end

-- rank 1, 500 points, asked by species 3, any farm, no goods, two allies of race 4, level 7, personalities 1 and 2
local cfg = {
  count = 2,
  script = 0,
  talk = { first = 10, personality = 6, quests = 10 },
  result = 0x18,
  flags = { known = 300, accepted = 100, done = 200 },
  stages = { { 3, 0 }, { 5, 5 }, { 9, 3 } },
  progress = { [0] = { flags = { 40 }, species = 6, scan = 50 } },
}
local rec = w(1, 0, 500, 0, 3, 255, 9999, 2104, 0x0702, 0, 0, 0, 30, 0xFFFF, 20, 6)
local a = Reader.record(rec, 0, 50)
assert(
  a.needs.rank == 1
    and a.needs.points == 500
    and a.needs.who.species == 3
    and a.needs.goods == nil
    and a.needs.level == 7
)
assert(a.needs.allies.count == 2 and a.needs.allies.of.race == 4 and a.needs.personalities == 6)
assert(a.reward.points == 30 and a.reward.item == nil and a.reward.money == 20 and a.reward.friendship == 50)
assert(Reader.selector(9999) == nil and Reader.selector(2002).personality == 2 and Reader.selector(2203).stage == 3)
local b = Reader.record(w(0, 0, 0, 0, 9999, 255, 9999, 6, 0x00FF, 0, 0, 0, 5, 0xFFFF, 0, 255), 1, 50)
assert(b.needs.allies.none and b.needs.allies.of.species == 6 and b.needs.who == nil)

-- The talk of quest 0: hand in, else give up or go on; asking.
local ops = {
  [0x04] = 2,
  [0x06] = 2,
  [0x09] = 1,
  [0x0A] = 1,
  [0x18] = 0,
  [0x2E] = 2,
  [0x32] = 3,
  [0x102] = 2,
  [0x104] = 3,
  [0x106] = 5,
  [0x108] = 3,
}
local parts, size = {}, 0
local function add(...)
  local s = w(...)
  parts[#parts + 1] = s
  size = size + #s
end
add(0x2E, 0x8021, 99)

add(0x06, 24, 0x8000 + 100) -- accepted?
add(0x06, 12, 0x8000 + 40, 0x0A, 100, 0x09, 200, 0x2E, 0x8021, 3, 0x18) -- ready: done
add(0x0A, 100, 0x2E, 0x8021, 4, 0x18)
local here = size
add(0x108, 27, 0x8001, 0)
add(0x06, 24, 0x8000 + 50)
add(0x104, 0x8001, 0x8002, 0, 0x102, 0x8001, 7, 0x106, 0x8001, 0, 8, 9, 1)
add(0x32, 7, 10, 0, 0x09, 100, 0x2E, 0x8021, 1, 0x18)
add(0x2E, 0x8021, 2, 0x18)
add(0x18)
local text = table.concat(parts)
-- jumps count words from behind the opcode: aim the two tests at the right places
local function patch(at, target) text = text:sub(1, at + 2) .. w((target - at - 2) / 2) .. text:sub(at + 5) end
patch(6, here)
local readyAt = 12
patch(readyAt, readyAt + 6 + 4 + 4 + 6 + 2)
patch(here, #text - 2)
patch(here + 8, #text - 2)
local askAt = here + 8 + 6 + 8 + 6 + 12
patch(askAt, askAt + 8 + 4 + 6 + 2)
local code = Bytes.new(text)
Reader.scan(code, ops, 0, { [0] = a }, { count = 2, flags = cfg.flags })
assert(a.ready == 40 and a.needs.flags[50] == true, "flags from the talk")

local content = { quests = { [0] = a, b }, game = { quests = cfg, starters = {} }, species = {}, count = 0, maps = {} }
for i = 0, 8 do
  content.species[i] = { id = i, name = "S" .. i, race = i == 6 and 4 or 1 }
end
content.maps.script = function(_, state, host, more)
  local env = {
    code = code,
    ops = ops,
    start = 0,
    mapOf = function() end,
    flags = state.flags,
    vars = state.vars,
    items = state.items,
    host = host,
    text = function(f, i) return f .. ":" .. i end,
    itemName = tostring,
    names = tostring,
  }
  for k, v in pairs(more) do
    env[k] = v
  end
  return Script.new(env)
end
local m = St.newMon(content, 3, 8)
m.personality, m.loyalty = 2, 70
local s = {
  party = { St.newMon(content, 1, 1) },
  reserve = {},
  farm = { m },
  flags = { [50] = true, [201] = true },
  vars = {},
  items = {},
  scan = {},
  money = 0,
  food = 0,
  rank = 0,
  points = 500,
}
local function why() return select(2, Q.meets(s, content, a, m)) end
assert(why() == "rank")
s.rank = 1
assert(why() == "allies")
for _ = 1, 2 do
  s.farm[#s.farm + 1] = St.newMon(content, 6, 1)
end
m.personality = 3
assert(why() == "personalities")
m.personality = 2
m.level = 6
s.best = nil
assert(why() == "level")
m.level = 8
assert(why() ~= "level")
m.level = 6
assert(why() ~= "level", "the highest level so far counts")
m.level = 8
s.flags[50] = nil
assert(why() == "flags")
s.flags[50] = true
assert(Q.offer(s, content, m) == a and Q.offer(s, content, s.party[1]) == nil)
assert(
  Q.is(content, { id = 4 }, { stage = 3 }, true) and not Q.is(content, { id = 4 }, { stage = 3 }),
  "stage 5 counts as 3 for allies"
)
-- how many species were met: it stays when the scan data is used up, and one that is there twice counts once
do
  local c = { game = { save = { met = 1000, twins = true } }, species = {}, count = 5 }
  for i = 0, 4 do
    c.species[i] = { id = i, walker = i == 4 and 1 or i }
  end
  local st = { flags = {}, scan = { [2] = 30 }, owned = { [0] = true } }
  assert(Q.met(st, c) == 2)
  st.scan[2] = 0
  Q.meet(st, c, 4)
  Q.meet(st, c, 1)
  assert(Q.met(st, c) == 3 and st.flags[1001] and not st.flags[1004])
end

-- what is counted: bosses count as one of their kind, and there is an end
do
  local c = { game = { save = { met = 1000 }, quests = { count = 2, flags = { done = 10 } } }, quests = {}, count = 4 }
  c.species = { [0] = { name = "A" }, { name = "B" }, { name = "C" }, { name = "B, the boss", of = 1, listed = false } }
  for i = 0, 2 do
    c.species[i].id, c.species[i].listed = i, true
  end
  local st = { flags = { [10] = true }, scan = {}, owned = { [2] = true }, party = { { id = 2, level = 7 } }, met = {} }
  Q.tally(st, c, "seen", 3)
  Q.tally(st, c, "seen", 1)
  for _ = 1, 1001 do
    Q.tally(st, c, "beaten", 0)
  end
  assert(st.seen[1] == 2 and not st.seen[3] and st.beaten[0] == 999)
  Q.struck(st, 40)
  Q.struck(st, 12)
  local r = Q.record(st, c)
  assert(r.dex == 333 and r.quests == 500 and r.beaten == 999 and r.damage == 40 and r.level == 7)
end

-- the DigiDex: who is in it, who is named, who was had
do
  local c = {
    game = { save = { met = 1000, twins = true, neverMet = { 4, 4 } } },
    species = {},
    count = 5,
    more = { 10001 },
  }
  local names = { [0] = "A", "Boss", "C", "C again", "Egg", [10001] = "Guest" }
  for id, name in pairs(names) do
    local listed = id == 0 or id == 2 or id == 10001
    c.species[id] = { name = name, walker = id == 3 and 2 or id, dex = "x", base = { listed = listed } }
  end
  local st = { flags = {}, scan = {}, owned = {}, party = { { id = 0 } } }
  local rows, met, had = Q.gallery(st, c)
  assert(#rows == 3 and met == 1 and had == 1)
  assert(rows[2].id == 2 and rows[2].number == 2 and not rows[2].met and rows[3].id == 10001 and rows[3].number == 3)
  for _, id in ipairs({ 1, 3, 4, 10001 }) do
    Q.meet(st, c, id)
  end
  assert(st.flags[1001] and not st.flags[1004], "a boss leaves a flag, an egg does not")
  rows, met, had = Q.gallery(st, c)
  assert(#rows == 3 and met == 3 and had == 1, "the twin counts for the first one, the boss has no row")
  st.flags[1002] = nil
  rows, met = Q.gallery(st, c)
  assert(met == 3 and not rows[2].met, "the boss counts")
  st.flags[1002] = true
  rows = Q.gallery(st, c)
  assert(rows[1].had and rows[2].met and not rows[2].had and rows[3].met)
  st.owned[3] = true
  assert(select(3, Q.gallery(st, c)) == 2)
end

local function talk(answer)
  local t = Q.talk(s, content, m, {})
  local q, first = t:resume(), nil
  while q.type ~= "stop" do
    if q.type == "say" then
      first = q
      q = t:resume(true)
    elseif q.type == "choice" then
      assert(q.options[2] == "22:9")
      q = t:resume(answer)
    else
      q = t:resume()
    end
  end
  return first, Q.finish(s, content, m)
end
local said, r = talk(1)
assert(said.text == "22:7" and said.name == "S3" and r == "declined", "file of the personality")
said, r = talk(0)
assert(r == "accepted" and m.favor and Q.active(s, content) == a and s.flags[300])
assert(
  Q.talk(s, content, s.farm[2], {}) == nil and not St.swap(s, m, nil, "reserve"),
  "it waits, the others are silent"
)
local list = Q.list(s, content)
assert(list[1].state == "active" and not list[1].ready and list[2].state == "done")
said, r = talk()
assert(r == "dropped" and not m.favor and not Q.active(s, content))
talk(0)
s.scan[6] = 50
Q.refresh(s, content)
assert(s.flags[40] and Q.list(s, content)[1].ready)
local reward
said, r, reward = talk()
assert(
  r == "done"
    and reward == a.reward
    and s.points == 530
    and s.food == 0
    and s.money == 20
    and m.loyalty == 100
    and Q.count(s, content) == 2
    and not m.favor
)
assert(why() == "finished")
print("quest tests passed")
