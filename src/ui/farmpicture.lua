-- The picture of a farm with the Digimon and goods on it, for the farm screen and for the small view in the field.
local App = require("src.app")
local G = require("src.gfx")
local Layers = require("src.ui.layers")
local Farm = require("src.farm")
local Land = require("src.land")
local Landview = require("src.ui.landview")
local Settings = require("src.settings")
local U = require("data.ui.farm")
local P = {}

-- Number of the picture of farm i
function P.number(i)
  local f = App.state.farms[i]
  return App.content.farm.types[f.type].picture[f.picture or 1] -- games taken over from a save of Dawn or Dusk had none
end

-- The picture n and the places on it { digimon = { { x, y }, ... }, goods = ... }; nil when there is none
-- small: for the small view. Where a resource pack has it in 3D, that is loaded too.
function P.load(n, small)
  local map = App.content.maps.picture and App.content.maps.picture(n)
  if map then
    Layers.prepare(map)
    map.farm, map.small = n, small
    P.land(map)
  end
  return map, App.content.farm.maps[n]
end

-- The farm in 3D as the settings want it now, or nil: its parts, and where the picture lies in them
function P.land(map)
  local area = Land.farm(App.content, map.farm)
  local detail = Settings.lands
  if map.small and detail == "high" then detail = "medium" end
  local all = map.land
  if all and not (area == all.area and detail == all.detail) then
    if area or not Landview.STAYS then
      Landview.release(all)
      map.land = nil
    end
    all = nil
  end
  if not area then return nil end
  if not all then
    all = Landview.still(area, detail)
    map.land = all
  end
  return all, area.farms[map.farm]
end

-- Its images, freed at once and not when Lua gets to it
function P.free(map)
  Landview.release(map.land)
  map.land = nil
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

local figures = setmetatable({}, { __mode = "k" }) -- of a Digimon, for its model
local function one(s, x, y, ticks, model)
  local content, any = App.content, false
  if s.m then
    local id = content.species[s.m.id].walker
    local sp = id and content.fieldSprite and content.fieldSprite(id)
    if sp and model then
      local o, dir = figures[s.m] or {}, s.dir or 7
      figures[s.m] = o
      o.number, o.sprite, o.dir, o.walking = id, sp, dir % 8, dir >= 8
      if model(o, x, y, ticks / 60) then return end
    end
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

-- stand, model: see Landview.farm
local function everyone(spots, cx, cy, ticks, below, above, stand, model)
  table.sort(spots, further)
  for _, s in ipairs(spots) do
    if s.at then
      local x, y = s.at[1] - cx, s.at[2] - cy
      if stand then stand(x, y) end
      if below then below(s, x, y) end
      if s.draw then
        s.draw(x, y, model)
      else
        one(s, x, y, ticks, model)
      end
      if above then
        if stand then stand() end
        above(s, x, y)
      end
    end
  end
  love.graphics.setColor(1, 1, 1)
end

-- Draws the map from its point cx, cy on, with the spots from back to front; a spot can have a draw(x, y, model), a depth
-- and, for goods, an alpha of its own. below(s, x, y), above(s, x, y): more to draw for one. For 3D, w, h: so much of it is
-- seen, and fine: so many px of the canvas are one of it.
function P.draw(map, spots, cx, cy, ticks, below, above, w, h, fine)
  local land, at
  if w then
    land, at = P.land(map)
  end
  if land then
    local canvas = Landview.farm(land, at, cx, cy, w, h, fine, function(stand, model)
      everyone(spots, cx, cy, ticks, below, above, stand, model)
    end)
    if canvas then
      love.graphics.setColor(1, 1, 1)
      love.graphics.setBlendMode("replace", "premultiplied")
      love.graphics.draw(canvas, 0, 0, 0, 1 / fine, 1 / fine)
      love.graphics.setBlendMode("alpha")
      return
    end
  end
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
