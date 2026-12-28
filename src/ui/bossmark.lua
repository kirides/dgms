-- The banner that says a boss waits in an area of the travel gate: area.boss, set by a mod (src/mods/rematch.lua). All
-- pages of the gate draw it over their picture of the area. x, y, w, h in px of the view.
local App = require("src.app")
local Layout = require("src.ui.layout")
local T = require("src.lang").text
local unpack = unpack or table.unpack -- Lua 5.4 in the browser
local U = require("data.ui.gate").boss
local M = {}

function M.draw(x, y, w, h)
  local lg, cut, fonts = love.graphics, h * U.cut, App.fonts
  local edge = math.max(1, h * U.edge)
  local function band(grow, colour)
    lg.setColor(colour)
    local l, r, t, b = x - grow, x + w + grow, y - grow, y + h + grow
    lg.polygon("fill", l + cut, t, r, t, r - cut, b, l, b)
  end
  band(edge, U.rim)
  band(0, U.back)
  lg.setColor(U.shine)
  lg.polygon("fill", x + cut, y, x + w, y, x + w - cut / 2, y + h / 2, x + cut / 2, y + h / 2)
  local list = { fonts.big, fonts.talk, fonts.normal, fonts.small, fonts.tiny }
  while #list > 1 and list[1]:getHeight() > h * U.letters do
    table.remove(list, 1)
  end
  local text, f = Layout.fit(T("gate.boss"), w - 2 * cut, unpack(list))
  local tx, ty = math.floor(x + (w - f:getWidth(text)) / 2), Layout.middle(y, h, f)
  lg.setFont(f)
  lg.setColor(U.shadow)
  lg.print(text, tx + 1, ty + 1)
  lg.setColor(U.words)
  lg.print(text, tx, ty)
end

return M
