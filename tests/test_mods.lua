-- The mod layer (src/mods.lua) with made-up games: luajit tests/test_mods.lua
package.path = "./?.lua;" .. package.path
local Mods = require("src.mods")
local FIRST = Mods.FIRST

local function species(name, evolutions) return { name = name, evolutions = evolutions or {}, base = { listed = true } } end

-- Two mods for one game, from two guests. Both bring Digimon 7, each a line to it from another one.
local function newborn(id, from, bonus)
  return {
    id = id,
    game = "dwds",
    from = { from },
    run = "tests.mod_" .. id,
    options = { { id = "bonus", on = bonus } },
  }
end
local one, two = newborn("one", "dawn", false), newborn("two", "dusk", true)
package.loaded["tests.mod_one"] = function(add)
  local guest, bank = add.guest()
  add.thing("species", FIRST + 7, function()
    local sp = species(guest.species[7].name)
    sp.from = bank + 7
    return sp
  end)
  add.thing("skills", FIRST + 3, function() return { name = "Beam", from = bank + 3 } end)
  assert(add.evolution(1, { target = FIRST + 7, level = 20 }), "a new line")
  assert(not add.evolution(1, { target = 2, level = 99 }), "one that is there stays as it is")
  if add.option("bonus") then add.set(add.content.species[2], "name", "Changed") end
end
package.loaded["tests.mod_two"] = function(add)
  local _, bank = add.guest()
  local _, new = add.thing("species", FIRST + 7, function()
    local sp = species("Other seven")
    sp.from = bank + 7
    return sp
  end)
  add.content.wasNew = new
  add.evolution(2, { target = FIRST + 7, level = 30 })
  add.evolution(1, { target = FIRST + 7, level = 1 })
end
Mods.all = { one, two }

local ready = { dawn = true, dusk = true }
function Mods.has(id) return ready[id] end
function Mods.open(id)
  return {
    species = { [7] = species("Seven of " .. id) },
    fieldSprite = function(n) return id .. n end,
    sprite = function(n) return id .. " sprite " .. n end,
    skillText = function(n) return id .. " text " .. n end,
    close = function() ready.closed = (ready.closed or 0) + 1 end,
  }
end

local first = { { target = 2, level = 10 } }
local content = {
  game = { id = "dwds" },
  count = 3,
  species = { [0] = species("Zero"), species("One", first), species("Two") },
  skills = { [3] = { name = "Bite" } },
  fieldSprite = function(n) return "own" .. n end,
  sprite = function(n) return "own sprite " .. n end,
  skillText = function(n) return "own text " .. n end,
}
local own = { fieldSprite = content.fieldSprite, sprite = content.sprite, skillText = content.skillText }
local function apply(values)
  Mods.values = values
  Mods.undo(content)
  Mods.apply(content)
  assert(not content.modError, content.modError)
