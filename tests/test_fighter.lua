-- How a figure of a battle stands: its head file and the view of the classic screen, on invented bytes: luajit
-- tests/test_fighter.lua
package.path = "./?.lua;" .. package.path
love = love or { graphics = {}, keyboard = {}, system = { getOS = function() return "Windows" end }, timer = {} }
local nitro, App, Classic = require("src.rom.nitro"), require("src.app"), require("src.ui.battle.classic")

local plain = nitro.sprite
local function files() end
nitro.sprite = function() return { w = 82, h = 78, px = {}, x = -45, y = 29 } end
local function s16(...)
  local t = {}
  for _, v in ipairs({ ... }) do
    v = v % 65536
    t[#t + 1] = string.char(v % 256, math.floor(v / 256))
  end
  return table.concat(t)
end
local f = nitro.fighter(s16(144, 1, 0, -32, 10, -20, 0, 12, -1, -1), files)
assert(f.shadow == 1 and f.middle[1] == 0 and f.middle[2] == -32 and f.y == -67 and f.x == -45)
assert(f.poses.stand.ticks == 12 and f.poses.stand[1][1] == 0 and not f.poses.attack)
f = nitro.fighter(s16(144, 1, 0, -32, 10, -20, 0, 12, 1, 16, -1, -1, 3, 12, 4, 24, -1, -1, 3, 40, -1, -1), files)
assert(
  f.poses.stand.ticks == 28 and f.poses.attack[2][1] == 4 and f.poses.attack.ticks == 36 and f.poses.hurt[1][1] == 3
)
assert(f.picture(0) == f and f.picture(1) ~= f)
f = nitro.fighter(nil, files)
assert(f.y == -67 and f.shadow == nil, "a figure without a head file still stands")
local asked, read = {}, 0
nitro.sprite = function(_, _, _, cell, first)
  asked[cell] = first
  return { w = cell, h = 1, x = 0, y = 0 }
end
local function counted() read = read + 1 end
local head = s16(144, 1, 0, -32, 10, -20, 0, 12, 1, 16, -1, -1, 3, 12, 4, 24, -1, -1, 3, 40, -1, -1)
f = nitro.fighter(head, counted)
assert(asked[3] == 3 * 144 * 64 and f.picture(3).w == 3, "each picture has its own cell and its own tiles")
assert(f.picture(3).y == -96 and f.y == -96 and read == 1, "the files are read once for all of them")
-- on the disk: all together, and those an older version kept one by one are taken over
local disk = { [0] = { w = 10, y = 0 }, [3] = { w = 13, y = 0 } }
local function keep(n, make)
  if disk[n] == nil and make then disk[n] = make() end
  return disk[n]
end
asked = {}
f = nitro.fighter(head, counted, keep)
assert(f.w == 10 and f.picture(3).w == 13 and f.picture(1).w == 1 and not asked[3] and disk.all[4].w == 4)
nitro.sprite = plain

local tall = { x = -40, y = -150, w = 80, h = 160, middle = { 4, -64 } }
App.content = { species = {}, sprite = function(id) return id == 1 and tall or nil end }
local at, foe = { low = { x = 0, y = 0, w = 256, h = 192 } }, { id = 1, enemy = true, place = 2, parts = { [3] = {} } }
local b = { phase = "target", targets = { foe }, cursor = 1, actor = { id = 9 } }
local x, y, frames = Classic.goal(b, at)
assert(x == 16 and y == 60 and frames == 5, "aimed at: the place, as high as always")
b.skill = { targets = 6, effects = {} } -- two places: the middle of them
b.targets = { { place = 3, enemy = true, over = foe } }
assert(Classic.goal(b, at) == 154)
b.tilt = 12
assert(select(2, Classic.goal(b, at)) == 12, "looks up")
b.tilt = nil
local other = { id = 1, enemy = true, place = 4 }
b.phase, b.castOn = "cast", { foe, other }
x, y, frames = Classic.goal(b, at)
assert(x == (148 + 324) / 2 + 4 - 128 and y == 20 and frames == 22, "a skill: the middle of all who are hit")
b.castOn, b.actor = { { id = 9, place = 3 } }, other
assert(Classic.goal(b, at) == 324 + 4 - 128, "against the party: the one that acts")
b.phase, b.actor = "enemy", foe
x, y, frames = Classic.goal(b, at)
assert(x == 24 and y == 20 and frames == 22, "who acts: its middle")
assert(Classic.spot(b, foe)[1] == 148, "a large one is drawn from the place of the part with the HP")
foe.id = 2
assert(Classic.spot(b, foe)[1] == 192, "without a figure of its own in the middle of its places")
b.phase = "command"
local _, up, _, room = Classic.goal(b, at)
assert(Classic.goal(b, at) == nil and up == 60 and room == 472 - 256, "wanders")
b.up = 44
assert(select(2, Classic.goal(b, at)) == 44, "as high as it was before")
print("ok")
