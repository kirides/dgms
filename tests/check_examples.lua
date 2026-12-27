-- The examples for authors of mods with a real ROM (not part of the normal tests): each alone and all of them together
-- without an error or a note, and the side story "The Lost Signal" from its first chapter to its last. ROM paths:
-- DWDS_ROM, and DAWN_ROM for the example that borrows pictures from Dawn, which is left out without it.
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
local dawn = os.getenv("DAWN_ROM") and read(os.getenv("DAWN_ROM"))
local other = dawn and Games.find(dawn).id
function Mods.has(id) return id == other end
function Mods.open() return Games.guest(dawn) end
love = { filesystem = fs }
local content = Games.load(assert(read(assert(os.getenv("DWDS_ROM")))))
Mods.scan()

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
local every = {}
for _, id in ipairs(ids) do
  local mod = Mods.find(id)
  local why = not mod and "not found" or mod.broken or mod.problems[1]
  assert(not why, id .. ": " .. tostring(type(why) == "table" and why.text or why))
  if not (mod.uses and mod.uses[1] and mod.uses[1] ~= other) then
    every[#every + 1] = id
    local notes = id == "example_addon" and apply("example_item", id) or apply(id)
    for of, list in pairs(notes) do
      assert(#list == 0, of .. ": " .. table.concat(list, "\n"))
    end
  end
end
apply((unpack or table.unpack)(every)) -- together some change the same thing, and say so

-- The side story ------------------------------------------------------------------------------------------------------
apply("lost_signal")
local F = content.game.flags
local function number(kind, name) return Numbers.of(kind, "lost_signal:" .. name) end
local state = St.new(content, true)
local said, fought = {}, {}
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
  fought[#fought + 1] = list
  won()
end
-- Everybody of this mod who stands in a place now, by where they stand
local function there(place)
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
local function speak(place, x, y)
  said = {}
  local who = there(place)[x .. "," .. y]
  assert(who, ("nobody at %d: %d,%d"):format(place, x, y)).talk()
  return said
end
local function nera() return speak(4, 206, 106) end
local function is(quest, wanted)
  local r = Stories.quest(state, { mod = "lost_signal", id = quest })
  local now = r and (r.done and "done" or "accepted")
  assert(now == wanted, ("%s is %s, not %s"):format(quest, tostring(now), tostring(wanted)))
end
local function shards(n) Items.add(state, content, number("items", "shard"), n) end

assert(not there(4)["206,106"], "not before its time")
state.flags[F.GABUMON_FOUND] = true
nera()
is("static", "accepted")
shards(3)
nera()
is("static", "done")
nera()
is("small_voice", nil)
state.flags[F.RANK_BRONZE] = true
nera()
is("small_voice", "accepted")
assert(not there(23)["390,110"], "the swarm waits for Beepmon")
speak(22, 294, 306)
speak(23, 390, 110)
local size = #state.party + #state.reserve + #state.farm
speak(22, 294, 306)
assert(#state.party + #state.reserve + #state.farm == size + 1 and not there(22)["294,306"], "it came along")
nera()
is("small_voice", "done")
state.flags[F.RANK_SILVER] = true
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
state.flags[F.JUNK_FACTORY_CLEARED] = true
nera()
speak(87, 356, 356)
shards(4)
nera()
is("jammer", "done")
state.flags[F.RANK_PLATINUM] = true
nera()
speak(113, 249, 140)
nera()
is("silence", "done")
nera()
is("epilogue", nil)
state.flags[F.STORY_DONE] = true
nera()
speak(4, 176, 118)
speak(4, 176, 118) -- as often as one likes
St.join(state, content, number("species", "tunemon"), 20)
nera()
is("epilogue", "done")
assert(#nera() == 1 and #fought == 6)
for _, list in ipairs(fought) do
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
print(#every .. " of " .. #ids .. " examples passed")
