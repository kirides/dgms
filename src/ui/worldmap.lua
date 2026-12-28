-- The map of the areas in Digimon World Dawn and Dusk: the cursor moves freely and stays on an open area as soon as it is
-- near; its picture, name and species are shown then. It takes the place of the talk box like src/ui/gate.lua, and
-- answers the same. Pictures come from the game (content.game.maps.gates.screen, parts map.*). WorldMap.new(areas),
-- areas = { { k = number, name, x, y = place on the map, picture = sprite, species = bits, new }, ..., goal = { x, y }
-- where the quest leads to }. Moves as in the original (0x020CAEAC), measured in melonDS.
local App = require("src.app")
local View = require("src.core.view")
local G = require("src.gfx")
local Parts = require("src.ui.parts")
local Skin = require("src.ui.skin")
local Input = require("src.core.input")
local Question = require("src.ui.question")
local Layout = require("src.ui.layout")
local Sound = require("src.sound")
local T = require("src.lang").text
local BossMark = require("src.ui.bossmark")
local Gate = require("data.ui.gate")
local U = require("data.ui.worldmap")
local C = require("data.ui.skin")

local M = {}
M.__index = M

local function game()
  local g = App.content.game
  g = g and g.maps and g.maps.gates
  return g and g.screen
end

local function panel()
  local g, p = game(), App.content.battleParts
  return g and g.panel and p and p.panel(g.panel, nil, nil, nil, g.w, g.h)
end

function M.fits(areas) return #areas > 0 and areas[1].x ~= nil and panel() ~= nil end

function M.new(areas)
  local g = game()
  local self = setmetatable({ areas = areas, t = 0, before = Sound.playing() }, M)
  -- the cursor stays between the open areas (0x020CA918)
  local first, last = math.huge, -math.huge
  for i, a in ipairs(areas) do
    if a.k == g.home then self.home = i end
    first, last = math.min(first, a.x), math.max(last, a.x)
  end
  local W, seen = g.w * 8, U.screen
  local left = Layout.clamp(math.min(seen / 2, first - U.edge), 0, W - seen)
  local right = Layout.clamp(math.max(1.5 * seen, last + U.edge) - seen, left, W - seen)
  self.range = { left + U.rim, right + seen - U.rim, U.rim, g.h * 8 - U.rim }
  self:put(self.home or 1)
  Sound.own = true
  if g.tune then Sound.music(g.tune) end
  return self
end

-- On area i, at once
function M:put(i)
  local a = self.areas[i]
  self.cursor, self.x, self.y, self.lit = i, a.x, a.y, { a.x, a.y }
end

-- The open area the cursor is near enough to
function M:near()
  for i, a in ipairs(self.areas) do
    if (a.x - self.x) ^ 2 + (a.y - self.y) ^ 2 < U.snap ^ 2 then return i end
  end
end

-- Towards a place of the map, half of what is left at a time; home: until it is there, whatever lies on the way
function M:send(x, y, home) self.target = { x, y, home = home } end

function M:tick()
  self.t = self.t + 1
  if self.question then return end
  local to, x, y = self.target, self.x, self.y
  if not (to and to.home) then
    local dx, dy = Input.move()
    dx, dy = dx > U.tilt and 1 or dx < -U.tilt and -1 or 0, dy > U.tilt and 1 or dy < -U.tilt and -1 or 0
    if dx ~= 0 or dy ~= 0 then
      to, self.target = nil, nil
      x, y = x + dx * U.speed, y + dy * U.speed
    end
  end
  if to then
    x, y = (x + to[1]) / 2, (y + to[2]) / 2
    if math.abs(x - to[1]) < 1 and math.abs(y - to[2]) < 1 then
      x, y, self.target = to[1], to[2], nil
    end
  end
  local r = self.range
  self.x, self.y = Layout.clamp(x, r[1], r[2]), Layout.clamp(y, r[3], r[4])
  local i = self:near()
  if i and i ~= self.cursor and not (to and to.home and self.target) then
    self:put(i)
    self.target = nil
    Sound.effect(game().sounds.move)
  elseif not i or i ~= self.cursor then
    self.cursor, self.lit = nil, nil
  end
end

function M:done(answer)
  Sound.own = nil
  if answer == #self.areas and self.before then Sound.music(self.before) end -- staying: the tune of the place goes on
  return answer
end

