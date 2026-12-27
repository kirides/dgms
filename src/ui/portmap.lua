-- The world map of Lost Evolution, on which one flies from DigiPort to DigiPort: the map, and beside or above it the
-- page about the chosen port with its picture, the species living there and a remark of the partner. It takes the place
-- of the talk box and answers like src/ui/worldmap.lua, whose keys it has. PortMap.new(areas), areas = { { k, name,
-- about, x, y, picture = sprite, species = bits, new, unknown = it can be seen but not chosen }, ..., second = which of
-- the two maps, goal = { x, y } where the quest leads to, page = content.ports }
local App = require("src.app")
local View = require("src.core.view")
local G = require("src.gfx")
local Skin = require("src.ui.skin")
local Layout = require("src.ui.layout")
local Sound = require("src.sound")
local T = require("src.lang").text
local U = require("data.ui.portmap")
local C = require("data.ui.skin")
local WorldMap = require("src.ui.worldmap")

local M = setmetatable({}, { __index = WorldMap })
M.__index = M

local function page() return App.content.ports end
local function screen() return page().cfg.screen end

function M.fits(areas) return #areas > 0 and areas.ports ~= nil and page() ~= nil and App.content.battleParts ~= nil end

function M.new(areas)
  local self = setmetatable({ areas = areas, cursor = 1, t = 0, before = Sound.playing() }, M)
  self.x, self.y = areas[1].x, areas[1].y
  self.from, self.left, self.heading = { self.x, self.y }, 0, "right"
  self.order = {}
  for i in ipairs(areas) do
    self.order[i] = i
  end
  -- Up and down count more here: the map is high
  table.sort(self.order, function(a, b)
    local p, q = areas[a], areas[b]
    if p.y ~= q.y then return p.y < q.y end
    if p.x ~= q.x then return p.x < q.x end
    return a < b
  end)
  Sound.own = true
  Sound.music(screen().tune)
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
  local x = self.areas[i].x - self.x
  if x ~= 0 then self.heading = x > 0 and "right" or "left" end
  self.cursor, self.from, self.left = i, { self.x, self.y }, U.glide
  Sound.menu("move")
end

-- The nearest port in a direction; what lies beside it counts double
local function nearest(self, dx, dy)
  local here, best, least = self.areas[self.cursor], nil, math.huge
  for i, a in ipairs(self.areas) do
    local x, y = a.x - here.x, a.y - here.y
    local ahead, beside = x * dx + y * dy, math.abs(x * dy) + math.abs(y * dx)
    if i ~= self.cursor and ahead > 0 and (beside <= 2 * ahead) and ahead + 2 * beside < least then
      best, least = i, ahead + 2 * beside
    end
  end
  return best
end

-- The next one from top to bottom, going round unless `stop`
function M:next(by, stop)
  local n = #self.order
  for at, i in ipairs(self.order) do
    if i == self.cursor then
      return stop and self.order[at + by] or not stop and self.order[(at - 1 + by) % n + 1] or nil
    end
  end
end

-- Up and down always find the next port, if there is any
function M:towards(dx, dy)
  local i = nearest(self, dx, dy)
  if i or dy == 0 then return i end
  return self:next(dy, true)
end

-- Where everything is: { z = zoom, map = { x, y, w, h }, page = { x, y } }, x, y, w, h in px of the view. Side by side or
-- one above the other, whichever is larger.
function M:layout()
  local g = screen()
  local W, H, pw, ph = View.w, View.h - C.footer, g.size[1], g.size[2]
  local side, tall = View.mapZoom(g.w + pw + U.gap, ph, W, H), View.mapZoom(pw, ph + U.least, W, H)
  if side >= tall then
    local z = side
    local x = math.floor((W - (g.w + pw + U.gap) * z) / 2)
    local h = math.min(H, g.h * z)
    return {
      z = z,
      map = { x = x, y = 0, w = g.w * z, h = h },
      page = { x = x + (g.w + U.gap) * z, y = math.floor((H - ph * z) / 2) },
    }
  end
  local z = tall
  local x = math.floor((W - pw * z) / 2)
  return { z = z, map = { x = x, y = ph * z, w = g.w * z, h = H - ph * z }, page = { x = x, y = 0 } }
end

-- The first row of the map that is seen: the pointer and the port below it stay in the middle
function M:aim(l)
  local h = l.map.h / l.z
  return Layout.clamp(self.areas[self.cursor].y - 10 - h / 2, 0, math.max(0, screen().h - h))
end

function M:choose(a)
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

