-- The themes of the UI: complete, each with a look, and a choice that takes back what the one before changed: luajit tests/test_themes.lua
package.path = "./?.lua;" .. package.path
require("tests.utf8stub")
love = love or { graphics = {}, math = { random = math.random }, filesystem = {}, timer = {} }
local Theme, Settings = require("src.ui.theme"), require("src.settings")
local Pieces, Skin = require("src.ui.battle.pieces"), require("data.ui.skin")

-- The names a theme changes exist in data/ui/skin.lua
local function known(changes, of, where)
  for k, v in pairs(changes) do
    assert(of[k] ~= nil or k == "grid", where .. "." .. k .. " is not in data/ui/skin.lua")
    if type(v) == "table" and v[1] == nil then known(v, of[k], where .. "." .. k) end
  end
end
local PARTS = { "background", "header", "footer", "card", "tab", "button", "chosen", "panel", "popup" }
for _, entry in ipairs(Theme.list) do
  local id = entry[1]
  Settings.theme = id
  local theme, look = Theme.get(), Theme.look()
  if id == "classic" then assert(theme == nil and look == nil)
  else
    known(theme.skin, Skin, id)
    for _, name in ipairs(PARTS) do assert(type(look[name]) == "function", id .. " draws no " .. name) end
    assert(look.main or look.sign and look.hint, id .. " has neither a main page nor its signs")
    assert(look.HP and type(theme.parts) == "table" and require(theme.balloon).body)
    for name in pairs(look.battle) do assert(Pieces[name], id .. ": the battle has no piece " .. name) end
  end
end

-- Every command of the wheel is where it is drawn, and the middle is the main one
for _, id in ipairs({ "cyber", "stranger" }) do
  Settings.theme = id
  local wheel, U = Theme.look().battle.wheel, require("data.ui.battle").wheel
  for _, b in ipairs(U.buttons) do
    local a = math.rad(b.angle)
    local far = id == "stranger" and 45 or b.angle % 180 == 0 and U.reach[1] or U.reach[2]
    assert(wheel.at(U.buttons, math.cos(a) * far, math.sin(a) * far) == b, id .. ": " .. b.id)
  end
  assert(wheel.at(U.buttons, 3, -4) == U.center and wheel.at(U.buttons, 130, 0) == nil)
end
local few = {}                                            -- a game without "guard": nothing is there
for _, b in ipairs(require("data.ui.battle").wheel.buttons) do if b.id ~= "guard" then few[#few + 1] = b end end
assert(require("src.ui.look.stranger").battle.wheel.at(few, 0, -45) == nil)

-- Colours of one theme do not stay in the next
local colours = { a = { 1, 0, 0 }, deep = { b = { 0, 1, 0 }, c = 3 } }
Theme.apply(colours, { deep = { b = { 9, 9, 9 } } }); assert(colours.deep.b[1] == 9 and colours.deep.c == 3)
Theme.apply(colours, { a = { 5, 5, 5 } }); assert(colours.deep.b[1] == 0 and colours.a[1] == 5)
Theme.apply(colours); assert(colours.a[1] == 1)

local Paint = require("src.ui.paint")
assert(Paint.upper("Ausrüstung é") == "AUSRÜSTUNG É")
Settings.theme = "classic"
print("theme tests passed")
