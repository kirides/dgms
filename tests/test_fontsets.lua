-- Going from buttons to a finger and back uses the fonts that are there already:  luajit tests/test_fontsets.lua
package.path = "./?.lua;" .. package.path
local made, noted = 0, 0
local function font()
  made = made + 1
  return { setFallbacks = function() end, setFilter = function() end, hasGlyphs = function() return true end }
end
local nothing = function() end
love = {
  graphics = setmetatable(
    { newFont = font, getDPIScale = function() return 1 end, getDimensions = function() return 960, 544 end },
    {
      __index = function() return nothing end,
    }
  ),
  filesystem = { newFileData = function(name) return name end, getInfo = nothing },
}
package.preload["src.memory"] = function()
  return { note = function(bytes) noted = noted + bytes end }
end
local App, View, Fonts, Cache = require("src.app"), require("src.core.view"), require("src.fonts"), require("src.cache")
App.fonts = App.fonts or {}
local Paint = require("src.ui.paint")
View.resize()

-- A picture of the field: a part of it is drawn larger, and one uses letters of its own
local function picture(touch)
  View.setTouch(touch)
  Fonts.refresh()
  local inside
  Fonts.scaled(1.25, function() inside = App.fonts.small end)
  local own = Paint.font(Paint.BOLD, 12)
  for _ = 1, 200 do
    Cache.tick()
  end
  return App.fonts.small, inside, own
end
local a, b, c = picture(false)
local before = made
Fonts.scaled(1.25, function() assert(App.fonts.small == b) end)
assert(made == before, "it is there")
Fonts.scaled(1.25, function() assert(App.fonts.big ~= App.fonts.small and not App.fonts.nothing) end)
assert(made > before and made - before <= 5, "a larger set makes a size when it is used, with its signs")
local d, e, f = picture(true)
assert(a ~= b and a ~= d and b ~= e and c ~= f, "each of its own size")
local first, told = made, noted
assert(told > 0, "src/memory.lua hears of them")
for _ = 1, 20 do
  local a2, b2, c2 = picture(false)
  local d2, e2, f2 = picture(true)
  assert(a2 == a and b2 == b and c2 == c and d2 == d and e2 == e and f2 == f, "the same again")
end
assert(made == first and noted == told, "none is made anew")

-- A window that changes its size does not pile them up: the last two stay
for i = 1, 20 do
  love.graphics.getDimensions = function() return 960 + 10 * i, 544 + 7 * i end
  View.resize()
  picture(false)
end
local n = made
picture(false)
assert(made == n)
love.graphics.getDimensions = function() return 960, 544 end
View.resize()
assert(picture(false) ~= a, "the first ones are gone")
print("font sets ok")
