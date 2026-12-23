-- Slots, copies and files to take elsewhere, on a file system in memory: luajit tests/test_saves.lua
package.path = "./?.lua;" .. package.path
require("src.lang")                                -- reads its words before there is an invented file system
local files = {}
love = { filesystem = {
  getInfo = function(f) return files[f] and { type = "file", modtime = 5 } or nil end,
  read = function(f) return files[f] end,
  write = function(f, s) files[f] = s; return true end,
  remove = function(f) files[f] = nil; return true end,
  createDirectory = function() return true end,
  load = function(f) return assert(loadstring(files[f])) end,
  getDirectoryItems = function(dir)
    local out = {}
    for f in pairs(files) do
      if dir == "" and not f:find("/") then out[#out + 1] = f elseif dir ~= "" and f:sub(1, #dir + 1) == dir .. "/" then out[#out + 1] = f:sub(#dir + 2) end
    end
    return out
  end } }
local St = require("src.state")
local Saves = require("src.saves")

local function state(name, time) return { name = name, time = time, money = 7, place = "A \"b\"\n\\c\0d\1282", party = { { id = 3, level = 9, nick = "Q" } }, flags = { [12] = true, [13] = false }, x = -1.5 } end
assert(#Saves.list("dawn") == 0 and Saves.free("dawn") == 1 and Saves.newest("dawn") == nil)
files[St.file("dawn", 1)] = St.text(state("One", 60))
files[St.file("dawn", 3)] = St.text(state("Three", 90))
files[St.file("dusk", 2)] = St.text(state("Other", 90))
files["save-dawn-before-20251222-101112.lua"], files["demo.lua"], files["save-dawn-01.lua"] = "return {}", "return {}", "return {}"
local list = Saves.list("dawn")
assert(#list == 2 and list[1].slot == 1 and list[2].slot == 3 and list[2].name == "Three" and list[1].team[1].id == 3 and list[1].team[1].name == "Q")
assert(Saves.free("dawn") == 2)

-- copies: the same text is not kept twice, and the oldest ones go
assert(Saves.keep("dawn", 1) and Saves.keep("dawn", 1) and #Saves.backups("dawn") == 1)
for i = 1, 14 do files[St.file("dawn", 1)] = St.text(state("One", 60 + i)); assert(Saves.keep("dawn", 1)) end
assert(#Saves.backups("dawn") == Saves.KEEP, #Saves.backups("dawn"))
assert(Saves.keep("dawn", 7), "nothing there, nothing to keep")
assert(Saves.duplicate(Saves.backups("dawn")[1]) == 2 and files[St.file("dawn", 2)])
assert(Saves.remove(Saves.list("dawn")[3]) and not files[St.file("dawn", 3)] and Saves.backups("dawn")[1])
local there = false
for _, b in ipairs(Saves.backups("dawn")) do there = there or b.slot == 3 and b.name == "Three" end
assert(there, "a deleted save stays among the copies")

-- out and in again
local bytes, name = Saves.export(Saves.list("dusk")[1])
assert(name:match("^dusk%-Other%-%d+%.dwsave$") and Saves.isExport(bytes))
local id, data = Saves.parse(bytes)
local want = state("Other", 90)
assert(id == "dusk" and data.name == "Other" and data.place == want.place and data.x == -1.5 and data.flags[12] == true and data.flags[13] == false and data.party[1].level == 9)
assert(St.text(data):find("Other"))
-- what comes from elsewhere is never run
for _, bad in ipairs({ "", "return {}", "-- dwds-engine save: dusk\nreturn os.exit()", "-- dwds-engine save: dusk\nreturn { [\"party\"] = {}, [\"x\"] = (function() end)() }",
  bytes .. "os.exit()", bytes:sub(1, -20), "-- dwds-engine save: dusk\nreturn {}", "-- dwds-engine save: dusk\nreturn " .. ("{ [1] = "):rep(100000), "\27LJ" }) do
  assert(Saves.parse(bad) == nil, bad:sub(1, 80))
end
-- into a free slot, if the game can play it
love.math = { random = math.random }
local content = require("src.demo").load(require("data.games.dwds.game"))
local mine = { name = "New", time = 3, map = 0, party = { { id = 2, level = 9, exp = 0, hp = 12 } } }
files[St.file("dwds", 1)] = St.text(mine)
local _, back = Saves.parse((Saves.export(Saves.list("dwds")[1])))
assert(Saves.import(back, content) == 2 and #Saves.list("dwds") == 2 and Saves.list("dwds")[2].name == "New")
local slot, why = Saves.import({ party = { { id = 9999, level = 1, hp = 1 } } }, content)
assert(not slot and why:find("does not fit") and #Saves.list("dwds") == 2)
assert(not Saves.import({ party = {} }, content))
print("saves tests passed")
