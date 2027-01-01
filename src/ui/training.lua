-- The small scene when a Digimon has trained (Dawn, Dusk: overlay 6, 0x02293D34 and 0x0229453C; World DS: overlay 5,
-- 0x022901DC): a bubble over it tells when it went wrong, came to nothing or went very well; then the picture of the
-- training plays at it, and the points it got hop over it. In World DS there is only the bubble for nothing. In Lost
-- Evolution (0x022496A0) the picture plays first, whatever comes out of it, and after `lead` ticks the bubble, the
-- points and the words come together.
local App = require("src.app")
local G = require("src.gfx")
local Sound = require("src.sound")
local Sprites = require("src.rom.fieldsprites")
local S = {}
S.__index = S

local Frames = require("data.games.frames")
local E, PLUS, MINUS = Frames.emotes, Frames.digits.plus, Frames.digits.minus
-- the bubble by outcome; ticks it stays; tick of its sound
local BUBBLE, STAYS, CHIME = { E.dots, E.drop, nil, E.exclamation }, 40, 3
-- the points: px above the feet, px and ticks from one digit to the next, ticks at rest
local UP, WIDE, LATER, REST = 32, 11, 10, 60
-- up to twice as high as it gets, ticks
local HOPS = { { 60, 20 }, { 30, 10 }, { 15, 6 }, { 8, 6 }, { 4, 6 }, { 2, 6 } }
local AIR = 0
for _, h in ipairs(HOPS) do
  AIR = AIR + h[2]
end

-- How far a digit is above its place after so many ticks
function S.hop(t)
  for _, h in ipairs(HOPS) do
    if t < h[2] then
      local u = t / h[2]
      return 2 * u * (1 - u) * h[1]
    end
    t = t - h[2]
  end
  return 0
end

-- The digits of a number: { { picture, x from the middle, tick it starts at }, ... }, from the last one on, then the
-- sign
function S.digits(value)
  local out, n = {}, math.min(9999, math.abs(value))
  local half = math.floor((#tostring(n) + 1) * WIDE / 2)
  repeat
    out[#out + 1] = { n % 10, half - WIDE * #out, LATER * #out }
    n = math.floor(n / 10)
  until n == 0
  out[#out + 1] = { value < 0 and MINUS or PLUS, half - WIDE * #out, LATER * #out }
  return out
end

-- m has done the training t of content.farm.trainings with this outcome. nil when the game has no such scenes.
function S.new(m, t, outcome)
  local cfg, content = App.content.game.farm.scene, App.content
  if not (cfg and t.show and content.menuSprite) then return nil end
  local self =
    setmetatable({ m = m, t = 0, cfg = cfg, bubble = content.emotes and BUBBLE[outcome], chime = outcome == 4 }, S)
  self.from = cfg.lead or self.bubble and (cfg.bubble or STAYS) or 0
  self.result = cfg.results and cfg.results[outcome]
  local long = 0
  if outcome > 2 or cfg.lead then
    self.sprite, self.show = content.menuSprite(t.show.picture), t.show
    local list = self.sprite and self.sprite.anims[0]
    self.plays = list and list.length or 0
    long = cfg.lead and STAYS or self.plays
  end
  if outcome ~= 2 then
    self.points = S.digits(t.effect.values and t.effect.values[outcome] or t.effect.value)
    long = math.max(long, AIR + REST)
  end
  if cfg.lead then self.chime = false end
  self.ends = self.from + long
  if outcome == 2 and cfg.fails then self.ends = cfg.fails end
  if outcome > 2 and cfg.words then self.ends = math.max(self.ends, cfg.words) end
  return self
end

-- Can the words about it be closed, though the picture may still play?
function S:free() return self.cfg.words ~= nil and self.t >= self.cfg.words end

-- Is it time for the words about it?
function S:told() return not self.cfg.lead or self.t >= self.cfg.lead end

-- One tick. Returns true once it is over.
function S:step()
  self.t = self.t + 1
  if self.chime and self.t == CHIME then Sound.effect(self.cfg.sound) end
  if self.show and self.t == (self.cfg.lead and 1 or self.from + 1) then Sound.effect(self.show.sound) end
  if self.result and self.t == self.from then Sound.effect(self.result) end
  return self.t > self.ends
end

-- x, y: the feet of the Digimon
function S:draw(x, y)
  local t, lead = self.t - self.from, self.cfg.lead
  if t < 0 and not lead then return G.fieldSprite(App.content.emotes, self.bubble, self.t, x, y - UP) end
  local plays = lead and self.t or t
  if self.sprite and plays < self.plays then
    local id, up = App.content.species[self.m.id].walker, 0
    local own = id and App.content.fieldSprite and App.content.fieldSprite(id)
    local f = own and self.show.at > 0 and Sprites.at(own, Frames.walker.stand, 0)
    -- at the feet, in the middle or at the head
    if f then up = Sprites.height(own, f) / (self.show.at == 1 and 2 or 1) end
    G.fieldSprite(self.sprite, 0, plays, x, y - math.floor(up))
  end
  local digits = self.points and App.content.menuSprite(self.cfg.digits)
  for _, d in ipairs(digits and self.points or {}) do
    local own = t - d[3]
    if own >= 0 and t < AIR + REST then
      G.fieldSprite(digits, d[1], own, x + d[2], y - UP - math.floor(S.hop(own) + 0.5))
    end
  end
  if lead and self.bubble and t >= 0 and t < STAYS then G.fieldSprite(App.content.emotes, self.bubble, t, x, y - UP) end
end

return S
