-- An evolution tree of Lost Evolution as the original shows it: frames for the Digimon and the things on the way, lines
-- between them, all cut out of two pictures of the ROM (src/rom/letrees.lua reads where), each bright or dark. No keys
-- here, see src/ui/treeground.lua. Places are { x = column, y = row (0 on top), kind, id, asks, ... }.
local App = require("src.app")
local G = require("src.gfx")
local Bit = require("bit")
local World = require("src.leworld")
local M = { SIZE = 512 } -- of the ground a tree stands on, in px of the original
local SPECIES, WAY = 0, 3
local TILE = 8

-- How many of the plates of a place are set: how many, of how many. Things on the way count as one. Here and below,
-- also: a plate that counts as set already.
function M.plates(state, content, p, also)
  local function isSet(id) return id == also or World.isSet(state, id) end
  if p.kind ~= SPECIES then
    if p.id <= 0 then return 0, 0 end
    return isSet(p.id) and 1 or 0, 1
  end
  local all, own = content.plates[p.id] or {}, 0
  for _, id in ipairs(all) do
    if isSet(id) then own = own + 1 end
  end
  return own, #all
end

local function open(state, content, p, also)
  local own, all = M.plates(state, content, p, also)
  return own == all
end

-- The movement of its picture: 0 dark, 1 and 2 with the first or the second of two plates, 3 whole (0x0210BFF8)
function M.pose(state, content, p, also)
  local own, all = M.plates(state, content, p, also)
  if own == all then return 3 end
  if own == 0 then return 0 end
  local first = content.plates[p.id][1]
  return (first == also or World.isSet(state, first)) and 1 or 2
end

local function has(v, bit) return Bit.band(Bit.rshift(v, bit), 1) == 1 end

-- The columns and rows a place has lines to: { { x, y }, ... }
local function ways(p)
  local out = {}
  for x = 0, 4 do
    if has(p.lines, x) then out[#out + 1] = { x, p.y - 1 } end
  end
  if has(p.lines, 11) then out[#out + 1] = { p.x + 1, p.y } end
  for x = 0, 4 do
    if has(p.lines, x + 5) then out[#out + 1] = { x, p.y + 1 } end
  end
  if has(p.lines, 10) then out[#out + 1] = { p.x - 1, p.y } end
  return out
end

function M.joined(p, q)
  for _, w in ipairs(ways(p)) do
    if w[1] == q.x and w[2] == q.y then return true end
  end
  return false
end

-- Whether the only place beside p, or the only one but `from`, is a Digimon that is there
local function beyond(state, content, t, p, also, from)
  local list = ways(p)
  if #list ~= (from and 2 or 1) then return false end
  for _, w in ipairs(list) do
    local q = t.places[w[1] .. "/" .. w[2]]
    if q and q ~= from then return q.kind == SPECIES and open(state, content, q, also) end
  end
  return false
end

-- Whether place p of tree t lets the light of `from` pass (0x0210ADE4): it is there, and behind a thing there is
-- another Digimon, for a way to another tree in that one
local function passes(state, content, t, p, also, from)
  if not open(state, content, p, also) then return false end
  if p.kind == SPECIES then return true end
  if p.kind ~= WAY then return beyond(state, content, t, p, also, from) end
  local other = content.trees[p.tree]
  local q = other and other.places[p.to % 256 .. "/" .. math.floor(p.to / 256)]
  return #ways(p) == 1
    and q ~= nil
    and q.kind == WAY
    and open(state, content, q, also)
    and beyond(state, content, other, q, also)
end

-- The lines of tree t, each once: { { line of the page, bright }, ... }, and which places are bright: those that a
-- bright line touches (0x0210A7F0). Two things beside each other never have one.
function M.lines(state, content, t, also)
  local page, out, seen, bright = content.treepage, {}, {}, {}
  for _, p in ipairs(t.places) do
    for _, w in ipairs(ways(p)) do
      local x, y = w[1], w[2]
      local first = y > p.y or y == p.y and x > p.x
      local key = first and table.concat({ p.x, p.y, x, y }, "/") or table.concat({ x, y, p.x, p.y }, "/")
      local line, q = page.lines[key], t.places[x .. "/" .. y]
      if line and not seen[key] then
        seen[key] = true
        local on = q ~= nil
          and (p.kind == SPECIES or q.kind == SPECIES)
          and passes(state, content, t, p, also, q)
          and passes(state, content, t, q, also, p)
        if on then
          bright[p], bright[q] = true, true
        end
        out[#out + 1] = { line, on }
      end
    end
  end
  return out, bright
end

-- The middle of a place on the ground
function M.at(content, p)
  local row = content.treepage.rows[p.y]
  return row.at[p.x][1] * TILE + row[1][3] * TILE / 2, row.at[p.x][2] * TILE + row[1][4] * TILE / 2
end

-- The sprite of what stands on a place, or nil
function M.picture(content, p)
  if p.kind == SPECIES then return (content.species[p.id] or {}).medal end
  if p.id > 0 then return (content.items[p.id] or {}).medal end
  return p.kind == WAY and content.treepage.ways[p.y] or content.treepage.ways[5]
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

-- Draws tree t with its ground at 0, 0 in px of the original; ticks: for the pictures that move. From behind: frames,
-- plates, lines. o, while a plate is put into it: also = the plate that sits there, lit: does it shine yet, fresh = {
-- lines = { [line] = true }, places = { [place] = true }, part(n, rect) } what just begins to, in pictures of its own.
-- offX, offY: so many px beside their places stand the frames.
function M.draw(state, content, t, ticks, o, offX, offY)
  local page, lg = content.treepage, love.graphics
  o = o or {}
  local fresh = o.fresh
  local colours = content.species[t.sign] and content.species[t.sign].medal -- one palette for all of a tree (0x0210BC40)
  local function piece(which, rect, x, y, bright, new)
    local n = page.cfg[which]
    if not new then return cut(page.sheet(n, bright), rect, x, y) end
    local image = G.picture(fresh.part(n, rect))
    image:setFilter("nearest", "nearest")
    lg.draw(image, x * TILE, y * TILE)
  end
  local lines, bright = M.lines(state, content, t, o.lit and o.also)
  lg.setColor(1, 1, 1)
  lg.push()
  lg.translate(offX or 0, offY or 0)
  for _, p in ipairs(t.places) do
    local row = page.rows[p.y]
    local rect = row[p.kind == SPECIES and 1 or 2]
    piece("frames", rect, row.at[p.x][1], row.at[p.x][2], bright[p], fresh and fresh.places[p])
  end
  lg.pop()
  for _, p in ipairs(t.places) do
    local n = M.picture(content, p)
    local sp = n and n > 0 and content.menuSprite(n, colours)
    local x, y = M.at(content, p)
    if sp then G.fieldSprite(sp, M.pose(state, content, p, o.also), ticks, x, y) end
  end
  lg.setColor(1, 1, 1)
  for _, l in ipairs(lines) do
    piece("joints", page.cuts[l[1].cut], l[1].x, l[1].y, l[2], fresh and fresh.lines[l[1]])
  end
end

return M
