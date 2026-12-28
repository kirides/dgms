-- A question with "Yes" and "No" in the middle of the view, "No" chosen at first, as in World DS, Dawn and Dusk.
-- pressed and pointer return true or false once it is answered, "move" when the other answer is chosen, else nil.
local App = require("src.app")
local View = require("src.core.view")
local Layout = require("src.ui.layout")
local Skin = require("src.ui.skin")
local T = require("src.lang").text
local U = require("data.ui.question")

local M = {}
M.__index = M

function M.new(text) return setmetatable({ text = text, cursor = 2, buttons = {} }, M) end

function M:pressed(a, isRepeat)
  if isRepeat then return end
  if a == "left" or a == "right" or a == "up" or a == "down" then
    self.cursor = 3 - self.cursor
    return "move"
  elseif a == "primary" or a == "finish" then
    return self.cursor == 1
  elseif a == "secondary" or a == "delete" then
    return false
  end
end

function M:pointer(x, y)
  for i, r in ipairs(self.buttons) do
    if Layout.holds(r, x, y) then return i == 1 end
  end
end

function M:draw()
  local lg, W, H = love.graphics, View.w, View.h
  local w, h = math.min(U.w, W - 2 * U.margin), U.h
  local x, y = math.floor((W - w) / 2), math.floor((H - h) / 2)
  lg.setColor(0, 0, 0, U.shade)
  lg.rectangle("fill", 0, 0, W, H)
  Skin.card("blue", x, y, w, h)
  lg.setFont(App.fonts.normal)
  lg.setColor(1, 1, 1)
  lg.printf(self.text, x + U.margin, y + U.margin + 2, w - 2 * U.margin, "center")
  local wide = math.floor((w - 3 * U.margin) / 2)
  for i, answer in ipairs({ "yes", "no" }) do
    local r = { x + U.margin + (i - 1) * (wide + U.margin), y + h - U.button - 10, wide, U.button }
    self.buttons[i] = r
    Skin.button(T(answer), r[1], r[2], r[3], i == self.cursor)
  end
end

return M
