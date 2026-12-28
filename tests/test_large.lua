-- A large sprite, kept in pieces, is drawn like one whose pictures lie below each other (src/gfx.lua):
--   luajit tests/test_large.lua
package.path = "./?.lua;" .. package.path
local shown, draws = nil, 0
local function nothing() end
love = {
  image = { newImageData = function(w, h, _, rgba) return { w = w, h = h, rgba = rgba, release = nothing } end },
  graphics = setmetatable({
    transformPoint = function(x, y) return x * 2 + 5, y * 2 + 5 end,
    newQuad = function(x, y, w, h) return { x = x, y = y, w = w, h = h } end,
    draw = function(im, q, ...)
      local x, y, _, sx, sy = ...
      if type(q) == "number" then
        q, x, y, sx, sy = { x = 0, y = 0, w = im.w, h = im.h }, q, x, select(3, ...)
        draws = draws + 1
      end
      x, y = math.floor(x + 0.25), math.floor(y + 0.25) -- pieces lie a very little beside it
      for v = 0, q.h - 1 do
        for u = 0, q.w - 1 do
          local at = 4 * ((q.y + v) * im.w + q.x + u)
          local px = im.rgba:sub(at + 1, at + 4)
          if px:byte(4) > 0 then
            shown[(sy < 0 and y - 1 - v or y + v) .. "," .. (sx < 0 and x - 1 - u or x + u)] = px
          end
        end
      end
    end,
  }, { __index = function() return nothing end }),
}
local G = require("src.gfx")
function G.compact(data)
  data.setFilter = nothing
  return data
end
local Sprites = require("src.rom.fieldsprites")

local function px(n) return string.char(n, 0, 0, 255) end
local large = { w = 5, h = 4, count = 3, anims = { [0] = {} }, pieces = {}, cells = {} }
large.pieces[3] = px(1) .. px(2) .. px(3) .. px(4) .. "\0\0\0\0" .. px(6) .. px(7) .. px(8) .. px(9)
large.pieces[2] = px(10) .. px(11)
large.cells[0] = { 3, 2, 0, 1, 2, 0 }
large.cells[1] = false
large.cells[2] = { 3, 2, 0, 0, 0, 1, 3, 2, 0, 1, 1, 3, 3, 1, 2, 2, 3, 2, 2, 1, 0, 1, 0, 0 } -- they cover each other
for i = 0, 5 do
  large.anims[0][i + 1] = { ax = 2, ay = 3, bw = 5, bh = 4, flip = i > 2, frame = i % 3, ticks = 1 }
end
local whole = { w = 5, h = 4, count = 3, anims = large.anims, rgba = Sprites.sheet(large) }
assert(#whole.rgba == 5 * 4 * 3 * 4)
local function drawn(sp, tick, image, alpha)
  shown = {}
  G.fieldSprite(sp, 0, tick, 20, 30, alpha or 1, image)
  local out = {}
  for at, c in pairs(shown) do
    out[#out + 1] = at .. "=" .. c:byte(1)
  end
  table.sort(out)
  return table.concat(out, " ")
end
for tick = 0, 5 do
  assert(drawn(large, tick) == drawn(whole, tick), "tick " .. tick)
  assert(
    drawn(large, tick, 2) == drawn(whole, tick, 2) and drawn(large, tick, 9) == drawn(whole, tick, 9),
    "a given picture"
  )
  draws = 0
  assert(drawn(large, tick, nil, 0.5) == drawn(whole, tick) and draws == 1, "half seen: nothing twice")
end
assert(drawn(large, 0) == "29,19=1 29,20=2 29,21=3 30,19=4 30,21=6", "in its place")
local tall = { w = 5, h = 4, count = 1100, anims = large.anims, rgba = whole.rgba .. ("\0"):rep(5 * 4 * 4 * 1097) } -- from an older cache
assert(drawn(tall, 3) == drawn(whole, 3), "too tall for one image")
assert(Sprites.height(large, large.anims[0][1]) == Sprites.height(whole, whole.anims[0][1]))
print("ok")
