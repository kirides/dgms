-- What a Bug Plate looks like while it is repaired (src/restore.lua), px by px and without LÖVE. Each layer has a
-- picture of its own; next to it, from column 192 on, there are the shapes a cell takes, 11 x 8 px, five beside each
-- other. Which one it is depends on the six cells around it. A shape draws over what is there, and one colour takes
-- away.
--   P.new(g, pictures) -> p;   p:update(set, glow)   calls set(x, y, r, g, b, a) for all px that changed; 0 to 1. With
--     glow(x, y, r, g, b), too, holes are black there and what they add to a px is told to this one
local R = require("src.restore")
local P = { W = 216, H = 160 }
P.__index = P
local W, H = P.W, P.H
local MARGIN, SEEN_W, SEEN_H = 16, 192, 128 -- where the picture lies on the field, and how much of it is the plate
local SHAPES, ACROSS, CELL_W, CELL_H = 192, 5, 11, 8
local DUST_LEVEL = { [0] = 0, 4, 3, 2, 1 } -- the shape of each level (0x02262528)
local DUST_SEEN = 16 / 31
local ALONE = 64 -- a hole with only holes around it
local BLACK = { 0, 0, 0 }

local function at(x, y) return y * R.W + x end

local function sheet(pictures, n) return n and pictures.picture(n) end

function P.new(g, pictures)
  local p = setmetatable({ g = g, layers = {}, changed = {} }, P)
  local plate, own = g.plate, pictures.common or {}
  local function layer(of, pic, name)
    if not pic then return end
    local l = { of = of, pic = pic, name = name, px = {} }
    p.layers[#p.layers + 1], p[name] = l, l
    return l
  end
  local function whole(l) -- all of the picture
    for y = 0, SEEN_H - 1 do
      for x = 0, SEEN_W - 1 do
        local c = l.pic.index:byte(y * l.pic.w + x + 1)
        if c ~= 0 then l.px[(y + MARGIN) * W + x + MARGIN] = c end
      end
    end
  end
  whole(layer(g.ground, sheet(pictures, plate.plate.picture), "plate"))
  layer(g.holes, sheet(pictures, own.holes), "holes")
  layer(g.dust, plate.dust and sheet(pictures, plate.dust.picture), "dust")
  layer(nil, sheet(pictures, g.tools[3] and g.tools[3].picture), "putty")
  for k = #g.crystals, 1, -1 do
    whole(layer(g.crystals[k], g.crystals[k].picture, "crystals" .. k))
  end
  for i = 0, W * H - 1 do
    p.changed[i] = true
  end
  p.fresh = true
  return p
end

-- Puts a shape on a cell. gone: the colour that takes away; only: just where something is
function P:stamp(l, x, y, shape, gone, only)
  local px, py = R.place(x, y)
  local from = shape % ACROSS * CELL_W + SHAPES
  local top = math.floor(shape / ACROSS) * CELL_H
  for dy = 0, CELL_H - 1 do
    for dx = 0, CELL_W - 1 do
      local c = l.pic.index:byte((top + dy) * l.pic.w + from + dx + 1)
      local i = (py + dy) * W + px + dx
      if c ~= 0 and px + dx < W and (not only or l.px[i]) then
        l.px[i], self.changed[i] = c ~= gone and c or nil, true
      end
    end
  end
end

-- Which of the six around x, y fit
local function around(x, y, fits)
  local mask = 0
  for n = 1, 6 do
    local d = R.near[x % 2][n]
    if fits(at(x + d[1], y + d[2])) then mask = mask + 2 ^ (n - 1) end
  end
  return mask
end

local function cells(f)
  for y = 0, R.H - 1 do
    for x = 0, R.W - 1 do
      f(at(x, y), x, y)
    end
  end
end

function P:redraw(l, draw)
  for i in pairs(l.px) do
    self.changed[i] = true
  end
  l.px = {}
  cells(draw)
end

function P:update(set, glow)
  local g = self.g
  if self.putty then self.putty.of = g.putty end
  for _, l in ipairs(self.layers) do
    local of = l.of
    if of and (next(of.dirty) or self.fresh) then
      if of.kind == "crystals" then
        cells(function(i, x, y)
          if not of.dirty[i] or not of.there[i] or not of.clear[i] then return end
          self:stamp(l, x, y, around(x, y, function(j) return of.there[j] and not of.clear[j] end), 0xFF, true)
        end)
      elseif of.kind == "holes" then
        self:redraw(l, function(i, x, y)
          if not of.there[i] or not of.clear[i] then return end
          local mask = around(x, y, function(j) return of.there[j] and not of.clear[j] end)
          self:stamp(l, x, y, mask == 0 and ALONE or mask, 0x0F)
        end)
      elseif of.kind == "putty" then
        self:redraw(l, function(i, x, y)
          if not of.there[i] or of.clear[i] then return end
          self:stamp(l, x, y, around(x, y, function(j) return not of.there[j] or of.clear[j] end), 0x0F)
        end)
      elseif of.kind == "dust" then
        self:redraw(l, function(i, x, y)
          local level = of.there[i] and g:level(i) or 0
          if level > 0 then self:stamp(l, x, y, DUST_LEVEL[level], 0x0F) end
        end)
      end
      of.dirty = {}
    end
  end
  self.fresh = nil
  if not next(self.changed) then return false end
  for i in pairs(self.changed) do
    local r, gr, b, a = 0, 0, 0, 0
    local hole, left = nil, 1
    for _, l in ipairs(self.layers) do
      local c = l.px[i]
      c = c and l.pic.palette[c]
      if c then
        local k = l.name == "dust" and DUST_SEEN or 1
        left = left * (1 - k)
        if glow and l.name == "holes" then
          hole, left, c = c, 1, BLACK
        end
        if a == 0 then
          r, gr, b, a = c[1], c[2], c[3], k
        else
          r, gr, b = r + (c[1] - r) * k, gr + (c[2] - gr) * k, b + (c[3] - b) * k
        end
      end
    end
    set(i % W, math.floor(i / W), r / 255, gr / 255, b / 255, a)
    if glow then
      local c = hole or BLACK
      glow(i % W, math.floor(i / W), left * c[1] / 255, left * c[2] / 255, left * c[3] / 255)
    end
    self.changed[i] = nil
  end
  return true
end

return P
