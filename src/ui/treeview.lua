-- An evolution tree of Lost Evolution as the original shows it: frames for the Digimon and the things on the way, lines
-- between them, all cut out of two pictures of the ROM (src/rom/letrees.lua reads where), each bright or dark. No keys
-- here, see src/scenes/trees.lua. Places are { x = column, y = row (0 on top), kind, id, frame, ... }.
local App = require("src.app")
local G = require("src.gfx")
local Bit = require("bit")
local Items = require("src.items")
local M = { SIZE = 512 } -- of the ground a tree stands on, in px of the original
local SPECIES, WAY = 0, 3
local TILE = 8

-- How many of the plates of a place are there: how many, of how many. Things on the way count as one.
function M.plates(state, content, p)
  if p.kind ~= SPECIES then
    if p.id <= 0 then return 0, 0 end
    return Items.count(state, p.id) > 0 and 1 or 0, 1
  end
  local all, own = content.plates[p.id] or {}, 0
  for _, id in ipairs(all) do
    if Items.count(state, id) > 0 then own = own + 1 end
  end
  return own, #all
end

local function open(state, content, p)
  local own, all = M.plates(state, content, p)
  return own == all
end

-- The movement of its picture: 0 dark, 1 and 2 with the first or the second of two plates, 3 whole (0x0210BFF8)
function M.pose(state, content, p)
  local own, all = M.plates(state, content, p)
  if own == all then return 3 end
  if own == 0 then return 0 end
  return Items.count(state, content.plates[p.id][1]) > 0 and 1 or 2
end

local function has(v, bit) return Bit.band(Bit.rshift(v, bit), 1) == 1 end

-- The lines of tree t, each once: { { line of the page, bright }, ... }. A line is bright when what it joins is there; one
-- between two things stays dark (0x0210AD3C).
function M.lines(state, content, t)
  local page, out, seen = content.treepage, {}, {}
  local function join(p, x, y)
    local q = t.places[x .. "/" .. y]
    local a, b = p, q
    if y < p.y or y == p.y and x < p.x then
      a, b = q or { x = x, y = y }, p
    end
    local key = table.concat({ a.x, a.y, b.x, b.y }, "/")
    local line = page.lines[key]
    if not line or seen[key] then return end
    seen[key] = true
    local bright = q ~= nil
      and (p.kind == SPECIES or q.kind == SPECIES)
      and open(state, content, p)
      and open(state, content, q)
    out[#out + 1] = { line, bright }
  end
  for _, p in ipairs(t.places) do
    for x = 0, 4 do
      if has(p.lines, x) then join(p, x, p.y - 1) end
      if has(p.lines, x + 5) then join(p, x, p.y + 1) end
    end
    if has(p.lines, 10) then join(p, p.x - 1, p.y) end
    if has(p.lines, 11) then join(p, p.x + 1, p.y) end
  end
  return out
end

-- The middle of a place on the ground
function M.at(content, p)
  local row = content.treepage.rows[p.y]
  return row.at[p.x][1] * TILE + row[1][3] * TILE / 2, row.at[p.x][2] * TILE + row[1][4] * TILE / 2
end

-- The sprite of what stands on a place, or nil
function M.picture(content, p)
  if p.kind == SPECIES then return content.species[p.id] and content.species[p.id].medal end
  if p.id > 0 then return content.items[p.id] and content.items[p.id].medal end
  return p.kind == WAY and content.treepage.ways[p.y] or nil
end

local quads = setmetatable({}, { __mode = "k" })
local function cut(sheet, rect, tx, ty)
  local lg = love.graphics
  quads[sheet] = quads[sheet] or {}
  local q = quads[sheet][rect]
  if not q then
    q = lg.newQuad(rect[1] * TILE, rect[2] * TILE, rect[3] * TILE, rect[4] * TILE, sheet.w, sheet.h)
    quads[sheet][rect] = q
  end
  local image = G.picture(sheet)
  image:setFilter("nearest", "nearest")
  lg.draw(image, q, tx * TILE, ty * TILE)
end

-- Draws tree t with its ground at 0, 0 in px of the original; ticks: for the pictures that move
function M.draw(state, content, t, ticks)
  local page, lg = content.treepage, love.graphics
  local function sheet(which, bright) return page.sheet(page.cfg[which], bright) end
  lg.setColor(1, 1, 1)
  for _, p in ipairs(t.places) do
    local row = page.rows[p.y]
    local own, all = M.plates(state, content, p)
    cut(sheet("frames", own == all), row[p.kind == SPECIES and 1 or 2], row.at[p.x][1], row.at[p.x][2])
  end
  for _, l in ipairs(M.lines(state, content, t)) do
    cut(sheet("joints", l[2]), page.cuts[l[1].cut], l[1].x, l[1].y)
  end
  for _, p in ipairs(t.places) do
    local n = M.picture(content, p)
    local sp = n and n > 0 and content.menuSprite(n)
    local x, y = M.at(content, p)
    if sp then G.fieldSprite(sp, M.pose(state, content, p), ticks, x, y) end
  end
end

return M
