-- What needs wireless in the originals and does not here: luajit tests/test_offline.lua
package.path = "./?.lua;" .. package.path
local Fixes, Offline = require("src.fixes"), require("src.offline")
local function need(t, v) return { { type = t, value = v } } end

-- World DS
local ds = { game = require("data.games.dwds.game"), species = {}, groups = {} }
for id = 0, 300 do
  ds.species[id] = { id = id, evolutions = {} }
end
local omni = { target = 242, level = 62, needs = need(21, 242) }
local before = { { target = 1, level = 5, needs = {} }, omni }
ds.species[144].evolutions = before
local function group(area, step, ...)
  local g = { area = area, step = { 200, step }, slots = {} }
  for i, r in ipairs({ ... }) do
    g.slots[i] = { rate = r, members = { i }, places = { 1 }, species = i }
  end
  return g
end
ds.groups = {
  [0] = group(1, 400, 3000, 4000, 3000),
  group(1, 0, 4000, 6000),
  group(13, 400, 10000),
  group(7, 400, 5000, 5000),
  group(18, 400, 5000, 5000),
}
local slots = ds.groups[0].slots

Offline.apply(ds)
local e = ds.species[144].evolutions
assert(
  #e == 2 and e[2].target == 242 and e[2].needs[1].type == 17 and e[2].needs[1].value == 90,
  "instead of the old one"
)
assert(
  ds.species[78].evolutions[1].target == 71
    and ds.species[71].degeneratesTo == 78
    and ds.species[242].degeneratesTo == nil
)
local g = ds.groups[0].slots
assert(
  #g == 4
    and g[4].species == 9
    and g[4].rate == 1500
    and g[4].places[1] == 3
    and g[2].rate == 2500
    and slots[2].rate == 4000,
  "from the most frequent"
)
assert(
  #ds.groups[1].slots == 2 and #ds.groups[2].slots == 1 and #ds.groups[3].slots == 2,
  "other steps, one alone, other areas"
)
assert(
  ds.groups[4].slots[1].rate == 3800 and ds.groups[4].slots[2].rate == 5000 and ds.groups[4].slots[3].species == 13
)
for _, group in pairs(ds.groups) do
  local sum = 0
  for _, s in ipairs(group.slots) do
    sum = sum + s.rate
  end
  assert(sum == 10000)
end
Offline.apply(ds)
assert(#ds.groups[0].slots == 4 and #ds.species[78].evolutions == 1, "twice is like once")
Fixes.set(ds.game, "wild", false)
Offline.apply(ds)
assert(ds.groups[0].slots == slots and #ds.species[78].evolutions == 1, "each by itself")
Fixes.set(ds.game, "wild", true)
Fixes.set(ds.game, "routes", false)
Offline.apply(ds)
assert(#ds.groups[0].slots == 4 and ds.species[144].evolutions == before)
Fixes.set(ds.game, "wild", false)
Offline.apply(ds)
assert(
  ds.species[144].evolutions == before
    and ds.groups[0].slots == slots
    and ds.species[71].degeneratesTo == nil
    and #ds.species[78].evolutions == 0,
  "as in the ROM"
)

-- Dawn and Dusk
for _, name in ipairs({ "dawn", "dusk" }) do
  local c = { game = require("data.games." .. name .. ".game"), species = {}, groups = {} }
  for id = 65, 100 do
    c.species[id] = { id = id, evolutions = {} }
  end
  c.species[69].evolutions = {
    { target = 70, level = 9, needs = { { type = 22, value = 70 }, { type = 15, value = 30 } } },
    { target = 71, level = 9, needs = need(22, 70) },
  }
  c.species[70].degeneratesTo, c.species[70].degenerateNeeds = 69, need(22, 69)
  for i = 0, 60 do
    c.groups[i] = { pick = {} }
  end
  for _, w in ipairs(c.game.offline.wild) do
    table.insert(c.groups[w.from].pick, { species = w.species, percent = w.species % 50, when = { { 100, false } } })
  end
  local was = c.groups[50].pick
  Offline.apply(c)
  local evo = c.species[69].evolutions
  assert(
    evo[1].needs[1].type == 0
      and evo[1].needs[2].value == 30
      and evo[2].needs[1].type == 22
      and c.species[70].degenerateNeeds[1].type == 0,
    "only the one for itself"
  )
  assert(
    #c.groups[50].pick == 2
      and c.groups[50].pick[2].species == 291
      and c.groups[50].pick[2].percent == 41
      and not c.groups[50].pick[2].when
  )
  assert(
    #c.groups[29].pick == 6 and #c.groups[20].pick == 6 and c.groups[29].pick[1].when,
    "both ways, and the source as it was"
  )
  Fixes.set(c.game, "gates", false)
  Offline.apply(c)
  assert(#c.groups[50].pick == 2 and c.species[69].evolutions[1].needs[1].type == 22, "each by itself")
  Fixes.set(c.game, "wild", false)
  Offline.apply(c)
  assert(c.groups[50].pick == was and #was == 0 and c.species[69].evolutions[1].needs[1].type == 22)
end
print("offline ok")
