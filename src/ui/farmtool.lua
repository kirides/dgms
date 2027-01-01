-- The tool of a training in the hand of the player, who can use it on any Digimon of the farm (World DS: overlay 5,
-- 0x02290DF8). Mouse and finger carry it, keys and pad take it from one Digimon to the next. While one holds it, a bar
-- under each Digimon shows its stress: red with a cross when it is too tired for this training.
local App = require("src.app")
local G = require("src.gfx")
local Input = require("src.core.input")
local Layout = require("src.ui.layout")
local U = require("data.ui.farm").tool
local H = {}
H.__index = H

-- t: one of content.farm.trainings. x, y: where it comes from, in the view
function H.new(t, x, y) return setmetatable({ t = t, x = x, y = y, ticks = 0, stands = {} }, H) end

-- What the bar tells of m, 0 to 100: its stress, or where so many trainings a day are allowed those of today (`shows` =
-- "trained") or what is left of its strength for them ("strength")
function H.value(m)
  local cfg = App.content.game.farm
  if not cfg.tool.shows then return m.stress or 0 end
  local done = math.min(m.trained or 0, cfg.trainings_a_day)
  return 100 * (cfg.tool.shows == "strength" and cfg.trainings_a_day - done or done) / cfg.trainings_a_day
end

-- Can it not stand the training t any more?
function H.spent(m, t)
  local cfg = App.content.game.farm
  if cfg.trainings_a_day then return (m.trained or 0) >= cfg.trainings_a_day end
  return (m.stress or 0) + t.stress > cfg.maxStress
end

-- Px of the bar that are filled for 0 to 100, as measured in the originals
function H.filled(value)
  local less = App.content.game.farm.tool.shows == "trained" and 0 or 1
  return Layout.clamp(math.floor(24 * value / 100) - less, 0, 23)
end

-- What the bar of m shows: it glides to a new value, in World DS by 1 a tick, in the others by a pixel
function H:shown(m) return self.stands[m] or H.value(m) end

-- Is it red? That of the strength never is, it gets empty.
function H:tired(m)
  local cfg = App.content.game.farm
  if cfg.tool.shows == "strength" then return false end
  return self:shown(m) + (self.t.stress or 1) > (cfg.maxStress or 100)
end

-- One tick. all: the Digimon there
function H:glide(all)
  self.ticks = self.ticks + 1
  local by = App.content.game.farm.tool.shows and 4 or 1
  for _, m in ipairs(all) do
    local is, to = self:shown(m), H.value(m)
    self.stands[m] = is < to and math.min(to, is + by) or math.max(to, is - by)
  end
end

-- Keys lead again, until the mouse moves
function H:let() self.at = nil end

-- One tick of the hand. right: the island ends there, x, y: where the tool waits over the chosen Digimon, or nil.
-- Returns true while mouse or finger carry it, then self.at is where.
function H:move(right, x, y)
  local mx, my, _, touch = Input.stylus()
  local last = self.mouse
  self.mouse = mx and { mx, my } or nil
  if not mx or mx >= right then
    self.at = nil
  elseif touch or self.at or last and (last[1] ~= mx or last[2] ~= my) then
    self.at = self.mouse
  end
  if self.at then
    x, y = mx, my
  elseif not x then
    return false
  end
  local far = math.abs(x - self.x) + math.abs(y - self.y)
  self.held = self.at ~= nil and (self.held or far < U.near)
  local by = self.held and 1 or U.speed
  self.x, self.y = self.x + (x - self.x) * by, self.y + (y - self.y) * by
  return self.at ~= nil
end

-- How far the picture moves on in a tick because the tool is carried to its border
function H:scroll(right, bottom)
  if not self.at then return 0, 0 end
  local function way(v, size) return v < U.border and -U.scroll or v > size - U.border and U.scroll or 0 end
  return way(self.at[1], right), way(self.at[2], bottom)
end

-- The bar of m, with its feet at x, y; in px of the picture
function H:bar(m, x, y)
  local cfg, content = App.content.game.farm.tool, App.content
  local frame = content.menuSprite and content.menuSprite(cfg.bar)
  if not frame then return end
  local tired, lg = self:tired(m), love.graphics
  y = y + 3
  G.fieldSprite(frame, tired and 1 or 0, self.ticks, x, y)
  local wide = H.filled(self:shown(m))
  for i, c in ipairs(wide > 0 and (tired and U.tired or U.fresh) or {}) do
    lg.setColor(c[1] / 31, c[2] / 31, c[3] / 31)
    lg.rectangle("fill", x - 11, y + 1 + i, wide, 1)
  end
  lg.setColor(1, 1, 1)
end

function H:draw(zoom)
  local content, lg = App.content, love.graphics
  local sprite = content.menuSprite and content.menuSprite(self.t.icon or content.game.farm.tool.first + self.t.id)
  if not sprite then return end
  lg.push()
  lg.translate(self.x, self.y)
  lg.scale(zoom)
  G.fieldSprite(sprite, 0, self.ticks, 0, 0)
  lg.pop()
end

return H
