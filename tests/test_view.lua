-- Sizes of the view and of a small screen in it: luajit tests/test_view.lua
package.path = "./?.lua;" .. package.path
local dpi = 1
love = { graphics = { getDPIScale = function() return dpi end } }
local V = require("src.core.view")
local function near(a, b) return math.abs(a - b) < 0.001 end
local function size(scale, want)
  V.scale = scale
  local w, h = V.screenSize(256, 192, want)
  return w, h
end
assert(near(size(3, 172), 256 * 2 / 3), "two px of the window for each of its own at 1920 x 1080")
assert(near(size(2, 172), 128) and near(size(4, 172), 192) and near(size(1, 172), 256))
-- The scale of the screen is asked for once in each picture, so another screen needs a new start here
local function screen(scale)
  dpi, package.loaded["src.core.view"] = scale, nil
  V = require("src.core.view")
end
screen(1.5)
assert(near(size(2, 172), 256 * 2 / 3))
screen(1)
local s, w, h = V.whole(1920, 1080, 256, 384)
assert(s == 2 and w == 960 and h == 540)
for _, c in ipairs({
  { 1280, 720, 640, 360 },
  { 640, 480, 480, 360 },
  { 720, 720, 480, 480 },
  { 720, 1600, 480, 480 },
  { 2400, 1080, 800, 360 },
  { 1240, 1080, 480, 418 },
}) do
  local w, h = V.usualSize(c[1], c[2])
  assert(w == c[3] and h == c[4], ("%d x %d: %d x %d"):format(c[1], c[2], w, h))
end

-- Maps: never less than the 256 x 192 px of a DS screen, in whole px of the window, at 16:9, 4:3, 1:1 and a window in
-- between
for _, c in ipairs({
  { 1920, 1080, 5 },
  { 1280, 720, 3 },
  { 1255, 906, 4 },
  { 1024, 768, 3 },
  { 640, 480, 2 },
  { 720, 720, 2 },
  { 2560, 1440, 6 },
  { 2400, 1080, 5 },
}) do
  V.w, V.h = V.usualSize(c[1], c[2])
  V.scale = math.min(c[1] / V.w, c[2] / V.h)
  local zoom = V.mapZoom(288, 216)
  assert(
    math.abs(zoom * V.scale - c[3]) < 0.001 and V.w / zoom >= 256 and V.h / zoom >= 192,
    ("%d x %d: %.2f"):format(c[1], c[2], zoom * V.scale)
  )
end

-- A finger needs more room: the view of a phone is less high, that of a tablet or an upright phone as before
V.touch = true
for _, c in ipairs({
  { 2410, 1080, 669, 300 },
  { 1920, 1080, 601, 338 },
  { 1024, 768, 480, 360 },
  { 1080, 2410, 480, 480 },
}) do
  local w, h = V.usualSize(c[1], c[2])
  assert(w == c[3] and h == c[4], ("touch %d x %d: %d x %d"):format(c[1], c[2], w, h))
end

-- A map narrower than the view fills its width, but never shows less than the height asked for
V.w, V.h = V.usualSize(1200, 507)
V.scale = 507 / V.h
assert(near(V.fillZoom(288, 216, 2000), V.mapZoom(288, 216)), "a wide map stays in whole px")
assert(near(V.fillZoom(288, 216, 512) * 512, V.w), "fills the width")
assert(near(V.fillZoom(288, 216, 300), V.h / 216), "not nearer than that")
V.touch = false
-- Party cards at every size: they stay in the space beside the map and are never narrower than they can be read
love.graphics.setColor, love.filesystem = function() end, { getInfo = function() end }
local ok, Hud = pcall(require, "src.ui.hud")
assert(ok, Hud)
for _, room in ipairs({ { 516, 300 }, { 348, 300 }, { 348, 420 }, { 120, 300 }, { 60, 300 } }) do
  for _, want in ipairs({ 0.5, 1, 1.5, 2 }) do
    for n = 1, 3 do
      local scale, across, w = Hud.cards(n, want, room[1], room[2])
      assert(
        scale <= want
          and w >= 78
          and across * (w + 6) * scale <= room[1] + 0.01
          and math.ceil(n / across) * 40 * scale <= room[2] + 0.01,
        ("%d cards at %.2f in %d: %.2f, %d x %d"):format(n, want, room[1], scale, across, w)
      )
    end
  end
end
local scale, across, w = Hud.cards(3, 1, 516, 300)
assert(scale == 1 and across == 3 and w == 118)

-- Straight into the window where a canvas would have the same px, otherwise through a canvas
local W, H, target
local g = love.graphics
g.getDimensions = function() return W, H end
g.newCanvas = function(w, h)
  return { w = w, h = h, setFilter = function() end }
end
g.setCanvas = function(c) target = c end
g.clear, g.origin, g.scale, g.translate, g.draw =
  function() end, function() end, function() end, function() end, function() end
V.sharp, V.wantW, V.wantH = true, nil, nil
for _, c in ipairs({
  { 960, 544, 1, true }, -- PS Vita
  { 1280, 720, 1, true },
  { 1920, 1080, 1, true },
  { 2410, 1080, 1, true }, -- the view is a px narrower
  { 2800, 1840, 1, true },
  { 960, 540, 1, false }, -- 1.5 px of the window for each px
  { 3000, 1000, 1, false }, -- wider than the view: black at the sides
  { 800, 360, 3, false }, -- a phone that counts in larger units than px
}) do
  W, H, dpi = c[1], c[2], c[3]
  V.resize()
  local name = ("%d x %d, %d px a unit"):format(W, H, dpi)
  assert(V.direct == c[4] and (V.canvas == nil) == c[4], name)
  V.begin()
  assert(target == V.canvas, name)
  V.leave()
  assert(target == nil, name)
  V.finish()
end
dpi = 1

-- What prepares canvases does so for the same scenes that are drawn
local Scenes, told = require("src.core.scenes"), {}
local function scene(name, overlay)
  return {
    overlay = overlay,
    prepare = name ~= "plain" and function() told[#told + 1] = "prepare " .. name end or nil,
    draw = function() told[#told + 1] = "draw " .. name end,
  }
end
Scenes.stack = { scene("hidden"), scene("map"), scene("plain", true), scene("box", true) }
Scenes.prepare()
Scenes.draw()
assert(table.concat(told, ", ") == "prepare map, prepare box, draw map, draw plain, draw box")
print("view tests passed")
