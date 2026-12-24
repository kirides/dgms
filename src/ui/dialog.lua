-- The talk box and the choice list. Look and speed come from data/ui/dialog.lua.
-- With who = { at = { x, y, w, h } of the speaker on the view or fixed = place 0 to 5, face = menu sprite } the words
-- stand in the balloon of the game where it has one, else and without `who` in a box of our own.
-- Dialog.say(text, name, who) answers true when confirmed, Dialog.choice(options, before) the 0-based index.
local utf8 = require("utf8")
local View = require("src.core.view")
local Input = require("src.core.input")
local G = require("src.gfx")
local App = require("src.app")
local U = require("data.ui.dialog")
local Settings = require("src.settings")
local Balloon = require("src.ui.balloon")
local Marked = require("src.ui.marked")
local Layout = require("src.ui.layout")

local D = {}
local function rowOf()
  if Input.touchMode then return U.touch.row, U.touch.rows end
  return U.row, U.rows
end -- height of a choice, and how many are seen
D.__index = D

-- The first n characters of a text (n may be a fraction).
local function first(text, n)
  local at = utf8.offset(text, math.floor(n) + 1)
  return at and text:sub(1, at - 1) or text
end

function D.say(text, name, who)
  local plain, marks = Marked.split(text)
  local d = setmetatable({ text = plain, marks = marks, name = name, who = who, shown = 0, page = 1, t = 0 }, D)
  d.length = utf8.len((d:part())) or #(d:part())
  return d
end

function D.choice(options, before)
  return setmetatable({
    options = options,
    cursor = 1,
    top = 0,
    text = before and before.text,
    marks = before and before.marks,
    name = before and before.name,
    who = before and before.who,
    t = 0,
  }, D)
end

-- Px of the view for each px of the balloon: about as many as the settings say, in whole px of the window
local function zoom()
  local d = View.density()
  return math.max(1, math.floor(U.balloon.zoom * d + 0.5)) / d
end

-- Where the balloon stands, in its pixels: X, Y, tail, up. nil: no balloon
function D:balloon()
  if not (self.who and self.text and App.fonts and Balloon.has()) then return nil end
  local z = zoom()
  if View.w < 200 * z then return nil end
  local top = self.who.top and self.who.top / z
  if self.who.fixed then return Balloon.fixed(self.who.fixed, View.w / z, View.h / z, top) end
  local at = {}
  for i = 1, 4 do
    at[i] = math.floor(self.who.at[i] / z)
  end
  return Balloon.place(at[1], at[2], at[3], at[4], View.w / z, View.h / z, top)
end

-- The same as Balloon.room(), in px of the view; nil: no balloon
function D.room() return App.fonts and Balloon.has() and View.w >= 200 * zoom() and Balloon.room() * zoom() or nil end

local function width() return math.min(U.width, View.w - 2 * U.margin) end

