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
-- Lost Evolution has no head files; the first three animations of the cells are the same three rows
do
  local function u32(...)
    local t = {}
    for _, v in ipairs({ ... }) do
      t[#t + 1] = s16(v % 65536, math.floor(v / 65536))
    end
    return table.concat(t)
  end
  local rows, data = { { { 0, 6 }, { 1, 6 } }, { { 3, 20 } }, { { 4, 9 } }, { { 7, 5 } } }, ""
  local seqs, frames, count = "", "", 0
  for _, row in ipairs(rows) do
    seqs = seqs .. s16(#row, 0) .. u32(0, 0, 8 * count)
    for _, f in ipairs(row) do
      frames, data, count = frames .. u32(#data) .. s16(f[2], 0), data .. s16(f[1]), count + 1
    end
  end
  local body = s16(4, count) .. u32(24, 24 + #seqs, 24 + #seqs + #frames, 0, 0) .. seqs .. frames .. data
  local moves = "RNAN" .. s16(0xFEFF, 0x0100) .. u32(24 + #body) .. s16(16, 1) .. "KNBA" .. u32(8 + #body) .. body
  asked = {}
  f = nitro.fighter(nil, files, nil, moves)
  assert(f.poses.stand.ticks == 12 and f.poses.stand[2][1] == 1 and f.poses.attack[1][1] == 3)
  assert(f.poses.hurt[1][1] == 4 and f.poses.hurt.ticks == 9 and f.picture(4).w == 4 and not asked[7])

  -- which one is seen when: with a head file the first of a row a tick longer
  local G = require("src.gfx")
  local image = G.image
  G.image = function() return "base" end
  local function look(even, name, last)
    local seen = {}
    for t = 0, last do
      local n = 0
      local sp = { x = 0, y = 0, picture = function(i) n = i end }
      sp.poses =
        { stand = { { 0, 2 }, { 1, 2 }, ticks = 4, even = even }, attack = { { 3, 3 }, ticks = 3, even = even } }
      G.pose({ sprite = function() return sp end }, 1, { name, t })
      seen[#seen + 1] = n
    end
    return table.concat(seen)
  end
  assert(look(nil, "stand", 9) == "0001100011")
  assert(look(true, "stand", 7) == "00110011")
  assert(look(nil, "attack", 5) == "333310")
  assert(look(true, "attack", 4) == "33310")
  G.image = image
end
nitro.sprite = plain

local tall = { x = -40, y = -150, w = 80, h = 160, middle = { 4, -64 } }
App.content = {
  game = { classic = {} },
  species = {},
  sprite = function(id) return id == 1 and tall or nil end,
}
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
local x, n = 195, 0
while x ~= 104 do
  x, n = x + Classic.ease(104 - x), n + 1
end
assert(n == 12 and Classic.ease(20) == 8 and Classic.ease(-3) == -1, "the view slows down as in Lost Evolution")
App.content.game.classic.near = 10
b.phase, b.way = "wait", nil
assert(select(3, Classic.goal(b, at)) == 10, "World DS takes ten frames")
print("ok")
