-- The map of the areas in Digimon World Dawn and Dusk: the cursor goes from one open area to the next, with its
-- picture, name and species. It takes the place of the talk box like src/ui/gate.lua, and answers the same. Pictures
-- come from the game (content.game.maps.gates.screen, parts map.*). WorldMap.new(areas), areas = { { k = number, name,
-- x, y = place on the map, picture = sprite, species = bits, new }, ..., goal = { x, y } where the quest leads to }
local App = require("src.app")
local View = require("src.core.view")
local G = require("src.gfx")
local Parts = require("src.ui.parts")
local Skin = require("src.ui.skin")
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
  local self = setmetatable({ areas = areas, cursor = 1, t = 0, before = Sound.playing() }, M)
  for i, a in ipairs(areas) do
    if a.k == g.home then self.cursor = i end
  end
  self.x, self.y = areas[self.cursor].x, areas[self.cursor].y
  self.from, self.left = { self.x, self.y }, 0
  self.order = {}
  for i in ipairs(areas) do
    self.order[i] = i
  end
  table.sort(self.order, function(a, b)
    local p, q = areas[a], areas[b]
    if p.x ~= q.x then return p.x < q.x end
    if p.y ~= q.y then return p.y < q.y end
    return a < b
  end)
  Sound.own = true
  if g.tune then Sound.music(g.tune) end
  return self
end

function M:tick()
  self.t = self.t + 1
  if self.left > 0 then
    self.left = self.left - 1
    local a, f = self.areas[self.cursor], (self.left / U.glide) ^ 2
    self.x, self.y = a.x + (self.from[1] - a.x) * f, a.y + (self.from[2] - a.y) * f
  end
end

function M:go(i)
  if not i or i == self.cursor then return end
  self.cursor, self.from, self.left = i, { self.x, self.y }, U.glide
  Sound.effect(game().sounds.move)
end

-- The nearest area in a direction; what lies beside it counts double. Left and right always find the next one, if there
-- is any.
function M:towards(dx, dy)
  local here, best, least = self.areas[self.cursor], nil, math.huge
  for i, a in ipairs(self.areas) do
    local x, y = a.x - here.x, a.y - here.y
    local ahead, beside = x * dx + y * dy, math.abs(x * dy) + math.abs(y * dx)
    if i ~= self.cursor and ahead > 0 and (beside <= 2 * ahead) and ahead + 2 * beside < least then
      best, least = i, ahead + 2 * beside
    end
  end
  if not best and dx ~= 0 then return self:next(dx, true) end
  return best
end

-- The next one from left to right, going round unless `stop`
function M:next(by, stop)
  local n = #self.order
  for at, i in ipairs(self.order) do
    if i == self.cursor then
      return stop and self.order[at + by] or not stop and self.order[(at - 1 + by) % n + 1] or nil
    end
  end
end

function M:done(answer)
  Sound.own = nil
  if answer == #self.areas and self.before then Sound.music(self.before) end -- staying: the tune of the place goes on
  return answer
end

function M:pressed(a)
  if a == "left" then
    self:go(self:towards(-1, 0))
  elseif a == "right" then
    self:go(self:towards(1, 0))
  elseif a == "up" then
    self:go(self:towards(0, -1))
  elseif a == "down" then
    self:go(self:towards(0, 1))
  elseif a == "tab_prev" then
    self:go(self:next(-1))
  elseif a == "tab_next" then
    self:go(self:next(1))
  elseif a == "secondary" then
    return self:done(#self.areas)
  elseif a == "primary" then
    return self:done(self.cursor - 1)
  end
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
-- Where the map wants to stand: with the chosen area in the middle of what the card with its picture leaves free. The
-- card is in the left corner, or in the right one where the map ends too early. Returns the first column to show and
-- whether the card is on the right.
function M:aim(w)
  local W, p, x = game().w * 8, Parts.get(CARD), self.areas[self.cursor].x
  local card = p and p.w + U.card.gap or 0
  local function clamp(v) return Layout.clamp(v, 0, W - w) end
  local want = clamp(x - (w + card) / 2)
  if x - want >= card + U.card.clear then return want, false end
  return clamp(x - (w - card) / 2), true
end

function M:card(z, w, left)
  local p, gap = Parts.get(CARD), U.card.gap
  if not p then return nil end
  local _, right = self:aim(w)
  return left + (right and w - gap - p.w or gap) * z, gap * z, p.w * z, p.h * z
end

function M:pointer(px, py)
  if py >= View.h - C.footer then
    if px < 84 then
      Sound.effect(game().sounds.back)
      return self:done(#self.areas)
    end
    return
  end
  local z, w, h, top, left = self:layout()
  local function enter()
    Sound.effect(game().sounds.ok)
    return self:done(self.cursor - 1)
  end
  local camera = self.camera or 0
  local cx, cy, cw, ch = self:card(z, w, left)
  if cx and px >= cx and px < cx + cw and py >= cy and py < cy + ch then return enter() end
  if py >= h * z then return end
  local x, y = (px - left) / z + camera, py / z + top
  local best, least = nil, U.reach ^ 2
  for i, a in ipairs(self.areas) do
    local d = (a.x - x) ^ 2 + (a.y - y) ^ 2 - (i == self.cursor and 1 or 0) -- of two in one place the chosen one
    if d < least then
      best, least = i, d
    end
  end
  if best == self.cursor then return enter() end
  self:go(best)
end

function M:draw()
  local lg, g, area = love.graphics, game(), self.areas[self.cursor]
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
    if i ~= self.cursor or self.left > 0 then put(g.area.sprite, 0, a.x, a.y) end
  end
  local goal = self.areas.goal
  if goal then put(g.quest.sprite, g.quest.anim, goal.x, goal.y) end
  put(
    g.cursor.sprite,
    self.left > 0 and g.cursor.way or g.cursor.there,
    math.floor(self.x + 0.5),
    math.floor(self.y + 0.5)
  )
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
    local p = area.picture and sprite(area.picture)
    if p then
      lg.setColor(1, 1, 1)
      G.fieldSprite(p, 0, self.t, mx, my)
    end
    if area.new then put(g.new.sprite, 0, mx + g.new.x, my + g.new.y) end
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
  local name, f = Layout.fit(area.name, View.w - 3 * m - ww, fonts.big, fonts.talk, fonts.normal)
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
    put(g.species.sprite, math.floor((area.species or 0) / 2 ^ k) % 2 == 1 and k or g.species.none, 8 + k * U.icon, 8)
  end
  lg.pop()
  if sx + g.species.count * U.icon * z + hw + 2 * m <= View.w then
    G.text(hint, View.w - m - hw, Layout.middle(sy, size, fonts.small), U.colours.words, fonts.small)
  end
  Skin.footer(T("gate.map"))
end

return M