function M:pressed(a)
  local answer = self:choose(a)
  if answer then Sound.menu(answer == #self.areas and "back" or "ok") end
  return answer
end

function M:pointer(px, py)
  if py >= View.h - C.footer then return px < 84 and self:pressed("secondary") or nil end
  local l, g = self:layout(), screen()
  local z, m, p = l.z, l.map, l.page
  if px >= p.x and px < p.x + g.size[1] * z and py >= p.y and py < p.y + g.size[2] * z then
    return self:pressed("primary")
  end
  if px < m.x or px >= m.x + m.w or py < m.y or py >= m.y + m.h then return end
  local x, y = (px - m.x) / z, (py - m.y) / z + (self.camera or 0)
  local best, least = nil, U.reach ^ 2
  for i, a in ipairs(self.areas) do
    local d = (a.x - x) ^ 2 + (a.y - y) ^ 2 - (i == self.cursor and 1 or 0)
    if d < least then
      best, least = i, d
    end
  end
  if best == self.cursor then return self:pressed("primary") end
  self:go(best)
end

-- What stands on the map and on the page, in px of the pictures; f(sprite, movement, x, y)
function M:things(f)
  local g, a = screen(), self.areas
  for _, p in ipairs(a.unknown or {}) do
    f(g.port.sprite, g.port.unknown, p.x, p.y)
  end
  for i, p in ipairs(a) do
    f(g.port.sprite, i == self.cursor and self.left == 0 and g.port.chosen or g.port.known, p.x, p.y)
  end
  if a.goal then f(g.goal.sprite, 0, a.goal.x, a.goal.y) end
  f(g.cursor.sprite, g.cursor[self.heading], math.floor(self.x + 0.5), math.floor(self.y + 0.5))
end

local function words(text, box, l, colour, align, ...)
  local z, x, y = l.z, l.page.x + box.x * l.z, l.page.y + box.y * l.z
  local s, font = Layout.fit(text, box.w * z, ...)
  if align == "center" then x = x + (box.w * z - font:getWidth(s)) / 2 end
  G.text(s, math.floor(x), Layout.middle(y, box.h * z, font), colour, font)
end

function M:drawPage(l)
  local lg, g, a, fonts = love.graphics, screen(), self.areas[self.cursor], App.fonts
  local panel, sprite = App.content.battleParts.panel, App.content.menuSprite
  local z = l.z
  local function put(n, anim, x, y)
    local s = sprite(n)
    if s then G.fieldSprite(s, anim, self.t, x, y) end
  end
  lg.push()
  lg.translate(l.page.x, l.page.y)
  lg.scale(z)
  lg.setColor(1, 1, 1)
  lg.draw(G.picture(panel(g.board)), 0, 0)
  local title = T("gate.map")
  if title == g.title.word then put(g.title.sprite, 0, g.title.at[1], g.title.at[2]) end
  if a.picture then put(a.picture, 0, g.photo.x, g.photo.y) end
  for k, at in ipairs(g.species) do
    if math.floor((a.species or 0) / 2 ^ (k - 1)) % 2 == 1 then put(g.species.sprite, k - 1, at[1], at[2]) end
  end
  if a.new then put(g.new.sprite, 0, g.new.x, g.new.y) end
  put(g.face.sprite, 0, g.face.x, g.face.y)
  lg.pop()
  if title ~= g.title.word then
    words(title, g.title, l, U.colours.words, "center", fonts.big, fonts.talk, fonts.normal)
  end
  words(a.name, g.name, l, U.colours.name, "center", fonts.big, fonts.talk, fonts.normal, fonts.small)
  words(page().words.species, g.living, l, U.colours.words, "left", fonts.talk, fonts.normal, fonts.small, fonts.tiny)
  local r, font = g.remark, fonts.tiny
  for _, f in ipairs({ fonts.talk, fonts.normal, fonts.small }) do
    local _, lines = f:getWrap(a.about, r.w * z)
    if #lines * f:getHeight() <= r.h * z then
      font = f
      break
    end
  end
  local _, lines = font:getWrap(a.about, r.w * z)
  lg.setFont(font)
  lg.setColor(U.colours.remark)
  local h = font:getHeight()
  local y = l.page.y + r.y * z + math.max(0, (r.h * z - #lines * h) / 2)
  for i, line in ipairs(lines) do
    lg.print(line, math.floor(l.page.x + r.x * z), math.floor(y + (i - 1) * h))
  end
end

function M:draw()
  local lg, g, l = love.graphics, screen(), self:layout()
  local panel, sprite = App.content.battleParts.panel, App.content.menuSprite
  local z, m = l.z, l.map
  local fine = z * View.density()
  local want = self:aim(l)
  self.camera = self.camera
      and (math.abs(want - self.camera) < 0.5 and want or self.camera + (want - self.camera) * U.camera)
    or want
  local camera = math.floor(self.camera * fine + 0.5) / fine
  local function put(n, anim, x, y)
    local s = sprite(n)
    if s then G.fieldSprite(s, anim, self.t, x, y) end
  end

  lg.setColor(1, 1, 1)
  local ground = G.picture(panel(g.ground))
  for y = 0, math.ceil((View.h - C.footer) / (192 * z)) - 1 do
    for x = 0, math.ceil(View.w / (256 * z)) - 1 do
      lg.draw(ground, x * 256 * z, y * 192 * z, 0, z, z)
    end
  end
  View.scissor(m.x, m.y, m.w, m.h)
  lg.push()
  lg.translate(m.x, m.y - camera * z)
  lg.scale(z)
  for _, n in ipairs(g.maps[self.areas.second and 2 or 1]) do
    lg.draw(G.picture(panel(n)), 0, 0)
  end
  self:things(put)
  local h = m.h / z
  if camera > 0.5 then put(g.arrows.sprite, g.arrows.up, g.arrows.x, camera + g.arrows[1]) end
  if camera < g.h - h - 0.5 then put(g.arrows.sprite, g.arrows.down, g.arrows.x, camera + h - g.arrows[2]) end
  lg.pop()
  View.scissor()
  self:drawPage(l)
  Skin.footer(T("gate.map"))
  Skin.hint(Skin.keys("primary", "choose", "secondary", "back"))
end

return M