-- To the city, from where one leaves by choosing it
function M:back()
  local i = self.home
  if not i then return self:done(#self.areas) end
  if i ~= self.cursor then self:send(self.areas[i].x, self.areas[i].y, true) end
end

function M:choose()
  local a = self.areas[self.cursor or 0]
  if not a or self.target then return end
  Sound.effect(game().sounds.ok)
  self.question = Question.new(T(a.k < game().cities and "gate.return" or "gate.move", a.name))
end

function M:answered(yes)
  if yes == nil then return end
  local sounds = game().sounds
  if yes == "move" then return Sound.effect(sounds.move) end
  Sound.effect(yes and sounds.ok or sounds.back)
  self.question = nil
  if yes then return self:done(self.cursor - 1) end
  self:put(self.cursor)
end

function M:pressed(a, isRepeat)
  if self.question then return self:answered(self.question:pressed(a, isRepeat)) end
  if isRepeat then return end
  if a == "primary" then return self:choose() end
  if a == "secondary" then return self:back() end
end

-- Size of a px of the map; how much of the map is seen (w, h); what is cut off above (top); the place of the map in the
-- view (left)
function M:layout()
  local g = game()
  local W, H = g.w * 8, g.h * 8
  local z = View.mapZoom(U.need.w, U.need.h, View.w, View.h - C.footer - U.band)
  local w, h = math.min(W, View.w / z), math.min(H, math.floor((View.h - C.footer - U.band) / z))
  return z, w, h, H - h, math.max(0, (View.w - W * z) / 2)
end

local CARD = "map.card"
-- Where the map wants to stand: with the cursor in the middle of what the card with the picture leaves free. The card is
-- in the left corner, or in the right one where the map ends too early; it stays where it is as long as that will do.
-- Returns the first column to show and whether the card is on the right.
function M:aim(w)
  local W, p, x = game().w * 8, Parts.get(CARD), self.x
  local card = p and p.w + U.card.gap or 0
  local function clamp(v) return Layout.clamp(v, 0, W - w) end
  local a, b = clamp(x - (w + card) / 2), clamp(x - (w - card) / 2)
  local free = card + U.card.clear
  local left, right = x - a >= free, w - (x - b) >= free
  if self.right and right or not left then return b, true end
  return a, false
end

function M:card(z, w, left)
  local p, gap = Parts.get(CARD), U.card.gap
  if not p then return nil end
  local _, right = self:aim(w)
  self.right = right
  return left + (right and w - gap - p.w or gap) * z, gap * z, p.w * z, p.h * z
end

function M:pointer(px, py)
  if self.question then return self:answered(self.question:pointer(px, py)) end
  if py >= View.h - C.footer then
    if px >= 84 then return end
    if self.home and self.home == self.cursor then return self:choose() end
    return self:back()
  end
  local z, w, h, top, left = self:layout()
  local cx, cy, cw, ch = self:card(z, w, left)
  if cx and px >= cx and px < cx + cw and py >= cy and py < cy + ch then return self:choose() end
  if py >= h * z then return end
  local x, y = (px - left) / z + (self.camera or 0), py / z + top
  local best, least = nil, U.reach ^ 2
  for i, a in ipairs(self.areas) do
    local d = (a.x - x) ^ 2 + (a.y - y) ^ 2 - (i == self.cursor and 1 or 0) -- of two in one place the chosen one
    if d < least then
      best, least = i, d
    end
  end
  if best and best == self.cursor then return self:choose() end
  if best then
    x, y = self.areas[best].x, self.areas[best].y
  end
  self:send(x, y)
end

function M:draw()
  local lg, g, area = love.graphics, game(), self.areas[self.cursor or 0]
  local z, w, h, top, left = self:layout()
  local W = g.w * 8
  local fine = z * View.density()
  local want = self:aim(w)
  self.camera = self.camera
      and (math.abs(want - self.camera) < 0.5 and want or self.camera + (want - self.camera) * U.camera)
    or want
  local camera = math.floor(self.camera * fine + 0.5) / fine
  local sprite = App.content.menuSprite
  local function put(n, anim, x, y)
    local s = sprite(n)
    if s then G.fieldSprite(s, anim, self.t, x, y) end
  end

  Skin.background(self.t / 60)
  View.scissor(left, 0, w * z, h * z)
  lg.push()
  lg.translate(left - camera * z, -top * z)
  lg.scale(z)
  lg.setColor(1, 1, 1)
  lg.draw(G.picture(panel()), 0, 0)
  for i, a in ipairs(self.areas) do
    local m = g.marks[a.k]
    if m then put(m[1], m[2], a.x, a.y) end
    if i ~= self.cursor then put(g.area.sprite, 0, a.x, a.y) end
  end
  local goal = self.areas.goal
  if goal then put(g.quest.sprite, g.quest.anim, goal.x, goal.y) end
  local at = self.lit or { self.x, self.y }
  put(g.cursor.sprite, self.cursor and g.cursor.there or g.cursor.way, math.floor(at[1] + 0.5), math.floor(at[2] + 0.5))
  lg.pop()
  lg.push()
  lg.translate(left, 0)
  lg.scale(z)
  local bar = g.lines and sprite(g.lines.sprite) -- as wide as the DS screen, so it is repeated
  for x = 0, bar and w - 1 or -1, 256 do
    G.fieldSprite(bar, g.lines.anim, self.t, x + 128, 96, g.lines.share)
  end
  for _, a in ipairs(self.areas) do
    if a.boss then
      local b = U.boss
      lg.push()
      lg.scale(1 / z)
      BossMark.draw((a.x - camera + b.x) * z, (a.y - top + b.y) * z, b.w * z, b.h * z)
      lg.pop()
    end
  end
  if camera > 0.5 then put(g.arrows.sprite, g.arrows.left, U.arrow, math.floor(h / 2) + 0) end
  if camera < W - w - 0.5 then put(g.arrows.sprite, g.arrows.right, math.floor(w) - U.arrow, math.floor(h / 2)) end
  lg.pop()
  View.scissor()

  -- the picture of the area
  local cx, cy = self:card(z, w, left)
  if cx then
    local frame = Parts.get(CARD)
    lg.push()
    lg.translate(math.floor(cx * View.density()) / View.density(), cy)
    lg.scale(z)
    lg.setColor(1, 1, 1)
    lg.draw(G.picture(frame), 0, 0)
    local mx, my = U.card.x, U.card.y
    local p = area and area.picture and sprite(area.picture)
    if p then
      lg.setColor(1, 1, 1)
      G.fieldSprite(p, 0, self.t, mx, my)
    end
    if area and area.new then put(g.new.sprite, 0, mx + g.new.x, my + g.new.y) end
    lg.pop()
    if area.boss then
      local b = Gate.boss.at
      BossMark.draw(cx + (mx + b[1]) * z, cy + (my + b[2]) * z, b[3] * z, b[4] * z)
    end
  end

  -- name and species
  local y0, foot = h * z, View.h - C.footer
  local band = Parts.image("map.band", math.ceil(View.w / z), math.ceil((foot - y0) / z))
  lg.setColor(1, 1, 1)
  if band then lg.draw(band, 0, y0, 0, z, z) end
  local fonts, m = App.fonts, U.margin
  local size = math.max(18, g.species and 15 * z or 0)
  local gap = math.max(2, (foot - y0 - U.name - size) / 3)
  local ny, sy = y0 + gap, y0 + 2 * gap + U.name
  local hint = Skin.keys("primary", "choose", "secondary", "back")
  local hw = fonts.small:getWidth(hint)
  local words = T("gate.where")
  local ww = fonts.small:getWidth(words)
  local name, f = Layout.fit(area and area.name or "", View.w - 3 * m - ww, fonts.big, fonts.talk, fonts.normal)
  G.text(name, m, Layout.middle(ny, U.name, f), U.colours.name, f)
  G.text(words, View.w - m - ww, Layout.middle(ny, U.name, fonts.small), U.colours.words, fonts.small)
  local s, sf =
    Layout.fit(T("gate.species"), View.w - 2 * m - 6 - g.species.count * U.icon * z, fonts.small, fonts.tiny)
  G.text(s, m, Layout.middle(sy, size, sf), U.colours.words, sf)
  local sx = m + sf:getWidth(s) + 6
  lg.push()
  lg.translate(sx, sy + size / 2)
  lg.scale(z)
  for k = 0, g.species.count - 1 do
    put(
      g.species.sprite,
      math.floor((area and area.species or 0) / 2 ^ k) % 2 == 1 and k or g.species.none,
      8 + k * U.icon,
      8
    )
  end
  lg.pop()
  if sx + g.species.count * U.icon * z + hw + 2 * m <= View.w then
    G.text(hint, View.w - m - hw, Layout.middle(sy, size, fonts.small), U.colours.words, fonts.small)
  end
  Skin.footer(T("gate.map"))
  if self.question then self.question:draw() end
end

return M