-- The text as pages that fit into the box: wrapped before it is cut, so that words do not jump to the next line while
-- they appear.
function D:pages()
  local f, w = App.fonts and App.fonts.talk, width() - 2 * U.pad
  if not f then return { self.text } end -- no window (tests)
  local balloon, classic = self:balloon() ~= nil, not View.sharp
  if balloon then
    f, w = classic and "game" or App.fonts.big, App.content.game.talk.text.w * zoom()
  end
  if self.laid and self.laid.key == f and self.laid.w == w then return self.laid end
  local _, lines, rows
  local out = { key = f, w = w }
  if f == "game" then
    lines, rows = Balloon.wrap(self.text), App.content.game.talk.text.lines
  else
    for _, o in ipairs(balloon and U.balloon.fonts or {}) do
      if not lines or #lines > rows then
        out.font, rows = App.fonts[o[1]], o[2]
        _, lines = out.font:getWrap(self.text, w)
      end
    end
    if not lines then
      _, lines = f:getWrap(self.text, w)
      rows = math.max(1, math.floor((U.height - U.pad) / f:getHeight()))
    end
  end
  local n = 0
  out.before = {} -- letters before each page, for the colours of words
  for i = 1, math.max(1, #lines), rows do
    out[#out + 1] = table.concat(lines, "\n", i, math.min(i + rows - 1, #lines))
    out.before[#out] = n
    n = n + Marked.letters(out[#out])
  end
  self.laid = out
  return out
end

-- The page on show. Before a choice it is the last one, which holds the question.
function D:part()
  local pages = self:pages()
  local i = math.min(self.page or #pages, #pages)
  return pages[i], pages.before and pages.before[i]
end

-- One sixtieth of a second.
function D:tick()
  self.t = self.t + 1
  if self:typing() then self.shown = self.shown + U.speed * Settings.textSpeed end
end

function D:typing() return self.shown ~= nil and self.shown < self.length end

-- The first press shows the whole page, the next one goes on.
local function confirm(self)
  if self:typing() then
    self.shown = self.length
    return nil
  end
  if self.page < #self:pages() then
    self.page, self.shown = self.page + 1, 0
    self.length = utf8.len((self:part())) or #self:part()
    return nil
  end
  return true
end

function D:pressed(a)
  if not self.options then return (a == "primary" or a == "secondary") and confirm(self) or nil end
  local n = #self.options
  if a == "up" then
    self.cursor = (self.cursor - 2) % n + 1
  elseif a == "down" then
    self.cursor = self.cursor % n + 1
  elseif a == "primary" then
    return self.cursor - 1
  end
  local _, rows = rowOf()
  self.top = Layout.clamp(self.top, self.cursor - rows, self.cursor - 1)
end

local function box()
  local w = width()
  return (View.w - w) / 2, View.h - U.height - U.margin, w, U.height
end

function D:list()
  local x, y, w = box()
  local f, cw = App.fonts.talk, U.choiceWidth
  for _, o in ipairs(self.options) do
    cw = math.max(cw, f:getWidth(o) + 28)
  end
  local row, rows = rowOf()
  local h = math.min(rows, #self.options) * row + 8
  local X, Y, tail = self:balloon()
  if X then -- beside the balloon, where there is more room
    local z, t = zoom(), App.content.game.talk.balloon
    local left, right = (X + 8) * z, (X + 8 + t.w) * z
    if math.max(left, View.w - right) < cw + 8 then -- too narrow: over or under it, away from the one who speaks
      local lx = tail and tail < View.w / z / 2 and math.min(right, View.w - 4) - cw or math.max(4, left)
      local top, bottom = (Y - 2) * z, (Y + 8 + t.h) * z
      if top >= View.h - bottom then return lx, math.max(4, top - h - 4), cw, h end
      return lx, math.min(View.h - h - 4, bottom + 4), cw, h
    end
    local lx = View.w - right >= left and right + 4 or left - cw - 4
    return lx, Layout.clamp((Y + 8 + t.h / 2) * z - h / 2, 4, View.h - h - 4), cw, h
  end
  return x + w - cw, y - h - 4, cw, h
end

function D:pointer(px, py)
  if not self.options then return confirm(self) end
  local x, y, w = self:list()
  local high, rows = rowOf()
  local row = math.floor((py - y - 4) / high) + 1
  if px < x or px >= x + w or row < 1 or row > rows then return nil end
  if self.options[self.top + row] then return self.top + row - 1 end
end

local function arrow(x, y, up)
  local d = up and -4 or 4
  love.graphics.setColor(U.nameColor)
  love.graphics.polygon("fill", x - 5, y, x + 5, y, x, y + d * 1.5)
end

function D:drawBalloon(X, Y, tail, up)
  local lg, z, t = love.graphics, zoom(), App.content.game.talk
  local named, text, before = self.name and self.name ~= "", self:part()
  if self:typing() then text = first(text, self.shown) end
  lg.push()
  lg.scale(z)
  local k = View.sharp and math.floor(z * View.density() + 0.5) or 1
  Balloon.frame(X, Y, tail, up, self.who.face, named, k)
  if not View.sharp then
    if named then Balloon.name(self.name, X, Y) end
    local lines = {}
    for l in (text .. "\n"):gmatch("(.-)\n") do
      lines[#lines + 1] = l
    end
    Balloon.lines(lines, X, Y, self.marks, before)
  end
  if self.shown and not self:typing() then Balloon.next(X + t.next.x, Y + t.next.y, self.t, k) end
  lg.pop()
  if View.sharp then
    local f = self:pages().font
    if named then
      local n = App.fonts[U.balloon.nameFont]
      G.text(self.name, (X + t.name.x) * z, (Y + t.name.y + 8) * z - n:getHeight() / 2, Balloon.look().name, n)
    end
    local colours = {}
    for i, m in ipairs(Balloon.look().marks) do
      colours[i] = m.sharp
    end
    lg.setFont(f)
    lg.setColor(self.marks and { 1, 1, 1 } or Balloon.look().ink)
    lg.print(
      Marked.print(text, self.marks, before, Balloon.look().ink, colours),
      (X + t.text.x) * z + t.sharp.right,
      (Y + t.text.y) * z
    )
  end
end

function D:draw()
  local x, y, w, h = box()
  local f = App.fonts.talk
  local X, Y, tail, up = self:balloon()
  if X then
    self:drawBalloon(X, Y, tail, up)
  elseif self.text then
    G.panel(x, y, w, h, 0.94)
    if self.name then
      G.panel(x + 10, y - 14, f:getWidth(self.name) + 16, 22, 0.97)
      G.text(self.name, x + 18, y - 11, U.nameColor, f)
    end
    local text, before = self:part()
    if self:typing() then text = first(text, self.shown) end
    G.text(Marked.print(text, self.marks, before, { 1, 1, 1 }, U.marks), x + U.pad, y + U.pad, nil, f)
    if self.shown and not self:typing() then arrow(x + w - 16, y + h - 14 + math.floor(self.t / 16) % 2 * 2) end
  end
  if self.options then
    local lx, ly, lw, lh = self:list()
    G.panel(lx, ly, lw, lh, 0.97)
    local high, rows = rowOf()
    for row = 1, math.min(rows, #self.options) do
      local i = self.top + row
      if i == self.cursor then
        local look = require("src.ui.theme").look()
        if look then
          look.chosen(lx + 4, ly + 4 + (row - 1) * high, lw - 8, high)
        else
          love.graphics.setColor(U.cursorColor)
          love.graphics.rectangle("fill", lx + 4, ly + 4 + (row - 1) * high, lw - 8, high, 4, 4)
        end
      end
      G.text(self.options[i], lx + 12, ly + 5 + (row - 1) * high + (high - U.row) / 2, nil, f)
    end
    if self.top > 0 then arrow(lx + lw - 12, ly + 12, true) end
    if self.top + rows < #self.options then arrow(lx + lw - 12, ly + lh - 12) end
  end
end

return D
