-- Repairing Bug Plates (src/restore.lua, src/restorepicture.lua) with a made-up plate: luajit tests/test_restore.lua
package.path = "./?.lua;" .. package.path
local R, Picture = require("src.restore"), require("src.restorepicture")
local floor = math.floor

-- A picture whose left part is full where fits(x, y) says so, and whose shapes are full, too
local function picture(colour, fits)
  local rows = {}
  for y = 0, 127 do
    for x = 0, 255 do
      rows[#rows + 1] = string.char((x >= 192 or fits(x, y)) and colour or 0)
    end
  end
  return {
    w = 256,
    h = 128,
    index = table.concat(rows),
    palette = { [1] = { 255, 0, 0 }, [2] = { 0, 255, 0 }, [15] = { 9, 9, 9 }, [255] = { 9, 9, 9 } },
  }
end
local function box(x0, y0, x1, y1)
  return function(x, y) return x >= x0 and y >= y0 and x < x1 and y < y1 end
end
local sheets = {
  [0] = picture(1, function() return false end), -- holes, putty and dust: shapes only
  picture(1, box(40, 32, 120, 96)), -- the plate
  picture(255, box(40, 32, 72, 64)), -- crystals over a part of it, whose shapes take away
}
local HOLES, DUST = { { 10, 8 }, { 11, 8 } }, { { 5, 10 }, { 6, 10 }, { 9, 6 } }
local pictures = {
  picture = function(n) return sheets[n] end,
  broken = function(p) return p.holes and HOLES or {} end,
  dusty = function(p) return p.dust and DUST or {} end,
  common = { holes = 0 },
}
local all = require("data.games.lostevo.game").restore.tools
local tools = R.best(all, function(id) return id ~= 888 and id ~= 891 end)
assert(tools[3] == all[887] and tools[5] == all[890])
assert(R.best(all, function() return true end)[3] == all[888], "the better putty")

local function plate(crystals)
  local p = {
    seconds = 60,
    depth = 34,
    damage = 10,
    holes = true,
    dust = { picture = 0, strength = 110 },
    plate = { picture = 1, strength = 50 },
    crystals = {},
  }
  for i = 1, crystals or 0 do
    p.crystals[i] = { picture = 2, strength = 80, spread = 20, through = 95 }
  end
  return p
end
local function new(crystals, options) return R.new(plate(crystals), pictures, tools, options) end
local function at(x, y) return y * R.W + x end
local function middle(x, y)
  local px, py = R.place(x, y)
  return px + 5, py + 4
end
-- n steps with the tool on a cell; shake: rubs to and fro
local function hold(g, x, y, n, shake)
  local px, py = middle(x, y)
  for i = 1, n do
    g:step(px + (shake and (i % 2 * 2 - 1) * shake or 0), py, true)
  end
  g:step()
end
local function rest(g, n)
  for _ = 1, n do
    g:step()
  end
end

-- a place in px and its cell: each cell finds itself, beside the field there is none
for y = 2, 17 do
  for x = 2, 24 do
    local cx, cy = R.cell(middle(x, y))
    assert(cx == x and cy == y, x .. " " .. y)
  end
end
assert(not R.cell(1, 50) and not R.cell(221, 50) and not R.cell(50, 170))
-- who is my neighbour, has me as one
for y = 4, 12 do
  for x = 4, 12 do
    for n = 1, 6 do
      local d, back = R.near[x % 2][n], false
      for k = 1, 6 do
        local e = R.near[(x + d[1]) % 2][k]
        back = back or d[1] + e[1] == 0 and d[2] + e[2] == 0
      end
      assert(back)
    end
  end
end

-- crystals: the hammer goes through three layers over time, beside them it hurts the plate
do
  local g = new(3)
  assert(g.kind == 0 and #g.crystals == 3 and g.crystals[3].left > 8 and not g.phase)
  local all3 = g.crystals[3].left
  assert(not g:choose(3) or g.kind == 3)
  assert(g:choose(2) and g.tool == all[886])
  hold(g, 9, 7, 1)
  assert(g.busy, "it takes a while")
  rest(g, 60)
  assert(not g.busy and g.crystals[1].clear[at(9, 7)] and not g.crystals[3].clear[at(9, 7)])
  assert(g.crystals[2].value[at(9, 7)] < 80, "5 of 100 go through")
  assert(g.hp == 50)
  for _ = 1, 12 do
    hold(g, 9, 7, 1)
    rest(g, 60)
  end
  assert(g.crystals[3].left < all3, "the lowest ones count")
  g = new(3)
  g:choose(2)
  hold(g, 15, 11, 1)
  rest(g, 60)
  assert(g.hp < 50 and g.holes.more > 0, "a blow on the bare plate makes holes")
end

-- a blow does not go through an old hole beside which it makes a new one, but around it
do
  local function left(hole)
    local g = new(1)
    local l = g.crystals[1]
    if hole then
      hold(g, 8, 8, 80)
      rest(g, 10)
      assert(l.clear[at(8, 8)] and l.rim[at(8, 8)], "it lies beside others")
    end
    g:choose(2)
    hold(g, 8, 5, 1)
    rest(g, 60)
    assert(l.clear[at(8, 7)] and l.value[at(7, 9)] == 40, "the new hole")
    return l.value[at(8, 9)]
  end
  assert(left(false) == 40 and left(true) == 60)
end

-- while the plate still shakes from the last hole, a blow on it is not heard
do
  local g = new(1)
  g:choose(2)
  local px, py = middle(14, 11)
  g.stun = 30
  g:step(px, py, true)
  assert(g.heard.hammer and not g.heard["hammer.plate"] and not g.heard["hammer.nothing"], "only the hammer itself")
  g = new(1)
  g:choose(2)
  g:step(px, py, true)
  assert(g.heard.hammer and g.heard["hammer.plate"])
end

-- the laser burns one cell
do
  local g = new(1)
  hold(g, 8, 7, 80)
  assert(g.crystals[1].clear[at(8, 7)] and not g.crystals[1].clear[at(9, 7)] and g.crystals[1].gone == 1)
  g = new(1)
  hold(g, 14, 11, 100)
  assert(g.hp == 40, "it feels nothing for a while after a hole")
  hold(g, 14, 11, 40)
  assert(g.hp == 30)
end

-- a plate that is hit too often breaks
do
  local g = new(1)
  g:choose(2)
  for _ = 1, 40 do
    hold(g, 14, 11, 1)
    rest(g, 60)
  end
  assert(g.result == "broken" and g.hp == 0)
  local ticks = g.ticks
  g:step()
  assert(g.ticks == ticks, "then nothing goes on")
end

-- no crystals: putty, file, cleaner, and it is whole
do
  local g = new(0)
  assert(g.phase == 2 and g.kind == 3 and g.holes.left == 2 and g.dust.left == 3)
  local shown, painted = Picture.new(g, pictures), 0
  assert(shown:update(function() painted = painted + 1 end) and painted == Picture.W * Picture.H)
  assert(not shown:update(function() error("nothing has changed") end))
  assert(g:percent() == 0)
  hold(g, 12, 10, 3)
  hold(g, 13, 10, 3)
  assert(g.wet == 2 and g.putty.value[at(12, 10)] == 36)
  painted = 0
  assert(shown:update(function() painted = painted + 1 end) and painted < 1000, "only what has changed")
  g:choose(4)
  hold(g, 12, 10, 60)
  assert(g.wet == 2, "held still it does not file")
  hold(g, 12, 10, 56, 1)
  hold(g, 13, 10, 56, 1)
  assert(g.wet == 0 and g.holes.left == 0 and g.holes.gone == 2, "smooth, and the hole is filled")
  assert(g.dust.value[at(12, 10)] == 0)
  g:choose(5)
  for _, c in ipairs(DUST) do
    hold(g, c[1] + 2, c[2] + 2, 200, 2)
  end
  assert(g.result == "done" and g:percent() == 100 and g.hp == 50)
  local missed = g:missed()
  assert(missed.crystals + missed.holes + missed.putty + missed.dust == 0)
  assert(g:points() == 100 + g:rest() and g:points(10) == 100 + floor(g:rest() / 10))
end

-- putty: drawn to others only as far as it goes, held still it runs all around
do
  local g = new(0)
  for x = 8, 15 do
    local px, py = middle(x, 9)
    for _ = 1, 4 do
      g:step(px, py, true)
    end
  end
  assert(g.wet == 4, g.wet)
  g = new(0)
  hold(g, 12, 9, 60)
  assert(g.wet == 7, g.wet)
end

-- time: over with something done there is a part of it, more time with a mod
do
  local g = new(0)
  assert(g:seconds() == 60 and new(0, { times = 10 }):seconds() == 600)
  hold(g, 12, 10, 3)
  g:choose(4)
  hold(g, 12, 10, 56, 1)
  rest(g, 3600)
  assert(g.result == "late" and g:percent() == floor(200 / 6), g:percent())
end

-- the tools that are missing can't be chosen
do
  local g = R.new(plate(0), pictures, { [4] = all[889] })
  assert(g.kind == 4 and not g:choose(3) and g.kind == 4)
  g = R.new(plate(1), pictures, { [4] = all[889] })
  hold(g, 8, 7, 5) -- none at all: time passes
  assert(not g.tool and g.ticks < g.all)
end
print("restore ok")

-- a sprite whose pictures lie there line by line instead of in tiles
do
  local nitro = require("src.rom.nitro")
  local function u16(v) return string.char(v % 256, math.floor(v / 256) % 256) end
  local function u32(v) return u16(v % 65536) .. u16(math.floor(v / 65536)) end
  local function file(tag, body)
    return "XXXX" .. u32(0) .. u32(0) .. u16(16) .. u16(1) .. tag .. u32(#body + 8) .. body
  end
  local lines = {}
  for y = 0, 7 do -- one part of 16 x 8 px with 16 colours: 8 bytes in a line
    lines[#lines + 1] = ("A"):rep(4) .. ("B"):rep(4)
  end
  local px = table.concat(lines)
  local cg = file("RAHC", u16(1) .. u16(2) .. u32(3) .. u32(0) .. u32(1) .. u32(#px) .. u32(24) .. px)
  local cells = u16(1) .. u16(0) .. u32(24) .. u32(0) .. u32(0) .. u32(0) .. u32(0) .. u16(1) .. u16(0) .. u32(0)
  local ce = file("KBEC", cells .. u16(0x4000) .. u16(0) .. u16(0))
  local out = nitro.intoTiles(cg, ce)
  assert(#out == #cg and out:sub(-64) == ("A"):rep(32) .. ("B"):rep(32), "one tile after the other")
end
