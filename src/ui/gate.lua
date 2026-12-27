-- The travel gate: one area at a time with its picture, over the place one stands in. It takes the place of the talk
-- box (src/ui/dialog.lua) and has the same functions. Pictures and letters come from the game
-- (content.game.maps.gates.screen, parts travel.*), without them we draw the same. Gate.new(areas) with areas = { { k =
-- number of its picture, name, new = nobody has been there, boss = one waits there }, ... }; answers the 0-based index, #areas for going back.
local App = require("src.app")
local View = require("src.core.view")
local G = require("src.gfx")
local Parts = require("src.ui.parts")
local RomText = require("src.ui.romtext")
local Layout = require("src.ui.layout")
local Sound = require("src.sound")
local Lang = require("src.lang")
local T = Lang.text
local BossMark = require("src.ui.bossmark")
local U = require("data.ui.gate")

local M = {}
M.__index = M

local function game()
  local g = App.content.game
  g = g and g.maps and g.maps.gates
  return g and g.screen
end

local function sound(name)
  local g = game()
  if g then
    Sound.effect(g.sounds[name])
  else
    Sound.menu(name)
  end
end

function M.new(areas)
  Sound.own = true -- moving has a sound of its own here
  sound("open")
  return setmetatable({ areas = areas, cursor = 1, t = 0 }, M)
end

local function look()
  local l = require("src.ui.theme").look()
  return l and l.gate
end -- a look may have a page of its own for it

function M:late() return math.max(0, U.slide.from - U.slide.step * self.t) end
function M:tick() self.t = self.t + 1 end

local function done(answer)
  Sound.own = nil
  return answer
end

function M:move(by)
  local n = #self.areas
  if n > 1 then
    self.cursor = (self.cursor - 1 + by) % n + 1
    sound("move")
  end
end

