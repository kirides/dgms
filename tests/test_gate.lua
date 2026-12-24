-- The travel gate (src/ui/gate.lua): keys, touch, going round, going back, and that everything stays on the screen in
-- every shape of window. luajit tests/test_gate.lua
package.path = "./?.lua;" .. package.path
require("tests.utf8stub")
local View = require("src.core.view")
local U = require("data.ui.gate")
View.density = function() return View.scale end
require("src.app").content = { game = {} }
local Gate = require("src.ui.gate")

local function open(n)
  local areas = {}
  for i = 1, n do
    areas[i] = { k = i - 1, name = "Area " .. i }
  end
  local g = Gate.new(areas)
  assert(g:pressed("primary") == nil, "nothing happens while it comes in")
  for _ = 1, U.slide.from / U.slide.step do
    g:tick()
  end
  return g
end

local g = open(3)
assert(g.cursor == 1 and g:pressed("left") == nil and g.cursor == 3, "round to the last")
g:pressed("right")
g:pressed("tab_next")
assert(g.cursor == 2 and g:pressed("primary") == 1, "the second area")
g:pressed("tab_prev")
assert(g:pressed("primary") == 0 and g:pressed("secondary") == 3, "back is behind the last one")
g = open(1)
g:pressed("right")
assert(g.cursor == 1 and g:pressed("primary") == 0)

-- Taps, in windows of 16:9, 4:3, 1:1, the owner's window and a long phone
for _, size in ipairs({ { 1280, 720 }, { 640, 480 }, { 720, 720 }, { 1255, 906 }, { 2400, 1080 }, { 1920, 1080 } }) do
  local W, H = size[1], size[2]
  View.w, View.h = View.usualSize(W, H)
  View.scale = math.min(W / View.w, H / View.h)
  local z = View.mapZoom(U.need[1], U.need[2])
  local h = View.h / z
  assert(math.abs(z * View.scale - math.floor(z * View.scale + 0.5)) < 0.02, "whole px")
  assert(U.dots.y + U.dots.size - U.group.y + U.bar.h + U.bar.below <= h, "room for everything: " .. W .. "x" .. H)
  local mx = View.w / 2
  local my
  for y = 0, View.h, 2 do -- the picture is somewhere in the middle
    g = open(3)
    if g:pointer(mx, y) == 0 then my = my or y end
  end
  assert(my, "a tap on the picture goes there")
  g = open(3)
  assert(g:pointer(4, View.h - 4) == 3, "the sign goes back")
  assert(g:pointer(mx - 70 * z, my + 50 * z) == nil and g.cursor == 3, "left arrow")
  g:pointer(mx + 70 * z, my + 50 * z)
  assert(g.cursor == 1, "right arrow")
  assert(g:pointer(mx, View.h - 10 * z) == nil, "the words do nothing")
end

-- The page of Cyber Sleuth: up is the next one, a tap on a dot chooses it, one on the chosen dot, the disc or the
-- picture goes there
require("src.settings").theme = "cyber"
local A = require("data.themes.cyber").area
for _, size in ipairs({ { 1280, 720 }, { 640, 480 }, { 720, 720 }, { 2400, 1080 } }) do
  View.w, View.h = View.usualSize(size[1], size[2])
  View.scale = math.min(size[1] / View.w, size[2] / View.h)
  local x, y = View.w * A.at[1], View.h * A.at[2]
  g = open(5)
  assert(g:pressed("up") == nil and g.cursor == 2 and g:pressed("down") == nil and g.cursor == 1)
  assert(
    g:pointer(x + 30, y) == 0
      and open(5):pointer(x, y + A.first + A.disc) == 0
      and open(5):pointer(View.w * 0.64, View.h * 0.7) == 0,
    "goes there"
  )
  assert(g:pointer(x + 30, y - A.first - A.step) == nil and g.cursor == 3, "two further on")
  assert(g:pointer(x, y + A.first + 2 * A.disc + 18) == nil and g.cursor == 2, "the one before")
  assert(g:pointer(4, View.h - 4) == 5, "back")
end
require("src.settings").theme = "classic"
print("gate tests passed")
