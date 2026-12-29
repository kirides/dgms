-- The mod "timestranger" with made-up species: luajit tests/test_timestranger.lua
package.path = "./?.lua;" .. package.path
local Mods = require("src.mods")
local real = require("data.mods.timestranger.mod")

-- the real tables: every name a line has is a Digimon of one of the games
local names = {}
for _, list in pairs(real.species) do
  for _, name in pairs(list) do
    names[name] = true
  end
end
for from, list in pairs(real.lines) do
  assert(names[from], from)
  for _, to in ipairs(list) do
    assert(names[to] and to ~= from, from .. " > " .. to)
  end
end
for to, two in pairs(real.joined) do
  assert(names[to] and #two == 2, to)
end

-- 1 Rookie; 2, 3, 4 Champion; 5, 6 Ultimate; 7 Mega; 9 is one that only this game has
local STAGES = { 1, 2, 2, 2, 3, 3, 4, 1, 2 }
local function line(target, level, needs) return { target = target, level = level, needs = needs or {} } end
local function content(id, extra)
  local c = { game = { id = id, evolve = extra or {}, ownStages = true }, count = 10, skills = {}, species = {} }
  c.game.conditions =
    { [3] = { what = "atk" }, [9] = { what = "owned" }, [10] = { what = "known" }, [12] = { what = "set" } }
  for i, stage in ipairs(STAGES) do
    c.species[i] = { id = i, name = "S" .. i, evolutions = {}, base = { level = 1, stage = stage, listed = true } }
  end
  local s = c.species
  s[1].evolutions = { line(2, 11, { { type = 3, value = 50 } }), line(4, 12), line(9, 13) }
  s[8].evolutions = { line(3, 15, { { type = 3, value = 70 }, { type = 12, value = 77 } }) }
  s[8].evolutions[1].path = { 77 }
  s[2].evolutions, s[3].evolutions = { line(5, 25) }, { line(6, 26) }
  s[5].evolutions = { line(7, 50) }
  s[2].degeneratesTo, s[4].degeneratesTo, s[3].degeneratesTo, s[5].degeneratesTo = 1, 1, 8, 2
  return c
end
local mod = {
  id = "timestranger",
  game = { "dwds", "dawn", "dusk", "lostevo" },
  run = "src.mods.timestranger",
  joined = { g = { "e", "f" } },
  -- d > h and h > e lead nowhere: this game has no h
  lines = { a = { "b", "c", "h" }, b = { "f" }, c = { "e" }, d = { "h" }, e = { "g" }, f = { "g" }, h = { "e" } },
  species = { lostevo = { "a", "b", "c", "d", "e", "f", "g" }, dawn = {}, dwds = {} },
}
mod.species.dwds, mod.species.dawn = mod.species.lostevo, mod.species.lostevo
Mods.all = { mod }
local function on(c, yes)
  Mods.undo(c)
  Mods.values = { timestranger = yes }
  Mods.apply(c)
  assert(not c.modError, c.modError)
end
local function targets(c, id)
  local out = {}
  for i, e in ipairs(c.species[id].evolutions) do
    out[i] = e.target
  end
  table.sort(out)
  return table.concat(out, " ")
end

local c = content("dwds")
local old = c.species[1].evolutions
on(c, true)
assert(targets(c, 1) == "2 3 4 9", "4 has no line there, and 9 is not there at all: " .. targets(c, 1))
assert(targets(c, 2) == "6" and targets(c, 3) == "5", "replaced")
assert(targets(c, 8) == "3", "one that is not there keeps what it has")
for _, e in ipairs(c.species[1].evolutions) do
  if e.target == 2 then assert(e == old[1], "a line that both have stays as it is") end
  if e.target == 3 then
    assert(e.level == 15 and #e.needs == 1 and e.needs[1].value == 70, "as for 8, without the plate on the way")
  end
end
assert(targets(c, 5) == "7" and c.species[5].evolutions[1].level == 50)
local two = c.species[6].evolutions[1]
assert(two.target == 7 and two.level == 50 and two.needs[1].type == 9 and two.needs[1].value == 5, "with the other one")
assert(c.species[5].degeneratesTo == 3 and c.species[3].degeneratesTo == 8, "back only to one that becomes it")
on(c, false)
assert(c.species[1].evolutions == old and targets(c, 3) == "6" and c.species[5].degeneratesTo == 2, "off")

-- in the DigiLab two become it already
c = content("dawn")
c.lab = { dna = { [6] = { { with = 5, id = 7, needs = { { type = 1, value = 40 } } } } }, armor = {} }
on(c, true)
assert(targets(c, 6) == "" and targets(c, 5) == "7")

-- Lost Evolution keeps a list of all ways back
c = content("lostevo", { near = true })
c.species[5].before = { { id = 2, level = 20, needs = {} } }
c.species[6].before = { { id = 3, level = 21, needs = {} } }
on(c, true)
local b = c.species[5].before
assert(#b == 1 and b[1].id == 3 and b[1].level == 21, "as it asks for going back to 3 elsewhere")
on(c, false)
assert(c.species[5].before[1].id == 2)
print("timestranger ok")
