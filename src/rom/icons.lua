-- Small pictures of the menus, each { w, h, rgba } with nothing but what is seen of it. The games have one picture for
-- every sort of item, not for every item (Digimon World DS 0x020A1318, Dawn 0x02245290 in overlay 2), and one for every
-- training. A farm good looks as it does on the farm.
-- cfg = game.icons: { items = { [category] = PART }, trainings = the first training's sprite, where they have no .icon,
-- elements = { [e] = PART }, race = sprite } PART = number of a menu sprite, or { number, animation, tick }.
local Sprites = require("src.rom.fieldsprites")
local M = {}

-- Row by row, the visible part of a picture; nil when nothing is seen. fixed: keeps the size
function M.crop(w, h, rgba, fixed)
  local x1, y1, x2, y2 = w, nil, -1, nil
  for y = 0, h - 1 do
    for x = 0, w - 1 do
      if rgba:byte((y * w + x) * 4 + 4) > 0 then
        x1, x2, y1, y2 = math.min(x1, x), math.max(x2, x), y1 or y, y
      end
    end
  end
  if not y1 then return nil end
  if fixed or (x1 == 0 and y1 == 0 and x2 == w - 1 and y2 == h - 1) then
    return { w = w, h = h, rgba = rgba, x = 0, y = 0 }
  end
  local rows = {}
  for y = y1, y2 do
    rows[#rows + 1] = rgba:sub((y * w + x1) * 4 + 1, (y * w + x2) * 4 + 4)
  end
  return { w = x2 - x1 + 1, h = y2 - y1 + 1, rgba = table.concat(rows), x = x1, y = y1 }
end

-- One picture of an animated sprite, mirrored where the game mirrors it
function M.frame(sp, anim, tick)
  local f = sp and Sprites.at(sp, anim or 0, tick or 0)
  if not f then return nil end
  local size = sp.w * sp.h * 4
  local rgba = sp.rgba:sub(f.frame * size + 1, (f.frame + 1) * size)
  if #rgba < size then return nil end
  if f.flip then
    local px = {}
    for y = 0, sp.h - 1 do
      for x = sp.w - 1, 0, -1 do
        local i = (y * sp.w + x) * 4
        px[#px + 1] = rgba:sub(i + 1, i + 4)
      end
    end
    rgba = table.concat(px)
  end
  return M.crop(sp.w, sp.h, rgba)
end

-- Adds itemIcon(id), categoryIcon("weapon"), goodIcon(kind, level), trainingIcon(id), elementIcon(element),
-- raceIcon(race) to the content; the same table for the same picture every time.
function M.add(content, cfg)
  if not (cfg and content.menuSprite) then return end
  local made = {}
  local function part(p)
    if not p then return nil end
    local n, anim, tick = p, 0, 0
    if type(p) == "table" then
      n, anim, tick = p[1], p[2] or 0, p[3] or 0
    end
    local key = n * 65536 + anim * 256 + tick
    if made[key] == nil then
      local ok, sp = pcall(content.menuSprite, n)
      made[key] = ok and M.frame(sp, anim, tick) or false
    end
    return made[key] or nil
  end
  content.icon = part
  function content.itemIcon(id)
    local it = content.items[id]
    return it and part(cfg.items[it.category])
  end
  function content.categoryIcon(name) return part(cfg.items[name]) end
  local goods = {}
  function content.goodIcon(kind, level)
    local g = content.farm and content.farm.goods[kind]
    local l = g and (g.levels[level or 1] or g.levels[1])
    local n = l and l.sprites and l.sprites[1]
    if not (n and content.fieldSprite) then return nil end
    if goods[n] == nil then goods[n] = M.frame(content.fieldSprite(n)) or false end
    return goods[n] or nil
  end
  function content.trainingIcon(id)
    local t = content.farm and content.farm.trainings[id]
    return t and part(t.icon or cfg.trainings + id) or nil
  end
  function content.elementIcon(e) return part(cfg.elements[e]) end
  function content.raceIcon(r) return r and r < 9 and part({ cfg.race, r }) or nil end
end

return M
