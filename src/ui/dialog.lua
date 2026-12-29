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
local Strip = require("src.ui.strip")
local Parts = require("src.ui.parts")
local Layout = require("src.ui.layout")
local Typed = require("src.typed")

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

-- Typed names have letters that only a font of the game has
local function fitting(text)
  local own = not View.sharp and App.fonts and App.fonts.talk:hasGlyphs("\239\188\161")
  return own and text or Typed.plain(text)
end

function D.say(text, name, who)
  local plain, marks = Marked.split(text)
  local d = setmetatable({ text = plain, marks = marks, name = name, who = who, shown = 0, page = 1, t = 0 }, D)
  d.length = utf8.len((d:part())) or #(d:part())
  return d
end

function D.choice(options, before)
  for i, o in ipairs(options) do
    options[i] = fitting(o)
  end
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
  if not (self.who and not self.who.strip and self.text and App.fonts and Balloon.has()) then return nil end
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

-- The font of our own letters in a balloon or on a strip that has room for `high` px of them. It does not depend on the
-- text, so that the letters keep their size from one page to the next.
function D.letters(high)
  local font
  for _, name in ipairs(U.balloon.fonts) do
    font = App.fonts[name]
    if U.balloon.lines * font:getHeight() <= high then break end
  end
  return font
end

