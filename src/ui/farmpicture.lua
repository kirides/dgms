-- The picture of a farm with the Digimon and goods on it, for the farm screen and for the small view in the field.
local App = require("src.app")
local G = require("src.gfx")
local Layers = require("src.ui.layers")
local Farm = require("src.farm")
local U = require("data.ui.farm")
local P = {}

-- Number of the picture of farm i
function P.number(i)
  local f = App.state.farms[i]
  return App.content.farm.types[f.type].picture[f.picture or 1] -- games taken over from a save of Dawn or Dusk had none
end

-- The picture n and the places on it { digimon = { { x, y }, ... }, goods = ... }; nil when there is none
function P.load(n)
  local map = App.content.maps.picture and App.content.maps.picture(n)
  if map then Layers.prepare(map) end
  return map, App.content.farm.maps[n]
end

-- Its images, freed at once and not when Lua gets to it
function P.free(map)
  for _, l in ipairs(map.layers) do
    for _, image in ipairs({ l.image or l.numbers, l.strip }) do
      image:release()
    end
  end
end

-- Who and what stands there: { { at = place or nil, m = Digimon or good = good }, ... }
function P.spots(i, places)
  local out = {}
  for k, m in ipairs(Farm.digimon(App.state, i)) do
    out[#out + 1] = { at = places.digimon[k], m = m }
  end
  for _, g in ipairs(Farm.goods(App.state, i)) do
    out[#out + 1] = { at = places.goods[g.place], good = g }
  end
  return out
end

-- Reads the pictures of a spot now
function P.ready(s)
  local content = App.content
  if s.m then
    local id = content.species[s.m.id].walker
    local sp = id and content.fieldSprite and content.fieldSprite(id)
    if not sp and content.sprite then content.sprite(s.m.id) end
    return
  end
  for _, id in pairs(content.farm.goods[s.good.kind].levels[s.good.level].sprites) do
    if content.fieldSprite then content.fieldSprite(id) end
  end
end

local function one(s, x, y, ticks)
  local content, any = App.content, false
  if s.m then
    local id = content.species[s.m.id].walker
    local sp = id and content.fieldSprite and content.fieldSprite(id)
    if sp then
      G.fieldSprite(sp, s.dir or 7, ticks, x, y)
    else
      G.digimon(content, s.m.id, x, y, U.character)
    end
    return
  end
  for _, id in pairs(content.farm.goods[s.good.kind].levels[s.good.level].sprites) do
    local sp = content.fieldSprite and content.fieldSprite(id)
    if sp then
      any = true
      G.fieldSprite(sp, 0, ticks, x, y, s.alpha)
    end
  end
  if not any then
    love.graphics.setColor(0.75, 0.55, 0.3, s.alpha)
    love.graphics.rectangle("fill", x - 8, y - 14, 16, 14, 2, 2)
  end
end

local function further(a, b)
  if (a.depth or 0) ~= (b.depth or 0) then return (a.depth or 0) < (b.depth or 0) end
  return (a.at and a.at[2] or 0) < (b.at and b.at[2] or 0)
end

local function everyone(spots, cx, cy, ticks, below, above)
  table.sort(spots, further)
  for _, s in ipairs(spots) do
    if s.at then
      local x, y = s.at[1] - cx, s.at[2] - cy
      if below then below(s, x, y) end
      if s.draw then
        s.draw(x, y)
      else
        one(s, x, y, ticks)
      end
      if above then above(s, x, y) end
    end
  end
  love.graphics.setColor(1, 1, 1)
end

-- Draws the map from its point cx, cy on, with the spots from back to front; a spot can have a draw(x, y), a depth and,
-- for goods, an alpha of its own. below(s, x, y), above(s, x, y): more to draw for one.
function P.draw(map, spots, cx, cy, ticks, below, above)
  local drawn = false
  Layers.turn(map, ticks)
  for _, l in ipairs(map.layers) do
    if map.spriteOver == false and l.name == "b" and not drawn then
      everyone(spots, cx, cy, ticks, below, above)
      drawn = true
    end
    Layers.draw(l, -cx, -cy)
  end
  if not drawn then everyone(spots, cx, cy, ticks, below, above) end
end

return P
