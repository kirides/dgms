-- Mods of others (src/modding/, docs/modding.md) in the demo game, with files that only exist here:
--   luajit tests/test_modding.lua
package.path = "./?.lua;" .. package.path
math.randomseed(1)
local files, folders = {}, {}
local function made(path)
  while path do
    folders[path] = true
    path = path:match("^(.*)/")
  end
end
local fs = {}
function fs.getInfo(path)
  if files[path] then return { type = "file", size = #files[path] } end
  return folders[path] and { type = "directory" } or nil
end
function fs.getDirectoryItems(path)
  local out, seen = {}, {}
  for _, list in ipairs({ files, folders }) do
    for name in pairs(list) do
      local one = path == "" and name:match("^[^/]+")
        or name:sub(1, #path + 1) == path .. "/" and name:sub(#path + 2):match("^[^/]+")
      if one and not seen[one] then
        seen[one], out[#out + 1] = true, one
      end
    end
  end
  table.sort(out)
  return out
end
function fs.read(path) return files[path] end
function fs.write(path, text)
  files[path] = text
  return true
end
function fs.createDirectory(path)
  made(path)
  return true
end
function fs.remove(path)
  files[path], folders[path] = nil, nil
  return true
end
local opened, broken = 0, false
function fs.newFile(path)
  opened = opened + 1
  local at, dead = 0, false
  return {
    seek = function(_, to) at = to end,
    read = function(_, n)
      dead = dead or broken
      if dead then
        broken = false
        return nil, "closed"
      end
      return files[path]:sub(at + 1, at + n)
    end,
    close = function() end,
  }
end
function fs.load(path) return assert(loadstring(files[path])) end
love = { filesystem = fs }

local Ails, Combat = require("src.ails"), require("src.combat")
local Encounter, Games = require("src.encounter"), require("src.games")
local Items, Kept = require("src.items"), require("src.modding.kept")
local Manifest, Mods = require("src.modding.manifest"), require("src.mods")
local Numbers, Packs = require("src.modding.numbers"), require("src.modding.packs")
local Plans, Rules = require("src.plans"), require("data.rules")
local St, Stories = require("src.state"), require("src.modding.stories")
local Archive = require("src.archive")

require("src.offline").apply = function() end -- the demo has not the Digimon it is about
local game = require("data.games.dwds.game")
local content = require("src.demo").load(game)

-- Puts a mod on the "device" and tries it. about: more for its mod.lua; returns why it failed, and the notes
local function put(id, main, about)
  made("mods/" .. id)
  files["mods/" .. id .. "/mod.lua"] = ('return { id = "%s", api = 1, version = "1.0", title = "The %s", %s }'):format(
    id,
    id,
    about or ""
  )
  files["mods/" .. id .. "/main.lua"] = "local mod = ...\n" .. main
end
local function apply(...)
  Mods.scan()
  Mods.values = {}
  for _, id in ipairs({ ... }) do
    Mods.values[id] = true
  end
  Games.adjust(content)
  return content.modErrors, content.modNotes
end
local function clear()
  files, folders = {}, {}
  Mods.order = {}
end
local function fails(main, why)
  put("bad", main)
  local before = Numbers.of("species", "bad:x")
  local errors = apply("bad")
  assert(errors.bad and errors.bad:find(why, 1, true), main .. "\n" .. tostring(errors.bad))
  assert(not content.species[before] and #content.more == 0, "nothing of it stays")
end
local function number(kind, name) return Numbers.of(kind, name) end

-- All numbers, words and flags in the content, to see that nothing stays
local function dump(t, seen)
  if type(t) ~= "table" then return type(t) == "function" and "f" or tostring(t) end
  if seen[t] then return "seen" end
  seen[t] = true
  local keys, out = {}, {}
  for k in pairs(t) do
    if type(k) ~= "table" then keys[#keys + 1] = k end
  end
  table.sort(keys, function(a, b) return tostring(a) < tostring(b) end)
  for i, k in ipairs(keys) do
    out[i] = tostring(k) .. "=" .. dump(t[k], seen)
  end
  seen[t] = nil
  return "{" .. table.concat(out, ",") .. "}"
end
local function whole()
  local out = {}
  for _, k in ipairs({ "species", "skills", "items", "groups", "shops", "traits" }) do
    out[#out + 1] = dump(content[k], {})
  end
  out[#out + 1] = dump(content.game.conditions, {})
  return table.concat(out, "\n")
end
apply()
local untouched, damage = whole(), Rules.damage

-- mod.lua is only read, never run -------------------------------------------------------------------------------------
assert(not pcall(Manifest.data, "return os.exit()"))
assert(not pcall(Manifest.data, "return { a = (function() end)() }"))
assert(Manifest.data('return { a = "x", [2] = -1.5, { true }, }').a == "x")
do -- a long one is read by Lua itself, and only if it is nothing but data
  local many = ("{ 1, -2.5, n = { true, false }, t = \"x-y\" },\n"):rep(200)
  local fast, slow = Manifest.data("return {" .. many .. "}"), Manifest.data("return {" .. many .. "} -- (")
  assert(#fast == 200 and #slow == 200)
  for i = 1, 200 do
    local a, b = fast[i], slow[i]
    assert(a[1] == b[1] and a[2] == b[2] and a.t == b.t and a.n[1] == b.n[1] and a.n[2] == b.n[2])
  end
  for _, bad in ipairs({ "os", "f{1}", "f'x'", "(1)", "function() end", "nil", "1e999", "1/0", "1LL", "x.y", "{} while true do end" }) do
    assert(not pcall(Manifest.data, "return {" .. many .. " a = " .. bad .. " }"), bad)
  end
end
for id, good in pairs({ good_one = true, Bad = false, ["bad1"] = false, ["a-b"] = false, [""] = false }) do
  local mod = Manifest.read(('return { id = "%s", api = 1, version = "1" }'):format(id))
  assert((mod.broken == nil) == good, id)
end
assert(Manifest.older("1.9", "1.10") and not Manifest.older("2", "1.10"))
assert(Manifest.read('return { id = "x", api = 99, version = "1" }').tooNew)

-- What is wrong is said, and nothing of the mod stays -----------------------------------------------------------------
fails('mod.digimon { id = "x", name = "X", like = "Nobody" }', "there is no digimon Nobody")
fails('mod.digimon { id = "x", name = "X", like = 1 } error("late")', "late")
fails(
  'mod.digimon { id = "x", name = "X", like = 1 } mod.skill { id = "s", name = "S", power = "a" }',
  "a number expected"
)
fails('mod.digimon { id = "X", name = "X", like = 1 }', "a to z")
fails('mod.item { id = "a", name = "A" } mod.item { id = "a", name = "A" }', "twice")
fails('mod.override("nothing", function() end)', "there is no nothing")
fails('mod.on("battle", 1)', "function")
fails('mod.evolution { from = 1, to = "other_mod:thing" }', "does it come before")
fails("mod.games.dusk.npc_sprite(1)", 'uses = { "dusk" }')
fails("this is no Lua", "bad/main.lua")
files["mods/bad/main.lua"] = "\27LJ"
assert(apply("bad").bad:find("only Lua as text"))

-- The box
for _, name in ipairs({
  "io",
  "os",
  "love",
  "debug",
  "package",
  "require",
  "ffi",
  "jit",
  "loadstring",
  "load",
  "setfenv",
  "getfenv",
  "getmetatable",
  "rawset",
}) do
  put("bad", ('if %s ~= nil then error("%s is there") end'):format(name, name))
  assert(not apply("bad").bad, name)
end
put("bad", 'string.format = nil table.insert = nil math.floor = nil mod.log("fine")')
assert(not apply("bad").bad and string.format and table.insert and math.floor, "the engine keeps its own functions")
put("bad", 'local s = mod.get("digimon", 1) s.name = "Changed" s.base.hp = 1')
apply("bad")
assert(whole() == untouched, "a mod only gets copies")

-- All kinds of things -------------------------------------------------------------------------------------------------
clear()
put(
  "alpha",
  [[
mod.status { id = "burn", name = { en = "Burning", de = "Brennt" }, turns = 2, each_turn = { hp = -5 }, stats = { attack = "-50%" } }
mod.status { id = "ice", name = "Frozen", turns = 2, stops = 100, takes = 100 }
mod.skill { id = "fire", name = "Fire", power = 50, mp = 3, element = "Fire", gives = { "burn" } }
mod.skill { id = "storm", name = "Storm", power = 20, reach = "all", rounds = { charge = 1, times = 2, rest = 1, grows = 50 } }
mod.item { id = "tea", name = "Tea", text = "Hot.", effect = "hp", value = 80, price = 100, cures = { "ice" } }
mod.equipment { id = "ring", slot = "ring", name = "Ring", stats = { attack = 7 }, guards = { burn = true }, skill = "fire" }
mod.digimon { id = "mon", name = "Alphamon X", like = 1, stats = { hp = 222 }, skills = { "fire" }, wild = { exp = 99 } }
mod.evolution { from = 1, to = "mon", level = 5, needs = { { speed = 10 }, { item = "tea" } } }
mod.evolution { from = "mon", to = 2, level = 9 }
mod.encounter { digimon = "mon", groups = { 0 }, percent = 50 }
mod.sell { item = "tea" }
mod.change("item", 0, { price = 7 })
mod.override("damage", function(original, a, d, skill, power, rng, landed) return 12, false end)
mod.on("day", function(state) mod.data(state).days = (mod.data(state).days or 0) + 1 end)
mod.on("day", function() error("on purpose") end)
mod.boss { id = "chief", digimon = "mon", place = 0, x = 50, y = 60, strength = 2, level = 9 }
mod.npc { place = 0, x = 80, y = 60, look = 1, words = "Hello." }
mod.quest { id = "hunt", title = "Hunt", giver = { place = 0, x = 90, y = 60, look = 1 },
  goals = { { defeat = "mon", count = 2 }, { bring = "tea" } }, reward = { money = 50, items = { "ring" } } }
]]
)
local errors, notes = apply("alpha")
assert(not errors.alpha, errors.alpha)
local mon, tea = number("species", "alpha:mon"), number("items", "alpha:tea")
local ring, fire, burn = number("items", "alpha:ring"), number("skills", "alpha:fire"), number("statuses", "alpha:burn")
assert(content.species[mon].name == "Alphamon X" and content.species[mon].base.hp == 222)
assert(content.species[1].evolutions[#content.species[1].evolutions].target == mon)
assert(content.species[mon].degeneratesTo == 1 and content.items[0].price == 7)
assert(content.items[tea].text == "Hot." and content.itemText(tea) == "Hot." and content.itemName(tea) == "Tea")
local sells = false
for _, id in ipairs(content.shops[0].items) do
  sells = sells or id == tea
end
assert(sells, "the shop has it")
local slots, met, all = content.groups[0].slots, 0, 0
for _, s in ipairs(slots) do
  met, all = met + (s.species == mon and s.rate or 0), all + s.rate
end
assert(math.abs(met / all - 0.5) < 0.01, "every second battle")

-- In battle
local function rng(n) return math.random(n) end
local a, d = St.newMon(content, mon, 20), St.newWild(content, 2, Rules.wildLevels, rng)
a.place, d.place, d.enemy = 3, 3, true
assert(Rules.damage(a, d, content.skills[fire], 50, rng, 0) == 12, "the rule of the mod")
local atk = Rules.stat(d, "atk")
Ails.give(d, content.statuses[burn])
assert(math.abs(Rules.stat(d, "atk") - atk / 2) <= 1 and Ails.names(d)[1] == "Burning")
local hp = d.hp
Ails.finish(d)
assert(d.hp == hp - 5)
for _ = 1, 3 do
  assert(Ails.begin(d, rng) == nil, "it does not cost turns")
end
assert(not d.ails, "after two turns it is over")
local storm = content.skills[number("skills", "alpha:storm")]
assert(storm.rounds.times == 2 and Plans.begin)
-- Whoever wears the ring does not burn
local wearer = St.newMon(content, 2, 20)
wearer.equip = { ring = ring }
assert(Ails.guard(content, wearer, burn) == 100)

-- Events, and one that fails is switched off
local state = St.new(content, true)
Mods.tell(content, "day", state, content)
Mods.tell(content, "day", state, content)
assert(state.modded.alpha.data.days == 2)
local said = 0
for _, n in ipairs(content.modNotes.alpha) do
  if n:find("on purpose") then said = said + 1 end
end
assert(said == 1, "said once")

-- An override that fails, or gives back nonsense, is left out
for _, body in ipairs({ 'error("no")', 'return "much"', "return -1", "return 0/0" }) do
  put("beta", ('mod.override("damage", function() %s end)'):format(body))
  apply("beta")
  local n = Rules.damage(a, d, content.skills[1], 50, function() return 1 end, 0)
  assert(type(n) == "number" and n >= 0 and #content.modNotes.beta == 1, body)
end

-- Quests: taken, goals, reward
apply("alpha")
state = St.new(content, true)
local field = { index = 0, slots = {}, events = {}, p = { x = 0, y = 0 } }
function field:put(slot, o) self.slots[slot] = o end
field.direction = function() return 7 end
local talks = {}
function field.events:ask(text, options, done)
  talks[#talks + 1] = text
  done(options and 0 or nil)
end
Mods.tell(content, "place", state, content, field)
local quest
for _, p in ipairs(content.stories.people) do
  if p.quest then quest = p end
end
local function speak()
  talks = {}
  for _, o in pairs(field.slots) do
    if o.talk and o.x == quest.x then return o.talk() end
  end
  error("nobody there")
end
speak()
assert(Stories.quests(state, content)[1].state == "active")
speak()
assert(#talks == 2 and talks[2]:find("0/2"), "says what is left")
state.beaten = { [mon] = 2 }
Items.add(state, content, tea)
assert(Stories.quests(state, content)[1].state == "ready")
local money = state.money
speak()
assert(state.money == money + 50 and Items.count(state, ring) == 1 and Items.count(state, tea) == 0)
assert(Stories.quests(state, content)[1].state == "done")
speak()
assert(state.money == money + 50, "only once")

-- Bosses: the fight, and gone after it
local boss
for _, p in ipairs(content.stories.people) do
  if p.boss then boss = p end
end
local fought
function field.events:battle(wild, won)
  fought = wild
  won()
end
for _, o in pairs(field.slots) do
  if o.x == boss.x then o.talk() end
end
assert(fought.members[1] == mon and Stories.wins(state, "alpha", "chief") == 1)
for _, o in pairs(field.slots) do
  assert(o.x ~= boss.x, "it does not come back")
end
local list = { St.newWild(content, mon, Rules.wildLevels, rng) }
Mods.tell(content, "enemies", state, content, fought, list, rng)
assert(list[1].level == 9 and list[1].stats.hp > 200)

-- Saves: a mod that goes and comes back -------------------------------------------------------------------------------
state = St.new(content, true)
local mine = St.newMon(content, mon, 12)
mine.nick = "Spark"
state.party[2] = mine
state.party[1].equip = { ring = ring }
Items.add(state, content, ring)
Items.add(state, content, tea, 3)
state.party[1].moves = { state.party[1].moves and state.party[1].moves[1] or 1, fire }
local text = St.text(St.copy(state, content))
assert(text:find("alpha:mon", 1, true) and not text:find("%f[%d]" .. mon .. "%f[%D]"), "names, not numbers")

apply() -- the mod is off
assert(whole() == untouched, "the game is as it was")
assert(Rules.damage(a, d, content.skills[1], 50, function() return 1 end, 0) ~= 12)
local function load(t) return St.restore(assert(loadstring(t))(), content) end
local back = load(text)
assert(#back.party == #state.party - 1 and #back.away == 1, "the Digimon waits")
assert(not (back.party[1].equip and back.party[1].equip.ring), "what it wore, too")
local missing = Kept.missing(back, content)
assert(#missing == 1 and missing[1].id == "alpha" and missing[1].title == "The alpha" and missing[1].state == "off")
local things = {}
for _, t in ipairs(missing[1].things) do
  things[t.kind .. "/" .. t.name] = t
end
assert(things["species/Alphamon X"].nick == "Spark" and things["species/Alphamon X"].level == 12)
assert(things["items/Tea"].n == 3 and things["items/Ring"] and things["skills/Fire"])
-- saved without the mod, more than once, even deleted
text = St.text(St.copy(back, content))
clear()
apply()
back = load(text)
assert(Kept.missing(back, content)[1].state == "gone" and Kept.missing(back, content)[1].title == "The alpha")
assert(St.text(St.copy(back, content)):find("alpha:mon", 1, true))
text = St.text(St.copy(back, content))
print("saves: " .. #text .. " bytes")

-- and back again, with other mods before it, so that numbers are others
put(
  "alpha",
  'mod.digimon { id = "mon", name = "Alphamon X", like = 1 } mod.skill { id = "fire", name = "Fire", power = 5 } mod.item { id = "tea", name = "Tea" } mod.equipment { id = "ring", slot = "ring", name = "Ring" }'
)
errors = apply("alpha")
assert(not errors.alpha, errors.alpha)
back = load(text)
assert(not back.away and #Kept.missing(back, content) == 0)
local found
for _, l in ipairs({ back.party, back.reserve, back.farm }) do
  for _, m in ipairs(l) do
    if m.id == mon then found = m end
  end
end
assert(found and found.nick == "Spark" and found.level == 12)
assert(back.party[1].equip.ring == ring and Items.count(back, tea) == 3)
assert(back.party[1].moves[2] == fire)

-- A team that only a mod knows: somebody stands in, and the game goes on
state = St.new(content, true)
state.party, state.reserve, state.farm = { St.newMon(content, mon, 30) }, {}, {}
text = St.text(St.copy(state, content))
apply()
back = load(text)
assert(#back.party == 1 and content.species[back.party[1].id] and #back.away == 1)

-- Order and what mods want of each other ------------------------------------------------------------------------------
clear()
put(
  "a_mod",
  'mod.change("item", 0, { price = 1 }) mod.evolution { from = 1, to = "z_mod:mon", level = 3 }',
  'requires = { "z_mod" }'
)
put("z_mod", 'mod.digimon { id = "mon", name = "Z", like = 1 } mod.change("item", 0, { price = 2 })')
put("enemy", "mod.log(1)", 'conflicts = { "z_mod" }')
errors = apply("a_mod")
assert(errors.a_mod and Mods.issues(Mods.find("a_mod"), content.game)[1].bad, "z_mod is off")
errors = apply("a_mod", "z_mod")
assert(errors.a_mod and not errors.z_mod, "it comes too early")
assert(Mods.sort(), "sorted by what they need")
Games.adjust(content)
assert(not content.modErrors.a_mod, content.modErrors.a_mod)
assert(content.items[0].price == 1, "the later one has the last word")
assert(content.modNotes.a_mod[1] == "mods.twice", "and says so")
local mod = Mods.find("z_mod")
assert(Mods.move(mod, 1, content.game) and Mods.order[#Mods.order] ~= "nothing")
errors = apply("a_mod", "z_mod", "enemy")
assert(errors.enemy or errors.z_mod, "they do not get along")
assert(Mods.report(Mods.find("enemy"), content, content.game)[1].bad)

-- Files --------------------------------------------------------------------------------------------------------------
clear()
local function pack(prefix, more)
  local list = {
    { prefix .. "mod.lua", 'return { id = "packed", api = 1, version = "2.0" }' },
    { prefix .. "main.lua", 'local mod = ... mod.item { id = "a", name = "A" }' },
  }
  list[3] = more
  return Archive.zip(list)
end
assert(
  Packs.isMod(pack("")) and Packs.isMod(pack("packed-main/")) and not Packs.isMod(Archive.zip({ { "a.txt", "b" } }))
)
for _, bad in ipairs({ "../evil.lua", "a/../../evil.lua", "/evil.lua", "c:evil.lua" }) do
  assert(not Packs.open(pack("", { bad, "x" }), Mods.own), bad)
end
local p = assert(Packs.open(pack("packed-main/"), Mods.own))
-- A .zip stays as it is, and is one file that is opened once
assert(Packs.install(p) and files["mods/packed.zip"] and not files["mods/packed/main.lua"])
assert(not apply("packed").packed and content.items[number("items", "packed:a")])
assert(Packs.isPacked("packed") and Packs.has("packed", "main.lua") and not Packs.has("packed", "../mod.lua"))
local before = opened
assert(Packs.read("packed", "main.lua"):find("mod.item") and not Packs.read("packed", "other.lua"))
apply("packed")
assert(opened == before, "it is still open")
broken = true -- a console has slept
assert(Packs.read("packed", "main.lua") and opened == before + 1)
-- An update is written beside it first; a damaged one or one that is no mod is passed over
assert(Packs.install(assert(Packs.open(pack(""), Mods.own))))
assert(files["mods/packed.2.zip"] and not files["mods/packed.zip"])
files["mods/half.zip"], files["mods/no_mod.zip"] = pack(""):sub(1, 100), Archive.zip({ { "a.txt", "b" } })
assert(not apply("packed").packed and Packs.isPacked("packed"))
-- A folder counts before it, and a pack that is no .zip is unpacked as before
put("packed", 'mod.item { id = "b", name = "B" }')
assert(not apply("packed").packed and content.items[number("items", "packed:b")] and not Packs.isPacked("packed"))
files["mods/half.zip"], files["mods/no_mod.zip"] = nil, nil
-- One with a name that is not allowed is shown, does not stop the others, and can be deleted
files["mods/bad 2.zip"] = Archive.zip({ { "mod.lua", 'return { id = "bad_2", api = 1, version = "1" }' } })
assert(not apply("packed").packed and Mods.find("bad 2.zip").broken:find("a to z"))
assert(Packs.remove("bad 2.zip") and not files["mods/bad 2.zip"])
assert(not pcall(function() assert(Packs.open(Archive.zip({ { "mod.lua", 'return { id = "bad_2" }' } }), Mods.own)) end))
p = assert(Packs.open(pack("packed-main/"), Mods.own))
p.bytes = nil
assert(Packs.install(p) and files["mods/packed/main.lua"] and not folders["mods/packed.new"])
assert(not files["mods/packed.2.zip"])
assert(not apply("packed").packed and content.items[number("items", "packed:a")])
assert(Packs.remove("packed") and not files["mods/packed/mod.lua"])
assert(Packs.install(assert(Packs.open(pack(""), Mods.own))) and Mods.scan() == nil and Packs.isPacked("packed"))
assert(Packs.remove("packed") and not files["mods/packed.zip"])
apply()
assert(not Mods.find("packed") and whole() == untouched)
assert(not Packs.open(Archive.zip({ { "mod.lua", 'return { id = "repel", api = 1, version = "1" }' } }), Mods.own))

-- Conditions of all kinds, turned round with is = false, and flags by name ------------------------------------------------
clear()
local FLAGS = game.flags
local taken
for _, id in ipairs({ "dawn", "dusk", "lostevo", "dwds" }) do -- the demo game has those of World DS
  taken = {}
  for name, n in pairs(require("data.games." .. id .. ".game").flags) do
    assert(type(n) == "number" and name:match("^[A-Z][A-Z0-9_]*$"), id .. ": " .. name)
    assert(not taken[n], ("%s: %s and %s"):format(id, name, tostring(taken[n])))
    taken[n] = name
  end
end
local ONE = { TOURNAMENT = true, TRAINING = true, FIRST_MISSION_FORGIVEN = true, DIGI_JUICE_FRUIT_GONE = true }
for _, pair in ipairs({ { "dawn", "dusk" }, { "dusk", "dawn" } }) do -- the beginnings differ, else one mod can be for both
  local there = require("data.games." .. pair[2] .. ".game").flags
  for name in pairs(require("data.games." .. pair[1] .. ".game").flags) do
    assert(there[name] or ONE[name] or ONE[name:match("^%u+")], name .. " is not in " .. pair[2])
  end
end
for i, flag in ipairs(game.progress.rankFlags) do
  assert(taken[flag] == ({ "RANK_BRONZE", "RANK_SILVER", "RANK_GOLD", "RANK_PLATINUM", "RANK_KING" })[i])
end
put(
  "gamma",
  [[
mod.quest { id = "q", title = "Q", giver = { place = 0, x = 1, y = 1, look = 1 }, goals = { { level = 99 } } }
local function npc(x, needs) mod.npc { place = 0, x = x, y = 2, look = 1, needs = needs, words = "words",
  talk = function(state) return mod.quest_state(state, "q") end } end
npc(1, { { accepted = "q" }, { quest = "q", is = false } })
npc(2, { { accepted = "q", is = false } })
npc(3, { { flag = mod.flags.RANK_GOLD } })
npc(4, { { flag = mod.flags.RANK_GOLD, is = false }, { level = 99, is = false } })
npc(5, { { quest = "q" } })
]]
)
errors, notes = apply("gamma")
assert(not errors.gamma and not notes.gamma, errors.gamma)
state = St.new(content, true)
local function standing()
  field.slots = {}
  Mods.tell(content, "place", state, content, field)
  local out = {}
  for _, o in pairs(field.slots) do
    if o.y == 2 then out[#out + 1] = o.x end
  end
  table.sort(out)
  return table.concat(out)
end
local function says(x)
  talks = {}
  for _, o in pairs(field.slots) do
    if o.x == x and o.y == 2 then o.talk() end
  end
  return table.concat(talks, " ")
end
assert(standing() == "24" and says(2) == "words", standing())
Stories.data(state, "gamma").quests.q = { from = {} }
assert(standing() == "14" and says(1) == "accepted", standing())
Stories.data(state, "gamma").quests.q.done = true
state.flags[FLAGS.RANK_GOLD] = true
assert(standing() == "35" and says(5) == "done", standing())
clear()
for main, why in pairs({
  ["mod.log(mod.flags.NOT_THERE)"] = "there is no flag NOT_THERE",
  ["mod.flags.RANK_GOLD = 1"] = "cannot be changed",
}) do
  fails(main, why)
end
clear()

-- Lost Evolution: a wild one has a record of its own that points to the one a player has, and nobody wears rings ---------
local plain, group = content.species[10], content.groups[0]
local mine, enemy = {}, {}
for k, v in pairs(plain) do
  mine[k], enemy[k] = v, v
end
mine.wild, enemy.of, enemy.wild = nil, 10, enemy.wild or { level = 5, stats = { hp = 50 } }
content.species[10], content.species[900] = mine, enemy
content.groups[0] = { pick = { { species = 900, percent = 100 } }, step = group.step, area = {} }
game.slots = { "weapon", "armor" }
put(
  "delta",
  [[
mod.item { id = "pip", name = "Pip", text = "Pip.", effect = "none" }
mod.drop { digimon = 10, item = "pip", percent = 50 }
mod.encounter { digimon = 10, with = 10, percent = 20 }
]]
)
errors, notes = apply("delta")
assert(not errors.delta and not notes.delta, errors.delta)
assert(#content.groups[0].pick == 2 and content.groups[0].pick[2].species == 900, "the wild one comes")
assert(content.species[900].wild.drops[1].item == number("items", "delta:pip") and not content.species[10].wild)
clear()
fails('mod.equipment { id = "x", slot = "ring", name = "X", text = "x" }', "nobody wears a ring")
clear()
apply()
content.species[10], content.species[900], content.groups[0], game.slots = plain, nil, group, nil

-- The examples for authors: what their mod.lua says. tests/check_examples.lua runs them with a real ROM.
local function own(path)
  local f = assert(io.open(path, "rb"))
  local s = f:read("*a")
  f:close()
  return s
end
made("mods/frost_pack")
for _, name in ipairs({ "mod.lua", "main.lua", "tea.png", "watcher.png" }) do
  files["mods/frost_pack/" .. name] = own("examples/mods/frost_pack/" .. name)
end
Mods.scan()
mod = Mods.find("frost_pack")
assert(mod and not mod.broken and #mod.problems == 0, mod and (mod.broken or mod.problems[1]))
local list = io.popen("ls examples/mods")
for id in list:lines() do
  local one = Manifest.read(own("examples/mods/" .. id .. "/mod.lua"))
  assert(one.id == id and not one.broken and #one.problems == 0, id)
end
list:close()

-- Resource packs: only resources.lua, which is read and never run -----------------------------------------------------
clear()
local someone = next(content.species)
local known = assert(content.species[someone]).name
local function pack(text)
  made("mods/looks")
  files["mods/looks/mod.lua"] = 'return { id = "looks", api = 1, version = "1.0", title = "Looks" }'
  files["mods/looks/resources.lua"] = text
  for _, name in ipairs({ "map.png", "battle.png", "face.png", "robot.glb" }) do
    files["mods/looks/" .. name] = own("examples/mods/example_resources/" .. name)
  end
  return apply("looks")
end
local FIGURE =
  'picture = { file = "battle.png", width = 53, height = 66 }, model = { file = "%s", scale = 34, animations = { stand = "%s" } }'
local function look(file, stand)
  return ("return { digimon = { [%q] = { %s } } }"):format(known, FIGURE:format(file, stand))
end
local wrong, said = pack(look("robot.glb", "idle"))
assert(not wrong.looks, wrong.looks)
assert(#(said.looks or {}) == 0, (said.looks or {})[1])
wrong, said = pack('return { digimon = { Nobody = { walker = { file = "map.png", width = 18, height = 27 } } } }')
assert(not wrong.looks and #said.looks == 1, "what the game does not have is passed over, and said")
for text, why in pairs({
  [look("robot.glb", "dance")] = "there is no animation dance",
  [look("other.glb", "idle")] = "there is no file other.glb",
  [look("map.png", "idle")] = "is not a .glb file",
  [("return { digimon = { [%q] = { model = { file = 'robot.glb', scale = 1, animations = { stand = 'idle' } } } } }"):format(
    known
  )] = "needs a picture",
  ["return os.exit()"] = "resources.lua",
}) do
  wrong = pack(text)
  assert(wrong.looks and wrong.looks:find(why, 1, true), text .. "\n" .. tostring(wrong.looks))
end
-- An area in 3D: a table beside its files, for one game
local AREA = [[return { w = 8, h = 8, places = { [%s] = { 0, 0 } }, heights = { file = "h", cell = 4, columns = 2, rows = 2, zero = 0 },
  low = { { file = "a", texture = "b", vertices = 3, corners = 3, box = { 0, 0, 8, 8 } } } }]]
local lands = "return { areas = { [%q] = { { file = 'land/area.lua', built = { 5 }, flat = { 7 } } }, other = { { file = 'none.lua' } } } }"
files["mods/looks/land/area.lua"], files["mods/looks/land/h"] = AREA:format("7"), "abcd"
wrong = pack(lands:format(content.game.id))
assert(wrong.looks and wrong.looks:find("its meshes are missing", 1, true), tostring(wrong.looks))
files["mods/looks/land/a"], files["mods/looks/land/b"] = "", ""
wrong = pack(lands:format(content.game.id))
assert(not wrong.looks, wrong.looks)
assert(#content.lands == 1 and content.lands[1].built[5] and content.lands[1].flat[7] and content.lands[1].read("h") == "abcd")
assert(content.lands[1].source("h").path == "mods/looks/land/h" and not content.lands[1].source("none"))
files["mods/looks/land/area.lua"] = "return { w = 8 }"
wrong = pack(lands:format(content.game.id))
assert(wrong.looks and wrong.looks:find("w and h are missing", 1, true), tostring(wrong.looks))
-- Things of the map with a model of their own, like a chest that opens
local function chest(more)
  local one = "return { things = { [%q] = { [5] = { model = { file = 'robot.glb', scale = 1, animations = { stand = 'idle'%s } }, other = { [6] = {} } } }"
  return one:format(content.game.id, more)
end
wrong = pack(chest(", open = 'idle' } }, at = { 0, -7 }, turns = { [0] = 315 }, open = { 11, 14 }, wait = { [14] = 2 }"))
assert(not wrong.looks, wrong.looks)
local thing = content.modArt.things[5]
assert(thing.open[11] and thing.open[14] and not thing.open[0] and thing.turns[0] == 315 and thing.wait[14] == 2 and thing.at[2] == -7)
assert(thing.model.animations.open == "idle" and not content.modArt.things[6])
assert(thing.up == 0 and not next(thing.on) and not next(thing.shuts))
wrong = pack(chest(", open = 'idle' } }, turns = { [100] = 45 }, open = { 101 }, shuts = { 103 }, up = { [1007] = 40 }"))
thing = content.modArt.things[5]
assert(not wrong.looks and thing.turns[100] == 45 and thing.open[101] and thing.shuts[103] and thing.on[1007] == 40 and thing.up == 0)
wrong = pack(chest(" } }, open = { 1 }"))
assert(wrong.looks and wrong.looks:find("animations.open is missing", 1, true), tostring(wrong.looks))
-- With only one of the levels of a model the others are left out
wrong, said = pack(
  (look("robot.glb", "idle"):gsub('file = "robot.glb"', 'file = "big.glb", medium = "mid.glb", low = "robot.glb"'))
)
assert(not wrong.looks, wrong.looks)
assert(#said.looks == 2 and said.looks[1]:find("big.glb", 1, true), "in a folder this is said")
local seen
for _, art in pairs(content.modArt.figures) do
  seen = art.model
end
assert(seen.low == "robot.glb" and not seen.medium and not seen.high)
-- A pack for small devices may have only the lowest
wrong = pack((look("robot.glb", "idle"):gsub('file = "robot.glb"', 'lowest = "robot.glb"')))
assert(not wrong.looks, wrong.looks)
for _, art in pairs(content.modArt.figures) do
  seen = art.model
end
assert(seen.lowest == "robot.glb" and not seen.low and not seen.high)
-- People as models, with or without another sheet; those of other games are passed over
local BODY = '{ model = { file = "%s", scale = 16, animations = { stand = "idle", walk = "punch" } } }'
local function people(file) return ("return { people = { dwds = { [31] = %s }, dawn = { [2] = 5 } } }"):format(BODY:format(file)) end
wrong = pack(people("robot.glb"))
assert(not wrong.looks, wrong.looks)
assert(content.modArt.bodies[31].model.high == "robot.glb" and not content.modArt.walkers[31])
assert(#content.modArt.bodies[31].model.read("robot.glb") > 1000)
wrong = pack(people("nobody.glb"))
assert(wrong.looks and wrong.looks:find("no file nobody.glb", 1, true), wrong.looks)
clear()

-- Two packs for the same Digimon: of the first one nothing is left, also what the second one does not have
do
  local PART = {
    walker = 'walker = { file = "map.png", width = 18, height = 27 }',
    face = 'face = "face.png"',
    picture = 'picture = { file = "battle.png", width = 53, height = 66 }',
    model = 'model = { file = "robot.glb", scale = 34, animations = { stand = "idle" } }',
  }
  local function pack2(id, parts, more)
    made("mods/" .. id)
    files["mods/" .. id .. "/mod.lua"] = ('return { id = "%s", api = 1, version = "1.0", title = "%s" }'):format(id, id)
    local list = {}
    for i, name in ipairs(parts) do
      list[i] = PART[name]
    end
    files["mods/" .. id .. "/resources.lua"] = ("return { digimon = { [%q] = { %s } }, %s }"):format(
      known,
      table.concat(list, ", "),
      more or ""
    )
    for _, name in ipairs({ "map.png", "battle.png", "face.png", "robot.glb" }) do
      files["mods/" .. id .. "/" .. name] = own("examples/mods/example_resources/" .. name)
    end
  end
  local sp = content.species[someone]
  local twin -- another one with the same portrait and map sprite: then each gets a number of its own
  for id, o in pairs(content.species) do
    if type(o) == "table" and o.name ~= known and not twin then twin = id end
  end
  twin = content.species[twin]
  local walker, face, theirs = sp.walker, sp.face, { twin.walker, twin.face }
  -- Which pack each part is from, seen by its files: "first", "second" or nil
  local function from(art)
    if not art then return nil end
    local text = art.read("mod.lua")
    return text:match('id = "(%w+)"')
  end
  local function seen2()
    local a = content.modArt or { figures = {}, walkers = {}, faces = {} }
    local figure = a.figures[someone]
    return ("%s %s %s %s"):format(
      tostring(from(a.walkers[sp.walker])),
      tostring(from(a.faces[sp.face])),
      tostring(from(figure)),
      tostring(figure and figure.model and from(figure.model))
    )
  end
  local ALL = { "walker", "face", "picture", "model" }
  for _, shared in ipairs({ false, true }) do
    sp.walker, sp.face = 41, 42
    twin.walker, twin.face = shared and 41 or 43, shared and 42 or 44
    for _, case in ipairs({
      { ALL, "second second second second" },
      { { "picture" }, "nil nil second nil" },
      { { "walker" }, "second nil nil nil" },
      { { "face" }, "nil second nil nil" },
      { { "picture", "model" }, "nil nil second second" },
    }) do
      clear()
      pack2("first", ALL)
      pack2("second", case[1])
      Mods.order = { "first", "second" }
      local bad = apply("first", "second")
      assert(not bad.first and not bad.second, bad.first or bad.second)
      assert(seen2() == case[2], table.concat(case[1], ", ") .. ": " .. seen2())
      assert(not (content.modArt.walkers[41] and shared), "the other one keeps its own")
      Mods.order = { "second", "first" }
      apply("first", "second")
      assert(seen2() == "first first first first", "the order counts: " .. seen2())
      -- One that can't be used takes nothing away
      files["mods/second/resources.lua"] = files["mods/second/resources.lua"]:gsub("%.png", "_.png")
      Mods.order = { "first", "second" }
      bad = apply("first", "second")
      assert(bad.second and seen2() == "first first first first", seen2())
      apply()
      assert(sp.walker == 41 and sp.face == 42 and not content.modArt, "and nothing stays")
    end
  end
  -- What the second one is not about stays; people and items are replaced as a whole, too
  clear()
  local id, item
  for n, it in pairs(content.items) do
    if type(it) == "table" and it.name and not item then id, item = n, it.name end
  end
  local both = 'items = { [%q] = { %s } }, people = { %s = { [31] = { file = "map.png", width = 18, height = 27 } } }'
  local g = content.game.id
  pack2("first", ALL, both:format(item, 'icon = "face.png", picture = "face.png"', g))
  pack2("second", {}, both:format(item, 'icon = "face.png"', g):gsub("31", "32"))
  files["mods/second/resources.lua"] = files["mods/second/resources.lua"]:gsub("digimon = {.-} }, ", "")
  Mods.order = { "first", "second" }
  local bad = apply("first", "second")
  assert(not bad.first and not bad.second, bad.first or bad.second)
  assert(seen2() == "first first first first", seen2())
  assert(from(content.modArt.walkers[31]) == "first" and from(content.modArt.walkers[32]) == "second")
  assert(from(content.modArt.icons[id]) == "second" and from(content.modArt.pictures[id]) ~= "first", "no half item")
  -- Somebody with a model in the first pack and only a sheet in the second one: no model is left, also not in places in 3D
  clear()
  local Figures, Settings = require("src.ui.figures"), require("src.settings")
  local shown = Settings.walkers
  Settings.walkers = true
  pack2("first", ALL, 'people = { dwds = { [31] = { model = { file = "robot.glb", scale = 1, animations = { stand = "idle" } } } } }')
  pack2("second", { "picture", "model" }, 'people = { dwds = { [31] = { file = "map.png", width = 18, height = 27 } } }')
  Mods.order = { "first", "second" }
  bad = apply("first")
  assert(not bad.first and from(Figures.of(content, 31)) == "first" and from(Figures.of(content, sp.walker)) == "first", bad.first)
  bad = apply("first", "second")
  assert(not bad.first and not bad.second, bad.first or bad.second)
  assert(not content.modArt.bodies[31] and from(content.modArt.walkers[31]) == "second" and not Figures.of(content, 31))
  assert(from(Figures.of(content, sp.walker)) == "second", "the model of the pack that counts now")
  Settings.walkers = shown
  clear()
  apply()
  sp.walker, sp.face, twin.walker, twin.face = walker, face, theirs[1], theirs[2]
end

-- "Battle sprites" off: the figures of the game, not those of resource packs
do
  local Settings = require("src.settings")
  local before, old, new = Settings.models, { w = 1, h = 1 }, { w = 1, h = 1, over = true }
  local function make() return new end
  local host = { sprite = function() return old end, modArt = {} }
  for _, kind in ipairs({ "walkers", "faces", "icons", "pictures", "looks", "items" }) do
    host.modArt[kind] = {}
  end
  host.modArt.figures = { { over = true, make = make }, { make = make } }
  require("src.modding.art").join(host, function(t, k, v) t[k] = v end)
  local G = require("src.gfx")
  for how, want in pairs({ off = old, sprites = new, low = new }) do
    Settings.models = how
    assert(host.sprite(1) == want, how)
    assert(host.sprite(2) == new and host.sprite(3) == old, "what is not from a resource pack stays")
    assert((G.replaced(host, 1) or false) == (how ~= "off") and not G.replaced(host, 3))
  end
  Settings.models = before
end

-- Sheets with lines for standing, walking and cheering
local Art = require("src.modding.art")
local sheet = { w = 5 * 2, h = 9 * 2, rgba = ("\1\2\3\255"):rep(5 * 2 * 9 * 2) }
local sp = Art.walker(sheet, { width = 2, height = 2, stand = 2, ticks = { stand = 20, walk = 5 } })
assert(#sp.anims[7] == 2 and sp.anims[7][1].ticks == 20 and #sp.anims[15] == 3 and sp.anims[15][1].frame == 2)
assert(#sp.anims[17] == 5 and sp.anims[17][1].frame == 40 and sp.anims[17][1].ticks == 8)
assert(not pcall(Art.walker, sheet, { width = 2, height = 2, stand = 5 }))
assert(Encounter and Combat and damage and notes)
print("modding tests passed")
