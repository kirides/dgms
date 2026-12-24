-- The window for scenes of the upper screen, without a ROM: luajit tests/test_upperscene.lua
package.path = "./?.lua;" .. package.path
require("tests.utf8stub")
love = love or { graphics = {}, math = { random = math.random }, filesystem = {}, timer = {} }
local View = require("src.core.view")
View.density = function() return 2 end
local U = require("data.ui.field").upper
local Window = require("src.ui.upperscene")

local w, scene = Window.new(), { field = {} }
w:tick(nil)
assert(w.shown == 0 and not w.scene, "nothing without a scene")
for _ = 1, U.come do
  w:tick(scene)
end
assert(w.shown > 0.999 and w.scene == scene)
w.shown = 1

-- In the middle at the top, in whole px of the window, with room below for the words
for _, size in ipairs({ { 480, 360 }, { 640, 360 }, { 860, 360 } }) do
  View.w, View.h = size[1], size[2]
  local x, y, W, H, k = w:rect()
  assert(math.abs(x + W / 2 - View.w / 2) <= 0.5 and y == U.top and x >= 0)
  assert(k * 2 == math.floor(k * 2) and W == U.w * k and H == U.h * k)
  assert(y + H <= View.h - U.below + U.top, "the words keep their place")
end

-- A picture beside the player stands at the left
scene.beside = true
assert(w:rect() == U.side)
scene.beside = nil

-- Over: it goes up and away with the last picture in it
local last = select(2, w:rect())
for _ = 1, U.go - 1 do
  w:tick(nil)
  local y = select(2, w:rect())
  assert(y <= last and w.scene == scene)
  last = y
end
w:tick(nil)
w:tick(nil)
assert(w.shown == 0 and not w.scene)
assert(select(2, w:rect()) + select(4, w:rect()) < 0, "all of it is above the edge")

-- What plays in the window has a view of its own, in the middle of its picture
local Layers = require("src.ui.layers")
Layers.prepare = function(map) return map end
local other = require("src.scenes.field").scene({}, { layers = {}, w = 512, h = 384 }, {})
other.pane = U
local cx, cy, zoom = other:camera()
assert(cx == 128 and cy <= 96 and cy >= 0 and zoom == 1)
print("ok")