end
local function untouched()
  assert(content.species[1].evolutions == first and #first == 1 and first[1].level == 10, "its own line")
  assert(#content.species[2].evolutions == 0 and content.species[2].name == "Two")
  assert(not content.species[FIRST + 7] and not content.skills[FIRST + 3])
  for k, f in pairs(own) do
    assert(content[k] == f, k .. " is the one of the game again")
  end
end

apply({})
untouched()
assert(#content.more == 0)

-- one mod
apply({ one = true })
local seven = content.species[FIRST + 7]
assert(seven.name == "Seven of dawn" and #content.species[1].evolutions == 2 and #first == 1)
assert(content.more[1] == FIRST + 7 and #content.more == 1 and content.species[2].name == "Two")
assert(content.fieldSprite(5) == "own5" and content.fieldSprite(100005) == "dawn5", "a picture of the guest")
assert(content.sprite(1) == "own sprite 1" and content.sprite(FIRST + 7) == "dawn sprite 7")
assert(content.skillText(3) == "own text 3" and content.skillText(FIRST + 3) == "dawn text 3")
apply({ one = true, ["one.bonus"] = true })
assert(content.species[2].name == "Changed" and content.species[FIRST + 7] == seven, "made only once")

-- both: they share Digimon 7, and lines add up
apply({ one = true, two = true })
assert(content.species[FIRST + 7] == seven and #content.more == 1 and content.wasNew == false)
assert(#content.species[1].evolutions == 2 and content.species[1].evolutions[2].level == 20)
assert(content.species[2].evolutions[1].target == FIRST + 7)
-- the second alone brings its own
apply({ two = true })
assert(content.species[FIRST + 7].name == "Other seven" and content.wasNew == true)
assert(content.sprite(FIRST + 7) == "dusk sprite 7" and content.fieldSprite(200001) == "dusk1", "each guest its bank")

-- without its game a mod does nothing, and one that fails leaves nothing behind
ready.dusk = false
apply({ one = true, two = true })
assert(#content.species[2].evolutions == 0 and content.species[FIRST + 7] == seven)
local id, names = Mods.source(two)
assert(not id and names[1]:find("Dusk"), "says which game is missing")
ready.dusk = true
local works = package.loaded["tests.mod_two"]
package.loaded["tests.mod_two"] = function(add)
  works(add)
  error("broken")
end
Mods.values = { one = true, two = true }
Mods.undo(content)
local print_ = print
print = function() end
Mods.apply(content)
print = print_
assert(content.modError:find("broken") and #content.species[2].evolutions == 0, "taken back")
assert(content.species[FIRST + 7] == seven, "the other one still works")
package.loaded["tests.mod_two"] = works

-- saves: a Digimon of a mod waits while it is off and comes back
local function save()
  return {
    party = { { id = FIRST + 7, place = 2, name = "Seven" }, { id = 1, forms = { [1] = 0, [2] = 1, [3] = FIRST + 7 } } },
    reserve = { { id = 2 } },
    farm = { { id = FIRST + 7, nick = "Bob", farm = 1 } },
  }
end
apply({ one = true })
local data = save()
Mods.fit(data, content)
assert(#data.party == 2 and #data.farm == 1 and not data.away and not data.party[2].lost, "all fits")
assert(table.concat(Mods.used(data, content), ",") == "Seven,One,Bob", "what the original does not know")
apply({})
Mods.fit(data, content)
assert(#data.party == 1 and data.party[1].id == 1 and #data.farm == 0 and #data.away == 2)
assert(data.party[1].forms[3] == nil and data.party[1].lost[3] == FIRST + 7 and data.party[1].forms[1] == 0)
assert(#Mods.used(data, content) == 2)
Mods.fit(data, content)
assert(#data.away == 2 and data.party[1].lost[3] == FIRST + 7, "loaded again and again")
apply({ one = true })
Mods.fit(data, content)
assert(not data.away and #data.party == 1 and #data.reserve + #data.farm == 3, "they are back")
assert(data.party[1].forms[3] == FIRST + 7 and not data.party[1].lost)

-- the next one steps in for a whole party, but somebody has to be there
apply({})
data = { party = { { id = FIRST + 7 } }, reserve = {}, farm = { { id = 2, farm = 1 } } }
Mods.fit(data, content)
assert(data.party[1].id == 2 and #data.farm == 0 and not data.party[1].farm and #data.away == 1)
assert(not pcall(Mods.fit, { party = { { id = FIRST + 7 } }, reserve = {}, farm = {} }, content))
data = { party = { { id = 1, forms = { [2] = 1 } } }, reserve = {}, farm = {} }
Mods.fit(data, content)
assert(not data.away and not Mods.used(data, content), "a save without mods stays as it is")

-- what the player chose
Mods.values = {}
assert(not Mods.on(one) and not Mods.option(one, one.options[1]) and Mods.option(two, two.options[1]))
Mods.values = { ["two.bonus"] = false }
assert(not Mods.option(two, two.options[1]))
assert(#Mods.list({ id = "dwds" }) == 2 and #Mods.list({ id = "dawn" }) == 0)

-- one of several
do
  local mod = { id = "three", options = { { id = "how", choices = { "a", "b" } } } }
  local how = mod.options[1]
  assert(Mods.option(mod, how) == "a" and Mods.next(mod, how) == "b", "the first one at first")
  Mods.values = { ["three.how"] = "b" }
  assert(Mods.option(mod, how) == "b" and Mods.next(mod, how) == "a")
  Mods.values = { ["three.how"] = "gone" }
  assert(Mods.option(mod, how) == "a")
  Mods.values = { ["two.bonus"] = "b" }
  assert(Mods.option(two, two.options[1]) == true, "no word for on or off")
  Mods.values = {}
end

Mods.close(content)
untouched()
assert(ready.closed == 2 and not content.guests)

-- the tables of the mod that is there
local mod = require("data.mods.dawndusk.mod")
for from, to in pairs(mod.species) do
  assert(from < 512 and to < FIRST)
end
for _, w in ipairs(mod.wild) do
  assert(not mod.species[w.species], "only new ones are put into the wild")
end

-- "Disk Restoration": it needs no other game, and nothing of it stays
do
  local disk = require("data.mods.restoration.mod")
  Mods.all = { disk }
  local le =
    { game = { id = "lostevo" }, species = {}, skills = {}, restoration = { times = 1, instant = false, bag = false } }
  local r = le.restoration
  local function with(values)
    Mods.undo(le)
    Mods.values = values
    Mods.apply(le)
    assert(not le.modError, le.modError)
    return r.times, r.instant
  end
  local times, instant = with({ restoration = true })
  assert(times == 10 and not instant and not le.sound, "ten times the time, and no guest is asked")
  times, instant = with({ restoration = true, ["restoration.how"] = "click" })
  assert(times == 1 and instant and not r.bag)
  times, instant = with({ restoration = true, ["restoration.how"] = "usual", ["restoration.bag"] = true })
  assert(times == 1 and not instant and r.bag, "only the place is another one")
  times, instant = with({ ["restoration.how"] = "click" })
  assert(times == 1 and instant == false and r.bag == false, "it is off")
  Mods.values = {}
  Mods.close(le)
end

for _, code in ipairs({ "en", "de" }) do
  local f = assert(io.open("lang/" .. code .. "/ui.txt"))
  local text = f:read("*a")
  f:close()
  for _, key in ipairs({
    "mod.dawndusk",
    "mod.dawndusk.text",
    "mod.dawndusk.lines",
    "mod.dawndusk.wild",
    "mod.restoration",
    "mod.restoration.text",
    "mod.restoration.how",
    "mod.restoration.how.text",
    "mod.restoration.how.time",
    "mod.restoration.how.click",
  }) do
    assert(text:find("\n" .. key:gsub("%.", "%%.") .. " = "), code .. " " .. key)
  end
end
print("mods ok")
