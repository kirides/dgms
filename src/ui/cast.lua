-- A skill being used: its pictures over the targets and its sounds. The script comes from content.skillFx
-- (src/rom/skillfx.lua); without one Cast.new answers nil and the battle goes on at once.
local App = require("src.app")
local Cache = require("src.cache")
local G = require("src.gfx")
local Settings = require("src.settings")
local Sound = require("src.sound")
local Num = require("src.num")
local SkillFx = require("src.rom.skillfx")
local lg = love.graphics

local Cast = {}
Cast.__index = Cast
local TICK = 1 / 60
local images = Cache.images(60, function() return 4 * 2 ^ 20 end) -- "id:n" -> image, false for none
local rows = setmetatable({}, { __mode = "k" }) -- quads for each line of a picture that sways

local function picture(fx, id, n)
  local key = id .. ":" .. n
  local image = images:get(key)
  if image == nil then
    local p = fx.picture(id, n)
    image = images:put(key, p and G.compact(love.image.newImageData(p.w, p.h, "rgba8", p.rgba)) or false)
    if image then image:setFilter("nearest", "nearest") end
  end
  return image or nil
end

Cast.picture = picture
function Cast.reset() images:clear() end

-- onParty: the targets stand on the party's side
function Cast.new(skill, onParty)
  local fx = App.content and App.content.skillFx
  local line = Settings.pictures and fx and skill.id and fx.timeline(skill.id, onParty)
  if not line or line.length == 0 then return nil end
  return setmetatable({ fx = fx, line = line, t = 0, played = 0 }, Cast)
end

-- Answers true when it is over.
function Cast:update(dt)
  self.t = self.t + dt / TICK
  while self.line.effects[self.played + 1] and self.line.effects[self.played + 1].at <= self.t do
    self.played = self.played + 1
    Sound.effect(self.line.effects[self.played].n)
  end
  return self.t >= self.line.length
end

-- How dark it is behind the pictures, 0 to 1
function Cast:dark()
  local now = 0
  for _, d in ipairs(self.line.dims) do
    if d.at <= self.t then
      local done = d.ticks > 0 and math.min(1, (self.t - d.at) / d.ticks) or 1
      now = -(d.from + (d.level - d.from) * done) / (self.line.depth or 16)
    end
  end
  return Num.clamp(now, 0, 1)
end

-- How far the pictures of a layer stand off now
function Cast:moved(layer)
  local x, y = 0, 0
  for _, m in ipairs(layer and self.line.moves[layer] or {}) do
    if m.at <= self.t then
      x, y = m.x, m.y
    end
  end
  return x, y
end

-- How far line y of what fills the screen stands off now: a wave of 120 lines runs through it (0x0208D4B0)
function Cast:sway(y)
  local w = self.line.wave
  local t = w and self.t - w.at or -1
  if t < 0 or w.over and self.t >= w.over then return 0 end
  return math.floor(w.by * math.sin((y + 1 + math.floor(t) * w.speed) * math.pi / 60))
end

-- The frame of a sequence `ticks` after its start. over: how long it is seen, where the first picture of each round
-- stays a tick longer and so does the very last one, see src/rom/skillfx.lua
function Cast.frame(seq, ticks, times, over)
  if over and seq.ticks > 0 then
    if ticks < 0 or ticks >= over then return nil end
    ticks = ticks == over - 1 and seq.ticks - 1 or math.max(0, math.floor(ticks) % (seq.ticks + 1) - 1)
    times = 1
  end
  if ticks < 0 or seq.ticks <= 0 or ticks >= seq.ticks * times then return nil end
  ticks = ticks % seq.ticks
  for _, f in ipairs(seq.frames) do
    if ticks < f.ticks then return f end
    ticks = ticks - f.ticks
  end
end

