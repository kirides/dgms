-- The seed of a playthrough and digivolved enemies, with made-up species: luajit tests/test_grown.lua
package.path = "./?.lua;" .. package.path
local Seed, Grown, Mods = require("src.seed"), require("src.grown"), require("src.mods")

-- the same playthrough gives the same answer, another one another, and all numbers come up
local one, two, same, count = { seed = 12345 }, { seed = 12346 }, 0, {}
for i = 1, 1000 do
  local n = Seed.number(one, 5, "test", i)
  assert(n == Seed.number(one, 5, "test", i) and n >= 1 and n <= 5 and n % 1 == 0)
  if n == Seed.number(two, 5, "test", i) then same = same + 1 end
  count[n] = (count[n] or 0) + 1
end
assert(same > 120 and same < 280, same)
for n = 1, 5 do
  assert(count[n] > 140 and count[n] < 260, "evenly: " .. count[n])
end
assert(Seed.pick(one, {}, "x") == nil and Seed.pick(one, { "a" }, "x") == "a")
local fresh = {}
assert(Seed.of(fresh) == fresh.seed and Seed.of(fresh) == fresh.seed and Seed.valid(fresh.seed))
-- an old save has none: always the same one out of its data, also when those are damaged
local old = { name = "A", time = 5, party = { { id = 3, exp = 10 } } }
assert(Seed.saved(old) == Seed.saved(old) and Seed.valid(Seed.saved(old)))
assert(Seed.saved(old) ~= Seed.saved({ name = "B", time = 5, party = { { id = 3, exp = 10 } } }))
assert(Seed.saved({ seed = 65535 }) == 65535 and Seed.valid(Seed.saved({ seed = "x", party = { 1 }, name = {} })))
assert(Seed.text(0) == "0000" and Seed.text(48879) == "BEEF")

local function species(id, stage, hp, evolutions, more)
  local sp = {
    id = id,
    name = "S" .. id,
    stage = stage,
    sprite = id,
    walker = id,
    evolutions = {},
    base = {
      level = 1,
      statType = 0,
      hp = hp,
      sp = 10,
      atk = 20,
      def = 20,
      spirit = 20,
      spd = 20,
      race = id,
      skills = {},
    },
  }
  for i, t in ipairs(evolutions) do
    sp.evolutions[i] = { target = t, level = 1, needs = {} }
  end
  sp.wild = { level = 10, hp = 100, sp = 10, atk = 30, def = 30, spirit = 30, spd = 30 }
  sp.wild.skills, sp.wild.weights, sp.wild.traits, sp.wild.resist = { { id = id } }, {}, {}, { id }
  sp.wild.exp, sp.wild.expTotal, sp.wild.money, sp.wild.food, sp.wild.drops = { [0] = 10 * id }, 10 * id, id, 0, {}
  for k, v in pairs(more or {}) do
    sp[k] = v
  end
  return sp
end
local gains = {}
for _, k in ipairs({ "hp", "sp", "atk", "def", "spirit", "spd" }) do
  gains[k] = { range = 1, min = 10 }
end
local content = {
  game = {},
  count = 7,
  growth = { gains = { [0] = gains } },
  skills = {},
  species = {
    [0] = species(0, 1, 50, { 2, 1 }),
    species(1, 2, 100, { 3, 4, 5 }),
    species(2, 2, 90, { 0, 3 }), -- one can go back round
    species(3, 3, 200, { 6 }),
    species(4, 3, 200, {}), -- a giant
    species(5, 3, 200, {}, { listed = false }),
    species(6, 4, 400, {}),
    species(7, 0, 1, {}, { boss = true, walker = 1 }), -- a boss of the story, one of species 1
    species(8, 0, 1, {}, { boss = true, walker = 99, partOf = 4 }),
  },
}
local function ids(list)
  local out = {}
  for i, f in ipairs(list) do
    out[i] = f.id .. ":" .. f.stage .. ":" .. f.steps
  end
  return table.concat(out, " ")
end
assert(ids(Grown.later(content, 0)) == "1:2:1 2:2:1 3:3:2 6:4:3", ids(Grown.later(content, 0)))
assert(ids(Grown.later(content, 0, 2)) == "1:2:1 2:2:1")
assert(Grown.kind(content, 7) == 1 and ids(Grown.later(content, 7)) == "3:3:1 6:4:2")
assert(#Grown.later(content, 6) == 0)

local rng = function(n) return n and 1 or 0 end
local before = content.species[7].wild
local w = Grown.record(content, 7, 3)
-- 109 HP on level 10 become 209
assert(w.level == 10 and w.hp == math.floor(100 * 209 / 109 + 0.5) and w.atk == 30, w.hp)
assert(w.skills[1].id == 3 and w.resist[1] == 3 and w.race == 3)
assert(w.expTotal > before.expTotal and w.exp[0] == w.expTotal and w.money >= 7, "a later stage gives more")
assert(before.hp == 100 and before.skills[1].id == 7, "the record of the game stays")
assert(Grown.stronger(before, 1.15).hp == 115 and before.hp == 100)
local m = Grown.wild(content, 7, 3, rng)
assert(m.id == 3 and m.name == "S3" and m.level == 10 and m.stats.hp == w.hp and m.hp == w.hp and m.wild.money == 7)

-- mods: for several games, without a guest, and with something to say when a battle begins
local said = {}
local function mod(id, games)
  package.loaded["tests.mod_" .. id] = function(add)
    add.hook("enemies", function(...) said[#said + 1] = id .. select("#", ...) end)
  end
  return { id = id, game = games, run = "tests.mod_" .. id }
end
Mods.all = { mod("a", { "dwds", "dawn" }), mod("b", "dawn") }
local c = { game = { id = "dawn" }, species = {}, skills = {} }
Mods.values = { a = true, b = true }
assert(#Mods.list({ id = "dwds" }) == 1 and #Mods.list({ id = "dawn" }) == 2 and #Mods.list({ id = "dusk" }) == 0)
Mods.apply(c)
assert(not c.modError, c.modError)
Mods.tell(c, "enemies", 1, 2)
Mods.tell(c, "nothing")
assert(table.concat(said, " ") == "a2 b2")
Mods.undo(c)
Mods.tell(c, "enemies")
assert(#said == 2 and c.hooks == nil)
print("grown ok")

-- on another level: stats and rewards as the game has them there, the record of the game stays as it is
do
  local c = { game = { id = "dwds" } }
  -- a Champion of World DS: level 20 gives 33 EXP and 115 bits, level 38 gives 103 and 383
  local wild =
    { level = 20, hp = 231, sp = -1, atk = 90, exp = { [0] = 0, [4] = 33 }, expTotal = 33, money = 115, food = 25 }
  local up = Grown.level(c, wild, 38)
  assert(up.level == 38 and math.abs(up.expTotal - 103) <= 4 and math.abs(up.money - 383) <= 4, up.expTotal)
  assert(up.exp[4] == up.expTotal and up.exp[0] == 0 and up.food > 25 and up.hp > 231 and up.atk > 90 and up.sp == -1)
  assert(wild.level == 20 and wild.exp[4] == 33 and wild.money == 115 and not up.bits)
  assert(Grown.level(c, wild, 5).level == 20 and Grown.level(c, wild, 5).hp == 231, "never lower")
  assert(Grown.level(c, wild, 150).level == 99)
  c.game.id = "dawn" -- bits lie in the place
  local once = Grown.level(c, wild, 60)
  assert(once.bits > 1 and math.abs(Grown.level(c, Grown.level(c, wild, 40), 60).bits - once.bits) < 1e-6)
end
