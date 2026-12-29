-- The mod "growth" with made-up species: luajit tests/test_growth.lua
package.path = "./?.lua;" .. package.path
local Mods, Grown = require("src.mods"), require("src.grown")
local mod = require("data.mods.growth.mod")

-- 1 (In-Training) > 2 (Rookie) > 3, 4 (Champion) > 5 (Ultimate) > 6 (Mega); 7 stays a Rookie, 8 is a boss
local gains = {}
for _, k in ipairs({ "hp", "sp", "atk", "def", "spirit", "spd" }) do
  gains[k] = { range = 1, min = 10 }
end
local function species(id, stage, evolutions, boss)
  local sp = { id = id, name = "S" .. id, stage = stage, sprite = id, walker = id, evolutions = {}, boss = boss }
  sp.base = { level = 1, statType = 0, hp = 50 * id, sp = 9, atk = 9, def = 9, spirit = 9, spd = 9, race = 1 }
  for i, t in ipairs(evolutions) do
    sp.evolutions[i] = { target = t, level = 1, needs = {} }
  end
  sp.wild = { level = 5, hp = 100, sp = 9, atk = 9, def = 9, spirit = 9, spd = 9, exp = { [0] = id }, money = id }
  sp.wild.skills, sp.wild.weights, sp.wild.traits, sp.wild.resist = { { id = 1 } }, { 1 }, {}, {}
  return sp
end
local content = {
  game = { id = "dwds" },
  count = 9,
  growth = { gains = { [0] = gains } },
  skills = { { name = "Bite", sp = 0, kind = 0 } },
  species = {
    [0] = species(0, 0, {}),
    species(1, 0, { 2 }),
    species(2, 1, { 3, 4 }),
    species(3, 2, { 5 }),
    species(4, 2, { 5 }),
    species(5, 3, { 6 }),
    species(6, 4, {}),
    species(7, 1, {}),
    species(8, 1, { 3 }, true),
  },
}
Mods.all = { mod }

