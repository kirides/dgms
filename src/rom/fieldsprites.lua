-- Walking sprites and map objects of Digimon World DS: dat/MCHR/<n in hex><a|c|p|h>, LZ or RLE packed. A table in arm9
-- gives each sprite its four file numbers, so sprites can share tiles or palettes.
-- Read from the game's code (0x020C7520 and the routines it calls).
--   c  u32 frames, u32 bytes per frame, then 4bpp 8x8 tiles, row by row
--   p  16 BGR555 colours, the first one is transparent
--   a  5 x u16: the size code (4 * DS sprite shape + size), the number of its shadow (0xFFFF: none), half the width and
--      the height of the figure (a bubble stands at that corner, see M.corner), ...; then records of 7 x s16:
--      anchor x, y (the feet), body w, h, mirrored, frame, duration in 1/60 s. -1 ends an animation, -2 the file.
--   h  only for objects that block with their own outline: u32 w, u32 h, then 1 bit per pixel
-- Animations 0..7 stand and 8..15 walk, one per direction (see DIRS).
local Bytes = require("src.rom.bytes")
local Cache = require("src.cache")
local Fold = require("src.fold")
local Native = require("src.native")
local band, rshift = bit.band, bit.rshift
local Maps = require("src.rom.maps")
local Walk = require("src.walk")
local char, floor = string.char, math.floor
local M = {}

M.DIRS = { up = 0, upright = 1, right = 2, downright = 3, upleft = 4, left = 5, downleft = 6, down = 7 }

local SIZES = {
  [0] = { 8, 8 },
  { 16, 16 },
  { 32, 32 },
  { 64, 64 },
  { 16, 8 },
  { 32, 8 },
  { 32, 16 },
  { 64, 32 },
  { 8, 16 },
  { 8, 32 },
  { 16, 32 },
  { 32, 64 },
}

-- One part of a colour of 15 bits, from bit sh on, as a byte
local function part(v, sh) return floor(band(rshift(v, sh), 31) * 255 / 31 + 0.5) end