function M:pressed(a)
  if self:late() > 0 then return nil end
  if a == "left" or a == "tab_prev" then
    self:move(-1)
  elseif a == "right" or a == "tab_next" then
    self:move(1)
  elseif look() and (a == "up" or a == "down") then
    self:move(a == "up" and 1 or -1)
  elseif a == "secondary" then
    return done(#self.areas)
  elseif a == "primary" then
    return done(self.cursor - 1)
  end
end

-- Size of a px of the picture, size of the view in these px, and what is added to places of the group
local function layout()
  local z = View.mapZoom(U.need[1], U.need[2])
  local w, h = View.w / z, View.h / z
  local g, bottom = U.group, U.dots.y + U.dots.size - U.group.y
  local bar = h - U.bar.h - U.bar.below
  return z, w, h, math.floor((w - g.w) / 2 + 0.5) - g.x, math.max(1, math.floor((bar - bottom) / 2 + 0.5)) - g.y
end

function M:pointer(px, py)
  if self:late() > 0 then return nil end
  local own = look()
  if own then
    local hit = own.hit(self, px, py)
    if hit == "back" then
      sound("back")
      return done(#self.areas)
    elseif hit == "go" then
      sound("ok")
      return done(self.cursor - 1)
    elseif hit then
      self:move(hit - self.cursor)
    end
    return
  end
  local z, _, h, dx, dy = layout()
  local x, y = px / z, py / z
  local function on(r, more) return Layout.holds(r, x - dx, y - dy, more) end
  if x < U.back.w + 4 and y >= h - U.back.h - 4 then
    sound("back")
    return done(#self.areas)
  end
  if on(U.frame, 0) then
    sound("ok")
    return done(self.cursor - 1)
  end
  if on(U.left, 8) then
    self:move(-1)
  elseif on(U.right, 8) then
    self:move(1)
  end
end

-- Without pictures of the game ------------------------------------------------
local function box(r, x, y, colour, round)
  love.graphics.setColor(colour)
  love.graphics.rectangle("fill", r[1] + x, r[2] + y, r[3], r[4], round or 0)
end
local plain = {}
function plain.group(x, y)
  local P = U.plain
  box(U.banner, x, y, P.banner)
  box(U.inner, x, y, P.inner, 3)
  box(U.frame, x, y, P.edge, 2)
  box({ U.frame[1] + 1, U.frame[2] + 1, U.frame[3] - 2, U.frame[4] - 2 }, x, y, P.frame, 1)
  for _, a in ipairs({ { U.left, -1 }, { U.right, 1 } }) do
    local r, d = a[1], a[2]
    local cx, cy = r[1] + r[3] / 2 + x, r[2] + r[4] / 2 + y
    box(r, x, y, P.frame, 6)
    love.graphics.setColor(P.arrow)
    love.graphics.polygon("fill", cx + 6 * d, cy, cx - 5 * d, cy - 10, cx - 5 * d, cy + 10)
  end
end

function plain.picture(k, x, y)
  local r, lg, c = U.picture, love.graphics, U.plain.land[k % #U.plain.land + 1]
  box(r, x, y, c[1])
  local X, Y = r[1] + x, r[2] + y
  lg.setColor(c[2])
  lg.polygon(
    "fill",
    X,
    Y + 96,
    X,
    Y + 50 + k * 7 % 20,
    X + 40,
    Y + 30 + k * 11 % 25,
    X + 96,
    Y + 60 - k * 5 % 25,
    X + 96,
    Y + 96
  )
  lg.setColor(1, 1, 1, 0.12)
  for i = 0, 95, 4 do
    lg.rectangle("fill", X, Y + i, 96, 1)
  end
end

-- Letters ---------------------------------------------------------------------
-- In the middle of a box given in px of the picture; own: { font, colours, y } of the game for "classic" letters
local function words(text, own, x, y, w, h, z, colour, slant)
  local lg = love.graphics
  local f = own and not View.sharp and App.content.battleParts and App.content.battleParts.font(own.font)
  if f and RomText.width(f, text) <= w then
    lg.push()
    lg.scale(z)
    RomText.print(f, text, math.floor(x), y, own.colours or f.palette, "center", math.floor(w))
    return lg.pop()
  end
  local fonts = App.fonts
  local s
  s, f = Layout.fit(text, w * z, fonts.big, fonts.talk, fonts.normal)
  lg.setFont(f)
  lg.setColor(colour)
  lg.print(
    s,
    (x + w / 2) * z - f:getWidth(s) / 2 - (slant or 0) * f:getHeight() / 2,
    Layout.middle(y * z, h * z, f),
    0,
    1,
    1,
    0,
    0,
    slant or 0,
    0
  )
end

local function bar(g, y, w, z, back)
  local lg, b = love.graphics, U.bar
  local long = math.ceil(w) - b.left
  local image = Parts.image("travel.bar", long, b.h)
  lg.push()
  lg.scale(z)
  lg.setColor(1, 1, 1)
  if image then
    lg.draw(image, b.left, y)
  else
    box({ b.left, y, long, b.h }, 0, 0, U.plain.bar)
  end
  local bottom = y + b.h + b.below
  local sign = g and App.content.menuSprite and App.content.menuSprite(g.back.sprite)
  local empty = sign and Lang.code ~= "en" and Parts.image("travel.back")
  lg.setColor(1, 1, 1)
  if empty then
    lg.draw(empty, 0, bottom - U.back.h)
  elseif sign then
    G.fieldSprite(sign, 0, 0, 0, bottom)
  else
    box({ 0, bottom - U.back.h + 2, U.back.w, U.back.h }, 0, 0, U.plain.back, 3)
  end
  lg.pop()
  if empty or not sign then words(back, nil, 1, bottom - U.back.h + 2, U.back.w - 4, 20, z, { 0.55, 0.95, 1 }) end
  words(
    T("gate.choose"),
    g and { font = g.words.font, y = y + g.words.y },
    b.left + 16,
    y + (View.sharp and 0 or g and g.words.y or 0),
    w - b.left - 32,
    View.sharp and b.h or 16,
    z,
    U.sharp.words,
    U.sharp.slant
  )
end

-- The picture of an area, its place moved by dx, dy
function M:picture(area, dx, dy)
  local g, sprite = game(), App.content.menuSprite
  local picture = g and sprite and sprite(g.picture.first + area.k)
  love.graphics.setColor(1, 1, 1)
  if picture then
    G.fieldSprite(picture, 0, self.t, g.picture.x + dx, g.picture.y + dy)
  else
    plain.picture(area.k, dx, dy)
  end
end

function M:draw()
  local own = look()
  if own then return own.draw(self, self:late() / U.slide.from) end
  local lg, g, area = love.graphics, game(), self.areas[self.cursor]
  local z, w, h, dx, dy = layout()
  local late = self:late()
  lg.push()
  lg.translate(0, late * z)
  lg.push()
  lg.scale(z)
  local group = Parts.image("travel.group")
  lg.setColor(1, 1, 1)
  if group then
    lg.draw(group, U.group.x + dx, U.group.y + dy)
  else
    plain.group(dx, dy)
  end
  lg.pop()
  bar(late == 0 and g, math.ceil(h) - U.bar.h - U.bar.below, w, z, T("gate.back"))
  lg.pop()
  if late > 0 then return end -- the pictures come when it stands

  lg.push()
  lg.scale(z)
  local sprite = g and App.content.menuSprite
  self:picture(area, dx, dy)
  local arrows = sprite and sprite(g.arrows.sprite)
  if arrows then
    G.fieldSprite(arrows, 0, self.t, g.arrows.left[1] + dx, g.arrows.left[2] + dy)
    G.fieldSprite(arrows, 1, self.t, g.arrows.right[1] + dx, g.arrows.right[2] + dy)
  end
  local new = area.new and sprite and sprite(g.new.sprite)
  if new then G.fieldSprite(new, 0, self.t, g.new.x + dx, g.new.y + dy) end
  local d, n = U.dots, #self.areas
  for i = 1, n > 1 and n or 0 do
    local x, y = 128 + dx + math.floor((i - (n + 1) / 2) * d.step) - 1, d.y + dy
    lg.setColor(d.edge)
    lg.rectangle("fill", x - 1, y - 1, d.size + 2, d.size + 2)
    lg.setColor(i == self.cursor and d.now or d.other)
    lg.rectangle("fill", x, y, d.size, d.size)
  end
  lg.pop()
  local r = U.inner
  words(
    area.name,
    g and { font = g.name.font, colours = g.name.colours, y = g.name.y + dy },
    r[1] + dx,
    (View.sharp or not g) and r[2] + dy or g.name.y + dy,
    r[3],
    r[4],
    z,
    U.sharp.name
  )
  if area.new and not new then
    words(T("gate.new"), nil, U.picture[1] + dx, U.picture[2] + 72 + dy, 96, 20, z, U.plain.new)
  end
  if area.boss then
    local b = U.boss.at
    BossMark.draw((U.picture[1] + b[1] + dx) * z, (U.picture[2] + b[2] + dy) * z, b[3] * z, b[4] * z)
  end
end

return M
