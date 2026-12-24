-- Pictures of items: size, and rows with and without them: luajit tests/test_icons.lua
package.path = "./?.lua;" .. package.path
love = { graphics = {} }
local I = require("src.ui.icons")
local App = require("src.app")
local Text = require("src.ui.itemtext")
local function near(a, b) return math.abs(a - b) < 0.001 end
assert(near(I.scale(16, 16, 16, 3), 1) and near(I.scale(16, 16, 36, 3), 2), "whole px of the canvas")
assert(near(I.scale(24, 20, 16, 3), 2 / 3) and near(I.scale(32, 32, 16, 1), 0.5), "larger ones fit as well")
App.content =
  { items = { [3] = { id = 3, name = "A", category = "use" }, [4] = { id = 4, name = "B", category = "ring" } } }
local st = { items = { [3] = 2, [4] = 1 } }
local rows = Text.bag(st, App.content)
assert(#rows == 4 and rows[2].icon == nil, "no pictures in this game")
local a = { w = 16, h = 16 }
App.content.itemIcon = function(id) return id == 3 and a or nil end
rows = Text.bag(st, App.content)
assert(rows[2].icon == a and rows[4].icon == nil)
assert(I.itemPicture(3) == a and I.item(nil) == nil and I.good(0) == nil)
print("icon tests passed")