-- Returns { w, h, count, rgba, anims }. rgba holds all frames below each other (w x h * count).
function M.decode(a, c, p)
  local A, C, P = Bytes.new(a), Bytes.new(c), Bytes.new(p)
  local size = SIZES[A:u16(0)]
  if not size then return nil end
  local sp = { w = size[1], h = size[2], count = C:u32(0), anims = {}, shadow = A:u16(2) ~= 0xFFFF and A:u16(2) or nil }
  local high = A:s16(6)
  sp.corner = { A:s16(4), high < 1 and -64 or -high }
  local list, n = {}, 0
  for i = 10, A.n - 14, 14 do
    local v = A:s16(i)
    if v == -2 then break end
    if v == -1 then
      sp.anims[n], n, list = list, n + 1, {}
    else
      list[#list + 1] = {
        ax = v,
        ay = A:s16(i + 2),
        bw = A:s16(i + 4),
        bh = A:s16(i + 6),
        flip = A:s16(i + 8) ~= 0,
        frame = A:s16(i + 10),
        ticks = A:s16(i + 12),
      }
    end
  end
  local pal = { [0] = char(0, 0, 0, 0) }
  for i = 1, 15 do
    local v = P:u16(2 * i)
    pal[i] = char(part(v, 0), part(v, 5), part(v, 10), 255)
  end
  local bytes, tw, rows = C:u32(4), sp.w / 8, {}
  if Native.there and bytes % 32 == 0 then
    local cells, each = {}, sp.w * sp.h / 64
    for f = 0, sp.count - 1 do
      Native.pause()
      for i = 0, each - 1 do -- the number of a tile has 10 bits, more of it follows from bit 16 on
        local n = f * bytes / 32 + i
        cells[#cells + 1] = n % 1024 + floor(n / 1024) * 65536
      end
    end
    sp.rgba = Native.call("cells", cells, tw, sp.count * sp.h / 8, c, 8, true, Maps.strip(pal))
    return sp
  end
  for f = 0, sp.count - 1 do
    for y = 0, sp.h - 1 do
      local row = {}
      for x = 0, sp.w - 1 do
        local tile = floor(y / 8) * tw + floor(x / 8)
        local q = 8 + f * bytes + tile * 32 + (y % 8) * 4 + floor(x % 8 / 2)
        local b = q < C.n and C:u8(q) or 0
        row[x + 1] = pal[x % 2 == 1 and rshift(b, 4) or band(b, 15)]
      end
      rows[#rows + 1] = table.concat(row)
    end
  end
  sp.rgba = table.concat(rows)
  return sp
end

-- Its outline out of the h file: a function (x, y) -> blocked, nil without one
function M.outline(h)
  if not h then return nil end
  local H = Bytes.new(h)
  local w, hh = H:u32(0), H:u32(4)
  local function blocked(x, y)
    if x < 0 or y < 0 or x >= w or y >= hh then return false end
    local i = y * w + x
    return floor(H:u8(8 + floor(i / 8)) / 2 ^ (i % 8)) % 2 == 1
  end
  Walk.whole[blocked] = Walk.bits(h, 8, w, hh, false)
  return blocked
end

-- What picture n of a large sprite is made of (.pieces, .cells of M.animated in src/rom/nitro.lua): one after the other
-- w, h, first line of the piece, x, y in the box, mirrored, upside down. The later ones cover those before.
function M.parts(sp, n)
  local c, i = sp.cells[n] or {}, -5
  return function()
    i = i + 6
    if c[i] then return c[i], c[i + 1], c[i + 2], c[i + 3], c[i + 4], c[i + 5] % 2 == 1, c[i + 5] >= 2 end
  end
end

-- The bytes of the piece that is w px wide, h high and begins at line `top` of those
function M.piece(sp, w, h, top) return sp.pieces[w]:sub(4 * w * top + 1, 4 * w * (top + h)) end

-- The bytes of picture n, in the box all pictures of the sprite share
function M.box(sp, n)
  local size = sp.w * sp.h
  if not sp.pieces then return sp.rgba:sub(4 * size * n + 1, 4 * size * (n + 1)) end
  local px = {}
  for i = 1, size do
    px[i] = "\0\0\0\0"
  end
  for w, h, top, x, y, across, down in M.parts(sp, n) do
    local rgba = M.piece(sp, w, h, top)
    for v = 0, h - 1 do
      local row = (y + (down and h - 1 - v or v)) * sp.w + x + 1
      for u = 0, w - 1 do
        local at = 4 * (v * w + u)
        if rgba:byte(at + 4) > 0 then px[row + (across and w - 1 - u or u)] = rgba:sub(at + 1, at + 4) end
      end
    end
  end
  return table.concat(px)
end

-- All boxes below each other
function M.sheet(sp)
  if not sp.pieces then return sp.rgba end
  local out = {}
  for n = 0, sp.count - 1 do
    out[n + 1] = M.box(sp, n)
  end
  return table.concat(out)
end

-- The picture of an animation after `ticks` sixtieths of a second.
function M.at(sp, anim, ticks)
  local list = sp.anims[anim] or sp.anims[0]
  if not list or #list == 0 then return nil end
  local sum = 0
  for _, f in ipairs(list) do
    sum = sum + math.max(1, f.ticks)
  end
  ticks = floor(ticks) % sum
  for _, f in ipairs(list) do
    ticks = ticks - math.max(1, f.ticks)
    if ticks < 0 then return f end
  end
  return list[1]
end

-- Turns o = { sprite, dir, w, h }. A thing changes its picture that way (a door: open, shut), and with it the box in
-- which one can speak to it: the original reads it from the picture shown (World DS 0x020C5184). Sprites with a body of
-- their own keep that (Lost Evolution).
function M.turn(o, dir)
  o.dir = dir
  local f = type(o.sprite) == "table" and o.sprite.anims and M.at(o.sprite, dir, 0)
  if f and not o.sprite.body then
    o.w, o.h = floor(f.bw / 2), f.bh
  end
end

-- How far the visible part of picture f reaches above the feet; many frames are half empty. Kept in the sprite.
function M.height(sp, f)
  sp.tops = sp.tops or {}
  local top = sp.tops[f.frame]
  if not top then
    local seen = M.box(sp, f.frame):gsub("...(.)", "%1"):find("[^%z]")
    top = seen and floor((seen - 1) / sp.w) or 0
    sp.tops[f.frame] = top
  end
  return (f.ay - top) / (sp.scale or 1)
end

-- The middle of what is visible of an animation, from the feet on: an arrow lies beside its place, and how far it reaches
-- below them. Kept in the sprite.
function M.middle(sp, anim)
  sp.middles = sp.middles or {}
  local at = sp.middles[anim]
  if at then return at[1], at[2], at[3] end
  at = { 0, 0, 0 }
  for _, f in ipairs(sp.anims[anim] or sp.anims[0] or {}) do
    local seen = M.box(sp, f.frame):gsub("...(.)", "%1")
    local left, right, top, last = sp.w, -1, nil, nil
    for y = 0, #seen / sp.w - 1 do
      local row = seen:sub(y * sp.w + 1, (y + 1) * sp.w)
      local from = row:find("[^%z]")
      if from then
        left, right = math.min(left, from - 1), math.max(right, #row:match("^(.*[^%z])") - 1)
        top, last = top or y, y
      end
    end
    if top then -- an arrow blinks, and is empty in between
      local scale = sp.scale or 1
      at = { ((left + right + 1) / 2 - f.ax) / scale, ((top + last + 1) / 2 - f.ay) / scale, (last + 1 - f.ay) / scale }
      break
    end
  end
  sp.middles[anim] = at
  return at[1], at[2], at[3]
end

-- Where a bubble stands over somebody, from the feet on: at the upper right corner of the figure as its file tells it
-- (World DS 0x020B17B4, Dawn 0x0202B6E8), in Lost Evolution at a place of its own. Pictures of mods have no such
-- numbers, there it is the visible part. f: the picture shown
function M.corner(sp, f)
  if sp and sp.corner then return sp.corner[1], sp.corner[2] end
  if not f then return 9, -24 end
  return floor(f.bw / 2), -floor(Fold.has(sp) and M.height(sp, f) or f.bh)
end

-- file(name) returns the unpacked dat/MCHR file or nil, numbers(id) the file numbers of tiles, animation, palette and
-- outline (0xFFFF: none). Sprites are decoded on demand. shadows: number of the first shadow; a sprite with one has it
-- as .below (0x020C8110). keep: as in src/diskcache.lua
function M.new(file, numbers, shadows, keep)
  local cache, get_ = Cache.new(80), nil -- one map shows about thirty
  function get_(id)
    local sp = cache:get(id)
    if sp == nil then
      local function get(n, ext) return n and n ~= 0xFFFF and file(("%X"):format(n) .. ext) or nil end
      local nc, na, np, nh = numbers(id)
      local function make()
        local a, c, p = get(na, "a"), get(nc, "c"), get(np, "p")
        return a and c and p and M.decode(a, c, p) or false
      end
      if keep then
        sp = keep("walk-" .. id, make)
      else
        sp = make()
      end
      if sp then sp.outline = M.outline(get(nh, "h")) end
      cache:put(id, Fold.add(sp))
      if sp and sp.shadow and shadows then sp.below = get_(shadows + sp.shadow) end
    end
    return sp or nil
  end
  return get_
end
return M