math.randomseed(1)
-- n battles against these species: how many had one that digivolved, and { [species] = how often } of the new ones
local function battles(n, state, ids, wild)
  local grown, into = 0, {}
  for _ = 1, n do
    local enemies = {}
    for i, id in ipairs(ids) do
      enemies[i] = { id = id }
    end
    Mods.tell(content, "enemies", state, content, wild or {}, enemies, math.random)
    local changed = 0
    for i, m in ipairs(enemies) do
      if m.id ~= ids[i] then
        changed = changed + 1
        into[m.id] = (into[m.id] or 0) + 1
        assert(
          m.wild.money >= ids[i] and m.wild.exp[0] >= ids[i] and (state.party or m.level == 5),
          "without a team it keeps its level"
        )
      end
    end
    assert(#enemies == #ids and changed <= 1, "only one of them")
    grown = grown + changed
  end
  return grown, into
end
local function only(into) -- the one form there is
  local id = next(into)
  assert(id and not next(into, id), "always the same form in one playthrough")
  return id
end
local function apply(on)
  Mods.values = { growth = on }
  Mods.undo(content)
  Mods.apply(content)
  assert(not content.modError, content.modError)
end

apply(false)
assert(battles(500, { seed = 1 }, { 1, 2, 3 }) == 0, "off")
apply(true)
assert(#Mods.list({ id = "lostevo" }) == 1 and #Mods.list({ id = "dawn" }) == 1)

-- the rank says how often and how far, as long as the level is high enough
local high = { { level = 60 } }
for rank = 0, 5 do
  local n, into = battles(4000, { seed = 77, rank = rank, party = high }, { 1 })
  assert(math.abs(n / 40 - mod.chance[rank]) < 2.5, "how often: " .. n)
  assert(Grown.stage(content, only(into)) == mod.stage[rank], "how far")
end
assert(only(select(2, battles(500, { seed = 1 }, { 1, 2 }))) == 2, "a Normal Tamer meets no Champions")
assert(battles(500, { seed = 1 }, { 2, 7 }) == 0, "nobody can")
assert(
  only(select(2, battles(500, { seed = 1, rank = 5, party = high }, { 6, 3 }))) == 6,
  "the one that can, whatever its place"
)

-- a high rank alone is not enough: no stage that is still rare in the wild at its level
local function far(team, own)
  content.species[1].wild.level = own or 5
  local state = { seed = 1, rank = 5, party = { { level = team } } }
  local stage = Grown.stage(content, only(select(2, battles(500, state, { 1 }))))
  content.species[1].wild.level = 5
  return stage
end
local common = mod.common.dwds
for stage = 2, 4 do
  assert(far(common[stage] + mod.below) == stage and far(common[stage] + mod.below - 1) == stage - 1, "by the team")
  assert(far(5, common[stage]) == stage, "by its own level")
end
for _, id in ipairs(mod.game) do
  for _, stage in ipairs(mod.stages[id] or mod.stage) do
    assert((mod.common[id][stage] or 0) <= mod.top, "each stage can be reached")
  end
end

-- the seed says which one
local forms = {}
for seed = 1, 40 do
  forms[only(select(2, battles(200, { seed = seed, rank = 1, party = high }, { 2 })))] = true
end
assert(forms[3] and forms[4], "another playthrough, another form")

-- its level: at most 5 below the mean of the team, up to 60 or what the form asks for
local function grown(id, ...)
  local team = {}
  for i, l in ipairs({ ... }) do
    team[i] = { level = l }
  end
  for _ = 1, 500 do
    local enemies = { { id = id } }
    Mods.tell(content, "enemies", { seed = 1, rank = 5, party = team }, content, {}, enemies, math.random)
    if enemies[1].id ~= id then return enemies[1] end
  end
end
assert(grown(1, 8).level == 5 and grown(1, 20, 30, 40).level == 25)
assert(grown(5, 65).level == 60 and grown(5, 90).level == 60)
content.species[5].evolutions[1].level = 72
assert(grown(5, 65).level == 60 and grown(5, 75).level == 70 and grown(5, 90).level == 72)
content.species[5].evolutions[1].level = 1
assert(grown(5, 60).hp > grown(5, 46).hp and grown(5, 60).wild.exp[0] > grown(5, 46).wild.exp[0])

-- battles of the story, giants and bosses stay as they are
assert(battles(500, { seed = 1, rank = 5 }, { 1, 2 }, { fixed = true }) == 0)
assert(battles(500, { seed = 1, rank = 5 }, { 8 }) == 0)
content.species[8].of = 2 -- a record of its own, but an ordinary one: grows like its species
assert(only(select(2, battles(500, { seed = 1, rank = 5, party = high }, { 8 }))) == 6)
for _ = 1, 200 do
  local enemies = { { id = 2, parts = {} } }
  Mods.tell(content, "enemies", { seed = 1, rank = 5 }, content, {}, enemies, math.random)
  assert(enemies[1].id == 2)
end

-- Forms and species of other mods: the same choice whichever numbers they have in this run
local Numbers = require("src.modding.numbers")
local function chosen(first, second, third) -- which one 20 playthroughs choose
  local out, by = {}, { [first] = "a", [second] = "b" }
  content.species[first], content.species[second] = species(first, 2, {}), species(second, 2, {})
  content.species[third] = species(third, 1, { first, second })
  for seed = 1, 20 do
    out[seed] = by[only(select(2, battles(200, { seed = seed, rank = 1, party = high }, { third })))]
  end
  content.species[first], content.species[second], content.species[third] = nil, nil, nil
  return table.concat(out)
end
local name = Numbers.key
local x, y, z = Numbers.of("species", "x:1"), Numbers.of("species", "x:2"), Numbers.of("species", "x:3")
local here = chosen(x, y, z)
local again = { [x] = "x:3", [y] = "x:2", [z] = "x:1" } -- in the next run
function Numbers.key(n) return again[n] or name(n) end
assert(here:find("a") and here:find("b") and chosen(z, y, x) == here, "the seed says which one, not the number")
Numbers.key = name

apply(false)
assert(not content.hooks, "nothing of it stays")
print("ok")
