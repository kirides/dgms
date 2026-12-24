-- Icons cut out of the sprites of the menus, without a ROM: luajit tests/test_romicons.lua
package.path = "./?.lua;" .. package.path
local R = require("src.rom.icons")
local O, A, B = "\0\0\0\0", "\1\1\1\255", "\2\2\2\255"
local p = R.crop(3, 3, O .. O .. O .. O .. A .. B .. O .. O .. O)
assert(p.w == 2 and p.h == 1 and p.rgba == A .. B and p.x == 1 and p.y == 1, "only what is seen")
assert(R.crop(1, 1, O) == nil and R.crop(1, 1, A).rgba == A)
assert(R.crop(3, 1, O .. A .. O, true).w == 3, "or all of it")

local function anims(...)
  local t = {}
  for i, f in ipairs({ ... }) do
    t[i - 1] = { { frame = f, ticks = 1, ax = 0, ay = 0, flip = i == 3 } }
  end
  return t
end
local sprites = {
  [7] = { w = 2, h = 1, count = 2, rgba = A .. O .. A .. B, anims = anims(0, 1, 1) },
  [8] = { w = 2, h = 1, count = 1, rgba = O .. O, anims = anims(0) },
}
assert(R.frame(sprites[7], 2).rgba == B .. A, "mirrored")
local content = {
  menuSprite = function(n) return sprites[n] or error("no such sprite") end,
  fieldSprite = function(n) return sprites[n] end,
  items = { [0] = { category = "use" }, { category = "ring" }, { category = "key" } },
  farm = {
    goods = { [3] = { levels = { { sprites = { 7 } }, { sprites = {} } } } },
    trainings = { [0] = {}, { icon = 8 } },
  },
}
R.add(content, { items = { use = { 7, 0 }, ring = { 7, 1 }, key = 99 }, trainings = 7, elements = {}, race = 7 })
assert(
  content.itemIcon(0).w == 1 and content.itemIcon(1).w == 2 and content.itemIcon(0) == content.itemIcon(0),
  "one table for one picture"
)
assert(content.itemIcon(2) == nil and content.itemIcon(5) == nil, "missing ones are nil")
assert(
  content.goodIcon(3, 1).w == 1
    and content.goodIcon(3, 9) == content.goodIcon(3, 1)
    and content.goodIcon(3, 2) == nil
    and content.goodIcon(4, 1) == nil
)
assert(
  content.trainingIcon(0).w == 1
    and content.trainingIcon(1) == nil
    and content.elementIcon(1) == nil
    and content.raceIcon(nil) == nil
)
assert(content.categoryIcon("ring") == content.itemIcon(1))
print("icons from sprites passed")
