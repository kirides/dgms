-- The examples for authors of mods with real ROMs (not part of the normal tests), in each game that is there: every one
-- alone and all of them together without an error or a note, and the side story of the game from its first chapter to its
-- last. ROM paths: DWDS_ROM, DAWN_ROM, DUSK_ROM and LOSTEVO_ROM. The example that borrows pictures from Dawn is left out
-- without that one.
package.path = "./?.lua;" .. package.path
local PATH = "examples/mods"
local function read(path)
  local f = io.open(path, "rb")
  local s = f and f:read("*a")
  if f then f:close() end
  return s
end
local ids, files = {}, {}
local p = io.popen('ls "' .. PATH .. '"') -- no LÖVE here that could list a folder
for id in p:lines() do
  ids[#ids + 1] = id
end
p:close()
local fs = {}
function fs.read(path) return files[path] or read("examples/" .. path) end
function fs.getInfo(path)
  if path == "mods" or path:match("^mods/[^/]+$") then return { type = "directory" } end
  return fs.read(path) and { type = "file" } or nil
end
function fs.getDirectoryItems(path) return path == "mods" and ids or {} end
function fs.load(path) return loadstring(fs.read(path) or error(path)) end
function fs.write(path, text)
  files[path] = text
  return true
end

local Games, Mods = require("src.games"), require("src.mods")
local Numbers, Stories = require("src.modding.numbers"), require("src.modding.stories")
local Items, St, Rules = require("src.items"), require("src.state"), require("data.rules")
local roms = {}
for id, name in pairs({ dwds = "DWDS_ROM", dawn = "DAWN_ROM", dusk = "DUSK_ROM", lostevo = "LOSTEVO_ROM" }) do
  local path = os.getenv(name)
  roms[id] = path and assert(read(path), name .. ": cannot read " .. path)
end
function Mods.has(id) return roms[id] ~= nil end
function Mods.open(id) return Games.guest(roms[id]) end
love = { filesystem = fs }

local content
local function apply(...)
  Mods.values = {}
  for _, id in ipairs({ ... }) do
    Mods.values[id] = true
  end
  Mods.sort() -- example_addon wants to come after example_item
  Games.adjust(content)
  for id, why in pairs(content.modErrors) do
    error(id .. ": " .. why)
  end
  return content.modNotes
end

-- Each alone, and all together
local function load()
  local every = {}
  for _, id in ipairs(ids) do
    local mod = Mods.find(id)
    local why = not mod and "not found" or mod.broken
    assert(not why, id .. ": " .. tostring(why))
    local fits = false
    for _, game in ipairs(mod.game) do
      fits = fits or game == content.game.id
    end
    for _, game in ipairs(mod.uses or {}) do
      fits = fits and roms[game] ~= nil
    end
    if fits then
      assert(not mod.problems[1], id .. ": " .. tostring((mod.problems[1] or {}).text or mod.problems[1]))
      every[#every + 1] = id
      local notes = id == "example_addon" and apply("example_item", id) or apply(id)
      for of, list in pairs(notes) do
        assert(#list == 0, of .. ": " .. table.concat(list, "\n"))
      end
    end
  end
  apply((unpack or table.unpack)(every)) -- together some change the same thing, and say so
  return #every
end

-- The side stories ----------------------------------------------------------------------------------------------------
-- What a test needs to play one: a state, a field where everybody stands who would be there, and battles that are won
local function player(mod)
  apply(mod)
  local P = { state = St.new(content, true), fought = {} }
  local state, said = P.state, {}
  local field = { index = 0, slots = {}, events = {}, p = { x = 0, y = 0 }, direction = function() return 7 end }
  function field:put(slot, o) self.slots[slot] = o end
  function field.events:ask(text, options, done)
    said[#said + 1] = text
    done(options and 0 or nil)
  end
  function field.events:battle(wild, won)
    local list = {}
    for i, id in ipairs(wild.members) do
      list[i] = St.newWild(content, id, Rules.wildLevels, math.random)
    end
    Mods.tell(content, "enemies", state, content, wild, list, math.random)
    P.fought[#P.fought + 1] = list
    won()
  end
  function P.number(kind, name) return Numbers.of(kind, mod .. ":" .. name) end
  -- Everybody of this mod who stands in a place now, by where they stand
  function P.there(place)
    field.index, field.slots = place, {}
    Mods.tell(content, "place", state, content, field)
    local out = {}
    for _, o in pairs(field.slots) do
      local at = o.x .. "," .. o.y
      assert(not out[at], "two at one spot: " .. place .. " " .. at)
      out[at] = o
    end
    return out
  end
  function P.speak(place, x, y)
    said = {}
    local who = P.there(place)[x .. "," .. y]
    assert(who, ("nobody at %d: %d,%d"):format(place, x, y)).talk()
    return said
  end
  function P.is(quest, wanted)
    local r = Stories.quest(state, { mod = mod, id = quest })
    local now = r and (r.done and "done" or "accepted")
    assert(now == wanted, ("%s is %s, not %s"):format(quest, tostring(now), tostring(wanted)))
  end
  function P.flag(name) state.flags[assert(content.game.flags[name], name)] = true end
  function P.give(item, n) Items.add(state, content, P.number("items", item), n) end
  function P.owned() return #state.party + #state.reserve + #state.farm end
  function P.finish(fights)
    assert(#P.fought == fights, #P.fought .. " battles")
    for _, list in ipairs(P.fought) do
      local out = {}
      for i, m in ipairs(list) do
        out[i] = ("%s Lv %d HP %d"):format(content.species[m.id].name, m.level, m.stats.hp)
      end
      print("  " .. table.concat(out, ", "))
    end
    for _ = 1, 5 do
      Mods.tell(content, "day", state, content)
    end
    for _, list in pairs(content.modNotes) do
      error(table.concat(list, "\n"))
    end
  end
  return P
end

local PLAY = {}
function PLAY.dwds()
  local P = player("lost_signal")
  local speak, there, is, flag = P.speak, P.there, P.is, P.flag
  local function nera() return speak(4, 206, 106) end
  assert(not there(4)["206,106"], "not before its time")
  flag("GABUMON_FOUND")
  nera()
  is("static", "accepted")
  P.give("shard", 3)
  nera()
  is("static", "done")
  nera()
  is("small_voice", nil)
  flag("RANK_BRONZE")
  nera()
  is("small_voice", "accepted")
  assert(not there(23)["390,110"], "the swarm waits for Beepmon")
  speak(22, 294, 306)
  speak(23, 390, 110)
  local size = P.owned()
  speak(22, 294, 306)
  assert(P.owned() == size + 1 and not there(22)["294,306"], "it came along")
  nera()
  is("small_voice", "done")
  flag("RANK_SILVER")
  nera()
  is("voices", "accepted")
  assert(not there(37)["420,260"], "first the silent ones")
  speak(37, 166, 330)
  speak(37, 240, 344)
  speak(37, 336, 296)
  speak(37, 420, 260)
  assert(speak(37, 166, 330)[1]:find("La la"), "it has its voice back")
  nera()
  is("voices", "done")
  flag("JUNK_FACTORY_CLEARED")
  nera()
  speak(87, 356, 356)
  P.give("shard", 4)
  nera()
  is("jammer", "done")
  flag("RANK_PLATINUM")
  nera()
  speak(113, 249, 140)
  nera()
  is("silence", "done")
  nera()
  is("epilogue", nil)
  flag("STORY_DONE")
  nera()
  speak(4, 176, 118)
  speak(4, 176, 118) -- as often as one likes
  St.join(P.state, content, P.number("species", "tunemon"), 20)
  nera()
  is("epilogue", "done")
  assert(#nera() == 1)
  P.finish(6)
end

function PLAY.dawn()
  local P = player("last_letter")
  local speak, there, is, flag = P.speak, P.there, P.is, P.flag
  local home, away = 4, 26
  if content.game.id == "dusk" then
    home, away = away, home
  end
  local function sender() return speak(home, 440, 258) end

  assert(not there(home)["440,258"], "not before its time")
  flag("FIRST_MISSION_DONE")
  sender()
  is("sender", "accepted")
  P.give("scrap", 3)
  sender()
  is("sender", "done")
  sender()
  is("courier", nil)
  flag("LIMIT_VALLEY_DONE")
  sender()
  is("courier", "accepted")
  assert(not there(107)["510,318"], "the ink waits for Stampmon")
  speak(103, 92, 278)
  speak(107, 510, 318)
  local size = P.owned()
  speak(103, 92, 278)
  assert(P.owned() == size + 1 and not there(103)["92,278"], "it came along")
  sender()
  is("courier", "done")
  flag("UNION_ATTACK_DONE")
  sender()
  speak(98, 64, 206)
  speak(98, 126, 72)
  assert(not there(98)["676,190"], "first all three")
  assert(#speak(98, 160, 234) == 3, "the last one sees something")
  speak(98, 676, 190)
  sender()
  is("readers", "done")
  flag("THRILLER_RUINS_DONE")
  sender()
  speak(254, 512, 208)
  sender()
  is("blank", "done")
  assert(not there(away)["440,258"], "not before the letter is written")
  sender()
  is("delivered", nil)
  flag("STORY_DONE")
  sender()
  sender()
  is("delivered", "accepted")
  speak(away, 440, 258)
  sender()
  is("delivered", "done")
  assert(there(home)["474,272"] and not there(away)["440,258"], "together at last")
  speak(home, 420, 284)
  speak(home, 420, 284) -- as often as one likes
  P.finish(5)
end
PLAY.dusk = PLAY.dawn

function PLAY.lostevo()
  local P = player("flotsam")
  local speak, there, is, flag = P.speak, P.there, P.is, P.flag
  local function finn() return speak(2020, 200, 330) end

  assert(not there(2020)["200,330"], "not before its time")
  flag("QUESTS_OPEN")
  finn()
  is("ashore", "accepted")
  P.give("piece", 3)
  finn()
  is("ashore", "done")
  finn()
  is("stranded", nil)
  flag("HOLE_FOUND")
  finn()
  is("stranded", "accepted")
  assert(not there(2063)["100,300"], "the crumbs wait for Driftmon")
  speak(2063, 110, 100)
  speak(2063, 100, 300)
  local size = P.owned()
  speak(2063, 110, 100)
  assert(P.owned() == size + 1 and not there(2063)["110,100"], "it came along")
  finn()
  is("stranded", "done")
  flag("REGISTER_JUNGLE_CLEARED")
  finn()
  speak(2202, 126, 72)
  speak(2205, 360, 668)
  assert(not there(2202)["676,190"], "first all three")
  assert(#speak(2205, 88, 344) == 3, "the last one sees something")
  speak(2202, 676, 190)
  finn()
  is("left", "done")
  flag("BANCHO_LEOMON_BEATEN")
  finn()
  speak(2391, 600, 130)
  finn()
  is("entry", "done")
  finn()
  is("ferry", nil)
  flag("STORY_DONE")
  finn()
  is("ferry", "accepted")
  P.give("piece", 5)
  finn()
  is("ferry", "done")
  speak(2020, 238, 350)
  speak(2020, 238, 350) -- as often as one likes
  P.finish(5)
end

local any = false
for _, id in ipairs({ "dwds", "dawn", "dusk", "lostevo" }) do
  if roms[id] then
    any = true
    content = Games.load(roms[id])
    Mods.scan()
    print(("%s: %d of %d examples"):format(id, load(), #ids))
    PLAY[id]()
  end
end
assert(any, "no ROM: DWDS_ROM, DAWN_ROM, DUSK_ROM or LOSTEVO_ROM")
print("passed")