-- places: the middle of each target, { x, y }. A picture that comes once per target goes to one each; the others stand
-- where the script puts them around the middle of all, up or down with the line the targets stand on. The original has
-- fixed places for five on one height, here the targets stand closer or further apart.
-- area: { x, y, w, h } that a picture as large as the screen fills, behind the others
function Cast:draw(places, zoom, area)
  local mx, my = 0, 0
  for _, p in ipairs(places) do
    mx, my = mx + p[1] / #places, my + p[2] / #places
  end
  for _, s in ipairs(self.line.shows) do
    if s.whole then self:fill(s, area) end
  end
  for _, s in ipairs(self.line.shows) do
    local w = s.sprite and 0 or 4 * (self.fx.sequence(s.id) or { w = 0 }).w -- half its width
    if s.whole then -- drawn already
    elseif s.columns == 1 then
      self:show(s, mx, my + Cast.slope(places, (s.x + w - self.line.x) * zoom), zoom)
    elseif places[s.column] then
      local p = places[s.column]
      self:show(s, p[1] - (s.x + w - self.line.x) * zoom, p[2], zoom)
    end
  end
  lg.setColor(1, 1, 1)
end

-- How much lower the line through the first and the last target is, dx from its middle.
function Cast.slope(places, dx)
  local a, b = places[1], places[#places]
  local wide = #places > 1 and b[1] - a[1] or 0
  if wide <= 0 then return 0 end
  return Num.clamp(dx / wide, -0.5, 0.5) * (b[2] - a[2])
end

-- eva / 16 of the picture and evb / 16 of what lies behind it, as the console mixes them: light where both are strong
function Cast:mix(layer)
  local eva, evb = SkillFx.mixed(self.line, self.t, self.fx.sequence, layer)
  local a = math.min(1, eva / 16)
  lg.setBlendMode("alpha", "premultiplied")
  lg.setColor(a, a, a, 1 - math.min(1, evb / 16))
end

-- What fills the screen lies on a layer that is not mixed with the background (0x3B44 and 0x3156 in BLDCNT)
function Cast:fill(s, area)
  local t = self.t - s.at
  local f = area and Cast.frame(self.fx.sequence(s.id), t, s.times, s.over)
  local im = f and picture(self.fx, s.id, f.n)
  if not im then return end
  lg.setColor(1, 1, 1)
  local w, h = im:getDimensions()
  local wide, high = area[3] / w, area[4] / h
  if not self.line.wave or self.t < self.line.wave.at then
    lg.draw(im, area[1], area[2], 0, wide, high)
    return
  end
  -- line by line; what leaves on one side comes in on the other
  rows[im] = rows[im] or {}
  for y = 0, h - 1 do
    -- two, since the drawing may look at them later
    local q = rows[im][y] or { lg.newQuad(0, y, w, 1, w, h), lg.newQuad(0, y, 1, 1, w, h) }
    rows[im][y] = q
    local x = -self:sway(y)
    q[1]:setViewport(math.max(0, -x), y, w - math.abs(x), 1)
    lg.draw(im, q[1], area[1] + math.max(0, x) * wide, area[2] + y * high, 0, wide, high)
    if x ~= 0 then
      q[2]:setViewport(x > 0 and w - x or 0, y, math.abs(x), 1)
      lg.draw(im, q[2], area[1] + (x > 0 and 0 or w + x) * wide, area[2] + y * high, 0, wide, high)
    end
  end
end

function Cast:show(s, x, y, zoom)
  local t = self.t - s.at
  if t < 0 or t >= (s.over or s.ticks * s.times) then return end
  local ox, oy = self:moved(s.layer)
  x, y = math.floor(x + (s.x + ox - self.line.x) * zoom), math.floor(y + (s.y + oy - self.line.y) * zoom)
  if s.sprite then
    lg.push()
    lg.translate(x, y)
    lg.scale(zoom)
    G.fieldSprite(self.fx.sprite(s.id), 0, t, 0, 0)
    lg.pop()
    return
  end
  local f = Cast.frame(self.fx.sequence(s.id), t, s.times, s.over)
  local im = f and picture(self.fx, s.id, f.n)
  if im then
    self:mix(s.layer)
    lg.draw(im, x, y, 0, zoom, zoom)
    lg.setBlendMode("alpha")
  end
end

return Cast
