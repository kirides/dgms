-- A long text to scroll through, like the notes of a version (src/ui/history.lua). It stays light on slow devices: line
-- breaks are worked out a paragraph for each picture once the box is full, and only the lines in the box are drawn.
--   Notes.new(text)   n:draw(x, y, w, h)   n:scroll(px)
-- In the text "## " begins a heading, "- " a point of a list, all else is a paragraph.
local App = require("src.app")
local View = require("src.core.view")
local Layout = require("src.ui.layout")
local Measure = require("src.core.measure")
local D = require("src.ui.launch")
local C, color = D.C, D.color
local lg = love.graphics

local N = {}
N.__index = N
local INDENT, GAP, SPACE, BAR = 10, 3, 8, 9 -- before a point, below a paragraph, above a heading, room for the bar
local TINTS = { head = C.orange, dot = C.text, text = C.mute }

function N.new(text) return setmetatable({ text = text, pos = 0 }, N) end

-- Begins anew: another font or width
function N:begin(font, w)
  self.font, self.w, self.lines, self.high = font, w, {}, 0
  self.next = self.text:gmatch("[^\r\n]+")
end

-- Lays out the next paragraph
function N:more()
  local text = self.next()
  if not text then
    self.next = nil
    return
  end
  local kind, words = "head", text:match("^## (.*)")
  if not words then
    words = text:match("^%- (.*)")
    kind = words and "dot" or "text"
  end
  words = words or text
  local font, lines = self.font, self.lines
  local x, row = kind == "dot" and INDENT or 0, font:getHeight()
  if kind == "head" and #lines > 0 then self.high = self.high + SPACE end
  local _, parts = (Measure.wrap or font.getWrap)(font, words, self.w - x)
  for i, part in ipairs(parts) do
    lines[#lines + 1] = { text = part, x = x, y = self.high, tint = TINTS[kind], dot = kind == "dot" and i == 1 }
    self.high = self.high + row
  end
  self.high = self.high + GAP
end

function N:scroll(px) self.pos = self.pos + px end

function N:draw(x, y, w, h)
  local font = App.fonts.small
  if self.font ~= font or self.w ~= w - BAR then self:begin(font, w - BAR) end
  if self.next then self:more() end
  while self.next and self.high < self.pos + h do
    self:more()
  end
  self.pos = Layout.clamp(self.pos, 0, math.max(0, self.high - h))
  local k, row, lines = View.zoom(), font:getHeight(), self.lines
  local up = math.floor(self.pos * k + 0.5) / k -- whole px of the screen, or the letters blur
  View.scissor(x, y, w, h)
  lg.setFont(font)
  -- the first line in the box
  local low, high = 1, #lines
  while low < high do
    local mid = math.floor((low + high) / 2)
    if lines[mid].y + row <= up then
      low = mid + 1
    else
      high = mid
    end
  end
  for i = low, #lines do
    local l = lines[i]
    if l.y >= up + h then break end
    if l.dot then
      color(C.cyan)
      lg.rectangle("fill", x + 2, y + l.y - up + math.floor(row / 2) - 1, 3, 3)
    end
    color(l.tint)
    lg.print(l.text, x + l.x, y + l.y - up)
  end
  View.scissor()
  if self.high > h then
    color(C.cyan, 0.6)
    lg.rectangle("fill", x + w - 3, y + h * self.pos / self.high, 3, h * h / self.high, 1, 1)
  end
end

return N
