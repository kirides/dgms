-- How a battle begins, as in the original: the map stands still, everything turns white, "DIGIMON Encountered!" spins
-- in and out, and the enemies are scanned one after the other. On the original the words are on the upper screen while
-- the lower one scans; where there is only one screen, the scan waits for the words. Times and sizes:
-- data/ui/battle.lua, `opening`. The player can skip it.
local T = require("src.lang").text
local View = require("src.core.view")
local App = require("src.app")
local Fonts = require("src.fonts")
local Scan = require("src.ui.battle.scan")
local Layout = require("src.ui.layout")
local U = require("data.ui.battle").opening
local lg = love and love.graphics

local O = {}
O.__index = O

local function clamp(v) return v < 0 and 0 or v > 1 and 1 or v end
local function smooth(v)
  v = clamp(v)
  return v * v * (3 - 2 * v)
end

-- enemies: those to scan, from left to right; percent(m): called once for each when its number stands, or when the
-- player skips that: gives the scan data, or nil: this one gives none, it stays at "NO". both: there is a screen for
-- the words and one for the scan. cards: when the cards of the turn order land after the scan, in steps
-- (src/ui/battle/slide.lua); nil: none come.
function O.new(enemies, percent, both, warning, cards)
  local o = setmetatable(
    { t = 0, list = {}, percent = percent, found = {}, warning = warning, rolled = 0, bars = { 5, 3, 6 }, number = 0 },
    O
  )
  for i, m in ipairs(enemies) do
    o.list[i] = m
  end
  table.sort(o.list, function(a, b) return a.place < b.place end)
  local game = App.content and App.content.game
  local pace = game and game.scanning or U.scanning
  o.pace = {}
  for _, k in ipairs({ "shape", "found", "colour", "gone" }) do
    o.pace[k] = pace[k] / pace.each
  end
  local at = {}
  at.flash = U.still
  at.white = at.flash + U.flash
  at.battle = at.white + U.white
  at.tune = at.battle + U.clear
  at.land = at.battle + U.spin
  at.frame = both and at.land or at.land + U.stand
  at.scan = at.frame + pace.ready / 60
  at.leave = both and at.scan + U.away or at.frame - U.leave * 0.5
  at.each = pace.each / 60
  at.cards = at.scan + at.each * (#o.list - 1) + pace.cards / 60
  at.close = at.cards - U.open
  at.over = at.cards + (cards and cards[#cards] / 60 or 0)
  o.at = at
  -- What can be heard: names of game.sounds.opening and when
  local cues = {
    { at.flash, "flash" },
    { at.battle, "words" },
    { at.leave, "leave" },
    { at.frame, "frame" },
    { at.frame + U.open, "open" },
    { at.close, "close" },
  }
  for i = 1, #o.list do
    local from = at.scan + (i - 1) * at.each
    cues[#cues + 1] = { from, "sight" }
    cues[#cues + 1] = { from + o.pace.shape * at.each, "scan" }
    cues[#cues + 1] = { from + o.pace.found * at.each, "found", o.list[i] }
  end
  for _, t in ipairs(cards or {}) do
    cues[#cues + 1] = { at.cards + t / 60, "card" }
  end
  table.sort(cues, function(a, b) return a[1] < b[1] end)
  o.cues = cues
  return o
end

-- The scan data of m, of everyone left without m
function O:find(m)
  for _, e in ipairs(self.list) do
    if (not m or e == m) and self.found[e] == nil then self.found[e] = self.percent(e) or false end
  end
end

-- How loud the tune of the place still is; nil: now it is the turn of that of the battle
function O:hush()
  if self.t < self.at.tune then return 1 - clamp((self.t - U.hush[1]) / U.hush[2]) end
end

function O:onMap() return self.t < self.at.white end -- the place where one walked is still to be seen
function O:skip()
  self:find()
  self.t, self.cues = math.max(self.t, self.at.over), { { 0, "over" } }
end

-- hear(name): called when something can be heard. Returns true when it is over.
function O:update(dt, hear)
  self.t = self.t + dt
  if self.loads ~= true then self.loads = Scan.load(self.loads or 0) or (self.loads or 0) + 1 end
  while self.cues[1] and self.cues[1][1] <= self.t do
    local cue = table.remove(self.cues, 1)
    if cue[3] then self:find(cue[3]) end
    if hear and not (cue[3] and not self.found[cue[3]]) then hear(cue[2]) end
    if hear and cue[3] and not self.found[cue[3]] then hear("nothing") end
  end
  self.rolled = self.rolled + dt
  if self.rolled > U.roll then
    self.rolled, self.number = 0, love.math.random(100, 999)
    for i = 1, 3 do
      self.bars[i] = love.math.random(2, 8)
    end
  end
  return self.t >= self.at.over
end

-- The enemy that is scanned now, its number and how far that is, 0 to 1; nobody between two of them
function O:now()
  local k = (self.t - self.at.scan) / self.at.each
  local i = math.floor(k) + 1
  if k < 0 or not self.list[i] or k - i + 1 >= self.pace.gone then return nil end
  return self.list[i], i, k - i + 1
end

-- The one the view goes to: after each scan already the next
function O:aim()
  local k = (self.t - self.at.scan) / self.at.each
  local i = math.floor(k + 1 - self.pace.gone) + 1
  return self.list[Layout.clamp(i, 1, math.max(1, #self.list))]
end

-- How an enemy looks: is it there, and how much of it is still white
function O:look(m)
  for i, e in ipairs(self.list) do
    if e == m then
      local k = (self.t - self.at.scan) / self.at.each - i + 1
      return k >= self.pace.shape, 1 - clamp((k - self.pace.found) / (self.pace.colour - self.pace.found))
    end
  end
  return true, 0
end

function O:whiteness()
  local t, at = self.t, self.at
  if t < at.flash then
    return 0
  elseif t < at.battle then
    return clamp((t - at.flash) / U.flash)
  end
  return 1 - clamp((t - at.battle) / U.clear)
end

-- White over everything, drawn last
function O:flash()
  local a = self:whiteness()
  if a > 0 then
    lg.setColor(1, 1, 1, a)
    lg.rectangle("fill", 0, 0, View.w, View.h)
  end
end

-- The words -------------------------------------------------------------------

-- own(): draws the words of the game around 0, 0; else our letters. They take `wide` px at their usual size.
function O:words(x, y, w, h, own, wide)
  local t, at = self.t, self.at
  local come, go = clamp((t - at.battle) / U.spin), clamp((t - at.leave) / U.leave)
  if t < at.battle or go >= 1 then return end
  local scale = 1 + (U.far - 1) * ((1 - come) ^ 2 + go ^ 2)
  local turn = (-(1 - come) * U.turns + go * U.turns * 0.6) * 2 * math.pi
  local text = T(self.warning and "battle.warning" or "battle.encounter")
  View.scissor(x, y, w, h)
  if not own then
    local a = smooth(come * 3) * (1 - go) -- something dark behind, so that they can be read on any picture
    lg.setColor(0.03, 0.03, 0.16, 0.6 * a)
    lg.rectangle("fill", x, y + h / 2 - 34, w, 68)
    lg.setColor(0.2, 0.75, 0.85, 0.8 * a)
    lg.rectangle("fill", x, y + h / 2 - 35, w, 1)
    lg.rectangle("fill", x, y + h / 2 + 34, w, 1)
  end
  lg.push()
  lg.translate(x + w / 2, y + h / 2)
  lg.rotate(turn)
  lg.scale(scale)
  local bright, alpha = 0.25 + 0.75 * come, 1 - go
  if own then
    lg.setColor(bright, bright, bright, alpha)
    own()
  else
    local f = App.fonts.title
    local s = math.min(1, (w - 24) / f:getWidth(text))
    lg.scale(s)
    lg.setFont(f)
    local tx, ty = -f:getWidth(text) / 2, -f:getHeight() / 2
    if go > 0 then lg.setBlendMode("add") end
    lg.setColor(self.warning and { 0.75 * bright, 0.05, 0.1, alpha } or { 0.05, 0.25 * bright, 0.85 * bright, alpha })
    for dx = -2, 2, 2 do
      for dy = -2, 2, 2 do
        if dx ~= 0 or dy ~= 0 then lg.print(text, tx + dx, ty + dy) end
      end
    end
    lg.setColor(bright, bright, bright, alpha)
    lg.print(text, tx, ty)
    lg.setBlendMode("alpha")
  end
  lg.pop()
  View.scissor()
end

-- The scan --------------------------------------------------------------------

local GREEN, YELLOW, BLUE, PINK, CYAN, ORANGE =
  { 0.36, 1, 0.38 }, { 1, 0.95, 0.1 }, { 0.12, 0.5, 0.68 }, { 1, 0.2, 0.7 }, { 0.3, 0.95, 0.9 }, { 1, 0.45, 0.05 }
local function set(c, a) lg.setColor(c[1], c[2], c[3], a or 1) end

local function plate(x, y, w, h, fill, line)
  if fill then
    set(fill, 0.9)
    lg.rectangle("fill", x, y, w, h, h / 2, h / 2)
  end
  set(line or GREEN)
  lg.setLineWidth(1.5)
  lg.rectangle("line", x, y, w, h, h / 2, h / 2)
  lg.setLineWidth(1)
end

local function word(text, x, y, w, align, font, c)
  lg.setFont(font)
  lg.setColor(0, 0.2, 0.1, 0.7)
  lg.printf(text, x + 1, y + 1, w, align)
  set(c)
  lg.printf(text, x, y, w, align)
end

-- The frame for a field of W x H px, everything in it at its place
function O:frame(W, H, bright)
  local m, i, k = self:now()
  local stands = k and k >= self.pace.found
  local found = stands and self.found[m]
  local fine = Scan.fine(found) -- enough to convert it, as in the original
  local tiny, small, normal = App.fonts.tiny, App.fonts.small, App.fonts.normal
  lg.setColor(0.08, 0.32, 0.27, 0.5)
  lg.rectangle("fill", 0, 0, W, H)
  lg.setColor(0.6, 1, 0.75, 0.13)
  for y = 0, H - 1, 4 do
    lg.rectangle("fill", 0, y, W, 2)
  end
  -- the green and yellow edge
  set(GREEN)
  lg.polygon("fill", W - 30, 5, W - 5, 5, W - 5, 24, W - 11, 24, W - 11, 14, W - 24, 14)
  lg.rectangle("fill", 5, 5, W - 34, 3)
  lg.rectangle("fill", 5, 40, 9, H * 0.42)
  lg.rectangle("fill", 18, 40, 2, H * 0.42 + 10)
  set(YELLOW)
  lg.rectangle("fill", W - 12, H * 0.62, 7, H * 0.38 - 20)
  lg.polygon("fill", W - 12, H - 20, W - 5, H - 20, W - 5, H - 5, W - 30, H - 5, W - 30, H - 11, W - 14, H - 11)
  word(T("battle.convert"), 0, H - 16, W - 36, "right", tiny, YELLOW)
  plate(W / 2 - 52, 3, 104, 17, { 0.06, 0.4, 0.25 })
  word(T("battle.scanning"), W / 2 - 52, 4, 104, "center", normal, YELLOW)
  plate(24, 22, 150, 16, BLUE)
  if m then
    local name, f = Layout.fit(m.name, 134, small, tiny)
    word(name, 32, f == small and 23 or 25, 136, "left", f, { 1, 1, 1 })
  end
  -- bars without a meaning
  plate(W - 88, 30, 70, 34)
  set(YELLOW)
  for r = 1, 3 do
    for b = 1, self.bars[r] do
      lg.rectangle("fill", W - 26 - b * 6, 27 + r * 9, 4, 6)
    end
  end
  -- which one of how many
  if #self.list > 1 then
    for n = 1, #self.list do
      set(n < (i or (bright > 0.5 and 1 or #self.list + 1)) and GREEN or n == i and YELLOW or { 0.1, 0.35, 0.3 })
      lg.rectangle("fill", 16 + n * 11, 42, 8, 4)
    end
  end
  -- the number
  word(T("battle.scanned"), 26, H - 45, 100, "left", small, YELLOW)
  plate(24, H - 31, 66, 19, BLUE)
  if m then
    word(
      found and tostring(math.floor(found)) or stands and "---" or tostring(self.number),
      24,
      H - 30,
      46,
      "right",
      normal,
      { 1, 0.75, 0.25 }
    )
  end
  word("%", 72, H - 29, 16, "left", small, YELLOW)
  -- no, no, yes
  local blink = self.t % 0.24 < 0.14
  local bx, bw = math.max(96, W - 176), 58
  for n = 1, 2 do
    local on = m and blink and (n == 2) == fine
    plate(bx + (n - 1) * (bw + 6), H - 38, bw, 16, on and PINK or { 0.06, 0.4, 0.25 }, on and PINK or GREEN)
    if m and (n == 2) == fine then
      word(
        T(n == 1 and "battle.no" or "battle.ok"),
        bx + (n - 1) * (bw + 6),
        H - 37,
        bw,
        "center",
        small,
        on and { 1, 1, 1 } or YELLOW
      )
    end
  end
  if bright > 0 then
    lg.setColor(0.8, 1, 0.85, 0.55 * bright)
    lg.rectangle("fill", 0, 0, W, H)
  end
end

-- The round sight over the one that is scanned; x, y: its middle, r: how large
function O:sight(x, y, r)
  local m, _, k = self:now()
  if not m then return end
  local turn = self.t * 2.5
  set(ORANGE, 0.9)
  lg.circle("line", x, y, r)
  lg.circle("line", x, y, r * 0.86)
  lg.setLineWidth(3)
  for a = 0, 3 do
    lg.arc("line", "open", x, y, r * 0.93, turn + a * math.pi / 2, turn + a * math.pi / 2 + 0.7)
    lg.arc("line", "open", x, y, r * 0.55, -turn * 1.4 + a * math.pi / 2, -turn * 1.4 + a * math.pi / 2 + 0.5)
  end
  lg.setLineWidth(1)
  local s = r * 0.09
  for a = 0, 2 do
    local b = turn * 0.5 + a * math.pi * 2 / 3
    local px, py = x + math.cos(b) * r * 0.3, y + math.sin(b) * r * 0.3
    lg.polygon("fill", px - s, py - s, px + s, py - s, px, py + s)
  end
  if k > self.pace.shape then
    set(GREEN)
    lg.line(x - r * 1.1, y - r * 0.3, x - r * 0.4, y - r * 0.3, x + r * 0.4, y + r * 0.35, x + r * 1.5, y + r * 0.35)
  end
  if k >= self.pace.found then
    word(T("battle.scanok"), x + r * 0.7, y + r * 0.42, 80, "left", App.fonts.small, CYAN)
  end
end

-- The frame out of the parts of the game, at whole pixels of the window. It opens from the middle: its two halves move
-- apart.
function O:original(x, y, w, h, enemies, middle, write, open, bright)
  local m, _, k = self:now()
  local S = Scan.size(w, h)
  local W, H = w / S, h / S
  local shape, stands = k and k >= self.pace.shape, k and k >= self.pace.found
  local state = {
    t = self.t,
    number = shape and not stands and self.number or nil,
    done = stands,
    value = stands and self.found[m] or nil,
  }
  if shape then
    state.name = write and function(...) write(m.name, ...) end
      or function(nx, ny, nw)
        local s, f = Layout.fit(m.name, nw, App.fonts.small, App.fonts.tiny)
        word(s, nx, Layout.middle(ny - 2, 18, f), nw, "left", f, { 1, 1, 1 })
      end
  end
  enemies(function(e) return e ~= m end) -- those who have been scanned stand behind the frame
  local half = h * open / 2
  for n = 1, open < 1 and 2 or 1 do
    local move = open >= 1 and 0 or n == 1 and h / 2 - half or half - h / 2
    if open < 1 then
      View.scissor(x, y + (n == 1 and h / 2 - half or h / 2), w, half)
    else
      View.scissor(x, y, w, h)
    end
    lg.push()
    lg.translate(x, y + move)
    Fonts.scaled(S, function() Scan.frame(W, H, state) end)
    if bright > 0 then
      lg.setColor(1, 1, 1, 0.65 * bright)
      lg.rectangle("fill", 0, 0, w, h)
    end
    lg.pop()
  end
  View.scissor(x, y, w, h)
  if m and self.t < self.at.close then
    enemies(function(e) return e == m end)
    View.scissor(x, y, w, h)
    local mx, my, r = middle(m)
    local pixel = View.density()
    local line = Scan.line()
    Scan.sight(
      mx,
      my,
      k < self.pace.found and k / self.pace.found * line
        or line + (k - self.pace.found) / (self.pace.gone - self.pace.found) * (1 - line),
      math.max(1, math.floor(r / 38 * pixel + 0.5)) / pixel
    )
  end
  View.scissor()
end

-- x, y, w, h: the field; enemies(which): draws those who are there, over the green, all or those for whom which(m) is
-- true; middle(m): x, y and half the size of one of them; scale: of the frame's px; write(s, x, y, w): the letters of
-- the game for a name, nil: ours
function O:scan(x, y, w, h, enemies, middle, scale, write)
  local t, at = self.t, self.at
  if t < at.frame then return enemies() end
  local open = math.min(clamp((t - at.frame) / U.open), 1 - clamp((t - at.close) / U.open))
  if open <= 0 then return enemies() end
  local bright =
    math.max(1 - clamp((t - at.frame - U.open - U.clears * 0.5) / (U.clears * 0.5)), clamp((t - at.close + 0.2) / 0.2))
  if Scan.ready() then return self:original(x, y, w, h, enemies, middle, write, open, bright) end
  View.scissor(x, y + h / 2 * (1 - open), w, h * open)
  lg.push()
  lg.translate(x, y + h / 2)
  lg.scale(1, open)
  lg.translate(0, -h / 2)
  Fonts.scaled(scale, self.frame, self, w / scale, h / scale, bright)
  lg.pop()
  View.scissor(x, y, w, h)
  enemies()
  View.scissor(x, y, w, h)
  local m = self:now()
  if m and t < at.close then
    local mx, my, r = middle(m)
    self:sight(mx, my, r)
  end
  View.scissor()
end

return O