-- A text in lines of at most w px. Where a line of it is too long, the rest begins the next one, unless a sentence ends
-- there: no word stands alone in the middle of a text whose lines were made for other letters.
function D.flow(font, text, w)
  local out, rest = {}, nil
  for line in (text .. "\n"):gmatch("(.-)\n") do
    if rest and line:find("%S") then
      line = rest .. (rest:find("%w%-$") and "" or " ") .. line:gsub("^%s+", "")
    elseif rest then
      out[#out + 1] = rest
    end
    rest = nil
    local parts = select(2, font:getWrap(line, w))
    for i = 1, #parts - 1 do
      out[#out + 1] = parts[i]
    end
    local last = parts[#parts] or ""
    if #parts > 1 and not last:find("[%.!%?:]%s*$") and not last:find("\226\128\166%s*$") then
      rest = last:gsub("%s+$", "")
    else
      out[#out + 1] = last
    end
  end
  out[#out + 1] = rest
  return out
end

-- The text as pages that fit into the box: wrapped before it is cut, so that words do not jump to the next line while
-- they appear.
function D:pages()
  local f, w = App.fonts and App.fonts.talk, width() - 2 * U.pad
  if not f then return { self.text } end -- no window (tests)
  local balloon, classic = self:balloon() ~= nil, not View.sharp
  if balloon then
    local t, b = App.content.game.talk, Balloon.look().body
    f = classic and "game" or D.letters((b.y + b.h - t.text.y - 4) * zoom())
    w = (classic and t.text.w or t.sharp.w) * zoom()
  end
  local strip = not balloon and Strip.has()
  if strip then
    local _, _, _, _, text = Strip.box(self.who and self.who.strip)
    f, w = D.letters((text[4] + 3) * Strip.zoom()), text[3] * Strip.zoom()
  end
  local said = f == "game" and self.text or fitting(self.text)
  if self.laid and self.laid.key == f and self.laid.w == w then return self.laid end
  local lines, rows
  local out = { key = f, w = w, font = f }
  if f == "game" then
    lines, rows = Balloon.wrap(self.text), App.content.game.talk.text.lines
  else
    lines = balloon and D.flow(f, said, w) or select(2, f:getWrap(said, w))
    rows = (balloon or strip) and U.balloon.lines or math.max(1, math.floor((U.height - U.pad) / f:getHeight()))
  end
  local n = 0
  out.before = {} -- letters before each page, for the colours of words
  local most -- so wide the last line of a full page may be, to end before the arrow; else it goes to the next page
  if balloon and f ~= "game" then
    local t = App.content.game.talk
    most = (t.next.x - t.text.x) * zoom() - t.sharp.right - 2
  end
  local i = 1
  repeat
    local last = math.min(i + rows - 1, #lines)
    if most and last == i + rows - 1 and f:getWidth(lines[last]) > most then last = last - 1 end
    if rows > 2 and last == #lines - 1 and last > i then last = last - 1 end -- no page with a single line at the end
    out[#out + 1] = table.concat(lines, "\n", i, last)
    out.before[#out] = n
    n = n + Marked.letters(out[#out])
    i = last + 1
  until i > #lines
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
  if Strip.has() then rows = #self:boxes() end
  self.top = Layout.clamp(self.top, self.cursor - rows, self.cursor - 1)
end

local function box()
  local w = width()
  return (View.w - w) / 2, View.h - U.height - U.margin, w, U.height
end

-- The options over the whole width of the strip, one box for each, as the original has them where the talk stands on a
-- strip: { x, y, w, h, option }. They fill the room above or below the question; font: of all of them.
local GAP = U.strip.gap
function D:boxes()
  local x, y, wide, sh = Strip.box(self.text and self.who and self.who.strip)
  local z, from, to = Strip.zoom(), 6, View.h - 6
  if self.text then
    if y + sh * z / 2 < View.h / 2 then
      from = y + sh * z + 4
    else
      to = y - 4
    end
  end
  local lines, font, least = 1, nil, nil
  for _, o in ipairs(self.options) do
    lines = math.max(lines, select(2, o:gsub("\n", "")) + 1)
  end
  -- the largest one with which all of them can be seen, else a middle one
  for _, name in ipairs({ "big", "talk", "normal", "talk" }) do
    font = App.fonts[name]
    least = math.max(U.strip.least, lines * font:getHeight() + 14)
    local fits = (least + GAP) * #self.options - GAP <= to - from
    for _, o in ipairs(self.options) do
      fits = fits and font:getWidth(o) <= wide * z - 24
    end
    if fits then break end
  end
  local n = Layout.clamp(math.floor((to - from + GAP) / (least + GAP)), 1, #self.options)
  local high = math.min(math.max(least, (lines > 1 and 45 or 31) * z), (to - from + GAP) / n - GAP)
  local out = { font = font, tall = lines > 1 }
  local top = from + (to - from - n * (high + GAP) + GAP) / 2
  for row = 1, n do
    out[row] = { x, math.floor(top + (row - 1) * (high + GAP)), wide * z, math.floor(high), self.top + row }
  end
  return out
end

function D:list()
  local x, y, w, high = box()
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
  if y - h - 4 < 0 then return x + w - cw, y + high + 4, cw, h end
  return x + w - cw, y - h - 4, cw, h
end

function D:pointer(px, py)
  if not self.options then return confirm(self) end
  if Strip.has() then
    for _, b in ipairs(self:boxes()) do
      if Layout.holds(b, px, py) and self.options[b[5]] then return b[5] - 1 end
    end
    return
  end
  local x, y, w = self:list()
  local high, rows = rowOf()
  local row = math.floor((py - y - 4) / high) + 1
  if px < x or px >= x + w or row < 1 or row > rows then return nil end
  if self.options[self.top + row] then return self.top + row - 1 end
end

local function arrow(x, y, up, colour)
  local d = up and -4 or 4
  love.graphics.setColor(colour or U.nameColor)
  love.graphics.polygon("fill", x - 5, y, x + 5, y, x, y + d * 1.5)
end

local function sharpness(z) return View.sharp and math.floor(z * View.density() + 0.5) or 1 end

-- Makes one of the pictures a balloon needs, before somebody speaks. true: there is nothing left to do
function D.warm()
  if not (App.fonts and Balloon.has()) then return true end
  return Balloon.warm(sharpness(zoom()))
end

function D:drawBalloon(X, Y, tail, up)
  local lg, z, t = love.graphics, zoom(), App.content.game.talk
  local named, text, before = self.name and self.name ~= "", self:part()
  if self:typing() then text = first(text, self.shown) end
  lg.push()
  lg.scale(z)
  local k = sharpness(z)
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
      G.text(fitting(self.name), (X + t.name.x) * z, (Y + t.name.y + 8) * z - n:getHeight() / 2, Balloon.look().name, n)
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

function D:drawStrip()
  local kind = self.who and self.who.strip
  local x, y, _, _, box = Strip.box(kind)
  local z = Strip.zoom()
  Strip.draw(kind, fitting(self.name), self.who and self.who.face)
  local pages, text, before = self:pages(), self:part()
  if self:typing() then text = first(text, self.shown) end
  local f, look = pages.font, Balloon.look()
  local colours = {}
  for i, m in ipairs(look.marks) do
    colours[i] = m.sharp
  end
  local whole = self:part()
  local _, breaks = whole:gsub("\n", "\n")
  local top = math.max(0, box[4] * z - (breaks + 1) * f:getHeight()) / 2
  love.graphics.setFont(f)
  love.graphics.setColor(self.marks and { 1, 1, 1 } or U.strip.ink)
  local left, ty = x + box[1] * z, math.floor(y + box[2] * z + top)
  if (kind or Strip.kind(12)).k.centred and not self.marks then
    local all = (whole .. "\n"):gmatch("(.-)\n")
    for l in (text .. "\n"):gmatch("(.-)\n") do
      love.graphics.print(l, math.floor(left + (box[3] * z - f:getWidth(all() or l)) / 2), ty)
      ty = ty + f:getHeight()
    end
  else
    love.graphics.print(Marked.print(text, self.marks, before, U.strip.ink, colours), left, ty)
  end
  if self.shown and not self:typing() then
    local c = App.content
    local own = c and c.menuSprite and c.game.classic and c.game.classic.talk
    local sp = own and c.menuSprite(self.page < #pages and own.more or own.last)
    if sp then -- the signs of the game: one for more to come, one for the end
      local n = math.floor(self.t / own.ticks) % sp.count
      return G.frame(sp, n, x + (box[1] + box[3]) * z - sp.w + 4, y + (box[2] + box[4]) * z - sp.h + 2)
    end
    arrow(
      x + (box[1] + box[3]) * z,
      y + (box[2] + box[4] - 3) * z + math.floor(self.t / 16) % 2 * 2,
      false,
      U.strip.arrow
    )
  end
end

function D:drawBoxes()
  local lg, boxes, z = love.graphics, self:boxes(), Strip.zoom()
  local f = boxes.font
  for _, b in ipairs(boxes) do
    local part = "choice" .. (boxes.tall and ".tall" or "") .. (b[5] == self.cursor and ".on" or "")
    local image = Parts.image(part, math.max(1, math.floor(b[3] / z)), math.max(1, math.floor(b[4] / z)))
    lg.setColor(1, 1, 1)
    if image then lg.draw(image, b[1], b[2], 0, z) end
    local text = self.options[b[5]]:gsub("^%s+", ""):gsub("%s*\n%s*", "\n")
    local _, breaks = text:gsub("\n", "")
    lg.setFont(f)
    lg.setColor(Balloon.look().ink)
    lg.printf(text, b[1], math.floor(b[2] + (b[4] - (breaks + 1) * f:getHeight()) / 2), b[3], "center")
  end
  local first, last = boxes[1], boxes[#boxes]
  if self.top > 0 then arrow(first[1] + first[3] - 16, first[2] + 14, true, U.strip.arrow) end
  if last[5] < #self.options then arrow(last[1] + last[3] - 16, last[2] + last[4] - 14, false, U.strip.arrow) end
end

function D:draw()
  local x, y, w, h = box()
  local f = App.fonts.talk
  local X, Y, tail, up = self:balloon()
  if X then
    self:drawBalloon(X, Y, tail, up)
  elseif self.text and Strip.has() then
    self:drawStrip()
  elseif self.text then
    G.panel(x, y, w, h, 0.94)
    if self.name then
      local name = fitting(self.name)
      G.panel(x + 10, y - 14, f:getWidth(name) + 16, 22, 0.97)
      G.text(name, x + 18, y - 11, U.nameColor, f)
    end
    local text, before = self:part()
    if self:typing() then text = first(text, self.shown) end
    G.text(Marked.print(text, self.marks, before, { 1, 1, 1 }, U.marks), x + U.pad, y + U.pad, nil, f)
    if self.shown and not self:typing() then arrow(x + w - 16, y + h - 14 + math.floor(self.t / 16) % 2 * 2) end
  end
  if self.options and Strip.has() then
    self:drawBoxes()
  elseif self.options then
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
      local tx, ty = lx + 12, ly + 5 + (row - 1) * high + (high - U.row) / 2
      G.text(self.options[i], tx, ty, nil, f)
    end
    if self.top > 0 then arrow(lx + lw - 12, ly + 12, true) end
    if self.top + rows < #self.options then arrow(lx + lw - 12, ly + lh - 12) end
  end
end

return D
