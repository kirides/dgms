-- Nitro graphics: NCGR (tiles), NCLR (palette), NCER (cells) -> RGBA pixels.
-- Ported from the project's patcher, which draws Digimon battle sprites the same way.
local bit = require("bit")
local Cache = require("src.cache")
local Fold = require("src.fold")
local Bytes = require("src.rom.bytes")
local Native = require("src.native")
local band, rshift, lshift = bit.band, bit.rshift, bit.lshift

local M = {}
local byte, floor = string.byte, math.floor
local CLEAR = string.char(0, 0, 0, 0)

function M.sections(s)
  local r = Bytes.new(s)
  local p, nb, out = r:u16(12), r:u16(14), {}
  for _ = 1, nb do
    local magic, size = r:str(p, 4), r:u32(p + 4)
    out[magic] = Bytes.new(r:slice(p + 8, p + size))
    p = p + size
  end
  return out
end

local SHAPES = {
  ["0,0"] = { 8, 8 },
  ["0,1"] = { 16, 16 },
  ["0,2"] = { 32, 32 },
  ["0,3"] = { 64, 64 },
  ["1,0"] = { 16, 8 },
  ["1,1"] = { 32, 8 },
  ["1,2"] = { 32, 16 },
  ["1,3"] = { 64, 32 },
  ["2,0"] = { 8, 16 },
  ["2,1"] = { 8, 32 },
  ["2,2"] = { 16, 32 },
  ["2,3"] = { 32, 64 },
}

local function colour(c) return { band(c, 31) / 31, band(rshift(c, 5), 31) / 31, band(rshift(c, 10), 31) / 31 } end

function M.palette(pl)
  local t = M.sections(pl).TTLP
  local poff, pal = t:u32(12), {}
  local i = poff
  while i + 1 < t.n do
    local c = t:u16(i)
    pal[#pal + 1] = colour(c)
    if #pal % 64 == 0 then Native.pause() end
    i = i + 2
  end
  return pal
end

-- An NCLR in which `count` colours from `first` on (0 = the first of all) stand `by` further round
function M.turned(pl, first, count, by)
  local at = pl:find("TTLP", 1, true) + 8 + M.sections(pl).TTLP:u32(12) + 2 * first
  local part = pl:sub(at, at + 2 * count - 1)
  local cut = 2 * (count - by % count)
  return pl:sub(1, at - 1) .. part:sub(cut + 1) .. part:sub(1, cut) .. pl:sub(at + 2 * count)
end

-- The colours of a palette as the four bytes of a px, from 1 on like the palette
local function bytes(pal)
  local out = {}
  for i, c in ipairs(pal) do
    if i % 64 == 0 then Native.pause() end
    out[i] = string.char(floor(c[1] * 255 + 0.5), floor(c[2] * 255 + 0.5), floor(c[3] * 255 + 0.5), 255)
  end
  return out
end

-- Everything needed to draw the cells of a sprite. The last one stays: a figure has several pictures in the same files.
local opened = {}
local function open(cg, pl, ce)
  local sp = opened
  if sp.cg ~= cg or sp.pl ~= pl or sp.ce ~= ce then
    local rh = M.sections(cg).RAHC
    local size, toff = rh:u32(16), rh:u32(20)
    Native.pause()
    local tiles = Bytes.new(rh:slice(toff, toff + size))
    Native.pause()
    local pal = M.palette(pl)
    Native.pause()
    pal = bytes(pal)
    Native.pause()
    sp = { cg = cg, pl = pl, ce = ce, bpp4 = rh:u32(4) == 3, tiles = tiles, pal = pal, cells = M.sections(ce).KBEC }
    opened = sp
  end
  sp.first, sp.moved = 0, nil
  return sp
end

-- Where the tiles of a cell begin, in bytes. Some sprites of Lost Evolution have a table for that: the console keeps
-- only the tiles of the cell that is shown (the number at 12 is where the table is; from u32 size, u32 offset on, then
-- u32 from, u32 length for each cell).
local function firstTile(k, cell)
  local at = k.n >= 16 and k:u32(12) or 0
  if at == 0 or at + 8 > k.n then return 0 end
  local list = at + k:u32(at + 4) + 8 * cell
  return list + 4 <= k.n and k:u32(list) or 0
end

-- What one cell is made of: { x, y, w, h, start = first byte of the tiles, colour = the first one, hf, vf = mirrored }, W, H, and where its upper
-- left corner is, seen from the sprite's own point.
local function parts(sp, cell)
  local k = sp.cells
  local n, ext, coff, mapping = k:u16(0), k:u16(2), k:u32(4), k:u32(8)
  local esz = band(ext, 1) == 1 and 16 or 8
  local base = coff + n * esz
  local ce0 = coff + cell * esz
  local no, oo = k:u16(ce0), k:u32(ce0 + 4)
  local oams = {}
  for j = 0, no - 1 do
    local q = base + oo + j * 6
    local a0, a1, a2 = k:u16(q), k:u16(q + 2), k:u16(q + 4)
    local y = band(a0, 0xff)
    if y >= 128 then y = y - 256 end
    local x = band(a1, 0x1ff)
    if x >= 256 then x = x - 512 end
    local wh = SHAPES[rshift(a0, 14) .. "," .. rshift(a1, 14)] or { 8, 8 }
    -- a part that may be turned in a box of twice its size (bits 8 and 9): this is the corner of the box, the part is in
    -- the middle of it
    if band(a0, 0x300) == 0x300 then
      x, y = x + wh[1] / 2, y + wh[2] / 2
    end
    oams[#oams + 1] = {
      x = x,
      y = y,
      w = wh[1],
      h = wh[2],
      tile = band(a2, 0x3ff),
      pal = rshift(a2, 12),
      hf = band(a1, 0x1000) ~= 0,
      vf = band(a1, 0x2000) ~= 0,
    }
  end
  if #oams == 0 then return nil end
  local x0, y0, x1, y1 = 1e9, 1e9, -1e9, -1e9
  for _, o in ipairs(oams) do
    x0 = math.min(x0, o.x)
    y0 = math.min(y0, o.y)
    x1 = math.max(x1, o.x + o.w)
    y1 = math.max(y1, o.y + o.h)
  end
  local W, H = x1 - x0, y1 - y0
  -- numbers of tiles have 10 bits
  local unit = mapping < 0x10 and lshift(32, band(mapping, 3)) or 32
  for _, o in ipairs(oams) do
    o.start = (sp.moved or 0) + sp.first + (o.tile - sp.first / unit) % 1024 * unit
    if sp.bpp4 then
      o.colour = 16 * o.pal
    else -- with more than one palette of 256 colours a part says which one it takes
      o.colour = 256 * o.pal < #sp.pal and 256 * o.pal or 0
    end
  end
  return oams, W, H, x0, y0
end

-- An NCGR whose pictures lie there line by line instead of in tiles, as those have that the 3D part of the console
-- draws: the same file in tiles. ce: the cells of the sprite.
function M.intoTiles(cg, ce)
  local rh = M.sections(cg).RAHC
  local sp, done = { bpp4 = rh:u32(4) == 3, pal = {}, cells = M.sections(ce).KBEC, first = 0 }, {}
  local out, from = {}, #cg - rh:u32(16) -- the tiles are at the end of the file
  local line = sp.bpp4 and 4 or 8 -- bytes of a row of a tile
  for i = 1, rh:u32(16) do
    out[i] = cg:sub(from + i, from + i)
  end
  for cell = 0, sp.cells:u16(0) - 1 do
    sp.moved = firstTile(sp.cells, cell)
    for _, o in ipairs(parts(sp, cell) or {}) do
      if not done[o.start] then
        done[o.start] = true
        local across, to = o.w / 8, o.start
        for tile = 0, across * o.h / 8 - 1 do
          for y = 0, 7 do
            local at = from + o.start + (floor(tile / across) * 8 + y) * across * line + tile % across * line
            for b = 1, line do
              if to + b <= #out and at + b <= #cg then out[to + b] = cg:sub(at + b, at + b) end
            end
            to = to + line
          end
        end
      end
    end
  end
  return cg:sub(1, from) .. table.concat(out)
end

-- For Native.call("objects"): those parts one after the other, dx, dy px further
local function flat(out, oams, dx, dy)
  for _, o in ipairs(oams) do
    for _, v in ipairs({ o.x + dx, o.y + dy, o.w, o.h, o.start, o.colour, o.hf and 1 or 0, o.vf and 1 or 0 }) do
      out[#out + 1] = v
    end
  end
  return out
end

-- One cell out of what parts() has given: pixels px[(y*W+x)+1] = its four bytes or false
local function draw(sp, oams, W, H, x0, y0)
  local bpp4, D, pal = sp.bpp4, sp.tiles, sp.pal
  local px = {}
  for i = 1, W * H do
    px[i] = false
  end
  local tb, tiles = bpp4 and 32 or 64, D.s
  for oi = #oams, 1, -1 do
    local o = oams[oi]
    local start, tw = o.start, o.w / 8
    for ty = 0, o.h / 8 - 1 do
      for tx = 0, tw - 1 do
        local tt = start + (ty * tw + tx) * tb
        -- from a px of the tile to the next one, and to the next row
        local right, down = o.hf and -1 or 1, o.vf and -W or W
        local X, Y = tx * 8, ty * 8
        if o.hf then X = o.w - 1 - X end
        if o.vf then Y = o.h - 1 - Y end
        local row = (o.y - y0 + Y) * W + (o.x - x0 + X) + 1
        for q = tt, tt + tb - 1, tb / 8 do
          local at = row
          if bpp4 then
            for b = q, math.min(q + 3, D.n - 1) do
              local two = byte(tiles, b + 1)
              local low, high = band(two, 15), rshift(two, 4)
              if low ~= 0 then px[at] = pal[(o.colour + low) % #pal + 1] or px[at] end
              if high ~= 0 then px[at + right] = pal[(o.colour + high) % #pal + 1] or px[at + right] end
              at = at + 2 * right
            end
          else
            for b = q, math.min(q + 7, D.n - 1) do
              local v = byte(tiles, b + 1)
              if v ~= 0 then px[at] = pal[o.colour + v + 1] or px[at] end
              at = at + right
            end
          end
          row = row + down
        end
      end
    end
  end
  return px
end

-- Returns {w, h, rgba, x, y}; one cell, the first without a number, transparent border trimmed. x, y:
-- where the picture begins, seen from the origin of the cell. first: the byte where the tiles of this cell begin, 0
-- when not given.
function M.sprite(cg, pl, ce, cell, first)
  local sp = open(cg, pl, ce)
  sp.first = first or 0
  sp.moved = firstTile(sp.cells, cell or 0)
  local n = sp.cells:u16(0)
  if n == 0 then return nil end
  cell = math.min(cell or 0, n - 1)
  local oams, W, H, x0, y0 = parts(sp, cell)
  if not oams then return nil end
  if Native.there then
    Native.pause()
    local list = flat({}, oams, -x0, -y0)
    Native.pause()
    local rgba, x, y, w, h = Native.call("objects", list, sp.tiles.s, sp.bpp4, table.concat(sp.pal), W, H, true)
    return rgba and { w = w, h = h, rgba = rgba, x = x0 + x, y = y0 + y } or nil
  end
  local px = draw(sp, oams, W, H, x0, y0)
  -- trim
  local a, b, c, e = W, H, -1, -1
  for y = 0, H - 1 do
    for x = 0, W - 1 do
      if px[y * W + x + 1] then
        if x < a then a = x end
        if y < b then b = y end
        if x > c then c = x end
        if y > e then e = y end
      end
    end
  end
  if c < 0 then return nil end
  local w2, h2, out = c - a + 1, e - b + 1, {}
  for y = 0, h2 - 1 do
    for x = 0, w2 - 1 do
      out[y * w2 + x + 1] = px[(y + b) * W + (x + a) + 1] or CLEAR
    end
  end
  return { w = w2, h = h2, rgba = table.concat(out), x = x0 + a, y = y0 + b }
end

-- A figure of a battle with its head file, s16 each: tiles per picture, menu sprite of its shadow, x and y from its
-- place to its middle, the same to a second point, then three rows of { picture, ticks }, -1 ends each: standing,
-- attacking, being hit (Dawn 0x021FC7D0, 0x021FDA1C). Each picture has a cell of its own and tiles that follow those of
-- the picture before, 256 colours. The origin of the cell is 96 above the place where it stands (0x021FDB20).
-- files(): the tiles, colours and cells; keep(n, make): keeps picture n, see src/diskcache.lua. All pictures of a figure
-- are made at once and kept as "all": one file on the disk instead of several, and what they are made of is unpacked
-- once. Without make keep looks for one that an older version has kept. Adds
-- poses = { stand, attack, hurt = { { n, ticks }, ... } } and picture(n), like M.sprite.
-- moves: the animations of its cells instead of a head file, the first three are the same three rows (Lost Evolution).
function M.fighter(head, files, keep, moves)
  local h = head and #head >= 8 and Bytes.new(head) or nil
  local size, poses, numbers = h and 64 * h:s16(0) or 0, {}, { 0 }
  if moves then
    local a, seen = M.sections(moves).KNBA, { [0] = true }
    local seqs, frames, data = a:u32(4), a:u32(8), a:u32(12)
    for i, name in ipairs({ "stand", "attack", "hurt" }) do
      if i > a:u16(0) then break end
      local q, row = seqs + 16 * (i - 1), { ticks = 0, even = true }
      for f = 0, a:u16(q) - 1 do
        local p = frames + a:u32(q + 12) + 8 * f
        local n, ticks = a:u16(data + a:u32(p)), a:u16(p + 4)
        row[#row + 1], row.ticks = { n, ticks }, row.ticks + ticks
        if not seen[n] then
          seen[n], numbers[#numbers + 1] = true, n
        end
      end
      if row.ticks > 0 then poses[name] = row end
    end
  end
  if h then
    local p, seen = 12, { [0] = true }
    for _, name in ipairs({ "stand", "attack", "hurt" }) do
      local row = { ticks = 0 }
      while p + 4 <= h.n and h:s16(p + 2) > 0 do
        local n = h:s16(p)
        row[#row + 1] = { n, h:s16(p + 2) }
        row.ticks, p = row.ticks + h:s16(p + 2), p + 4
        if not seen[n] then
          seen[n], numbers[#numbers + 1] = true, n
        end
      end
      p = p + 4
      if #row > 0 then poses[name] = row end
    end
  end
  keep = keep or function(_, make) return make and make() end
  local parts
  local function paint(n)
    parts = parts or { files() }
    return M.sprite(parts[1], parts[2], parts[3], n, n * size) or false
  end
  local all
  if #numbers == 1 then
    all = { [0] = keep(0, function() return paint(0) end) }
  else
    all = keep("all", function()
      local out, older = {}, keep(0)
      for _, n in ipairs(numbers) do
        Native.pause()
        local had
        if older then had = n == 0 and older or keep(n) end
        if had == nil then had = paint(n) end
        out[n] = had
      end
      return out
    end)
  end
  parts = nil
  for _, picture in pairs(all) do
    Fold.add(picture)
  end
  local sp = all[0]
  if not sp then return nil end
  sp.y = sp.y - 96
  if h then
    sp.shadow, sp.middle = h:s16(2), { h:s16(4), h:s16(6) }
  end
  if h or moves then
    sp.poses = poses
    for n, other in pairs(all) do
      if n ~= 0 and other then other.y = other.y - 96 end
    end
    function sp.picture(n) return all[n] or nil end
  end
  return sp
end

-- Whether a picture of an animation is mirrored, as figures that look to the right are. a, at: what the picture shows;
-- kind 0: u16 cell, 1: cell, u16 turn, s32 scale across and down, s16 place, 2: cell and place
function M.mirrored(kind, a, at)
  if kind ~= 1 then return false end
  return (type(a) == "string" and Bytes.new(a) or a):u32(at + 4) >= 0x80000000
end

-- An s32 with 12 bits behind the point
local function fixed(a, at)
  local v = a:u32(at)
  return (v >= 0x80000000 and v - 0x100000000 or v) / 4096
end

-- Adds to a picture of an animation how it is turned (clockwise, radians), how large it is and how far beside its place,
-- if that is not as usual: turn, sx, sy, dx, dy
function M.shifted(kind, a, at, to)
  local x = kind == 1 and 12 or 4
  if kind ~= 1 and kind ~= 2 then return end
  local dx, dy, turn, sx, sy = a:s16(at + x), a:s16(at + x + 2), 0, 1, 1
  if kind == 1 then
    turn, sx, sy = a:u16(at + 2), math.abs(fixed(a, at + 4)), fixed(a, at + 8)
  end
  if dx == 0 and dy == 0 and turn == 0 and sx == 1 and sy == 1 then return end
  to.dx, to.dy, to.turn, to.sx, to.sy = dx, dy, turn * math.pi / 32768, sx, sy
end

-- The parts of all cells, each different one only once. pieces[w]: rgba of all that are w px wide, below each other;
-- list[n]: what cell n is made of, the hindmost first, six numbers each: w, h and first line of the piece, x and y from
-- the corner x0, y0, and how it is turned (1 mirrored, 2 upside down, 3 both); false for an empty one
local function pieces(sp, cells, count, x0, y0)
  local widths, seen, list = {}, {}, {}
  for n = 0, count - 1 do
    Native.pause()
    local c = cells[n]
    list[n] = c and {}
    for i = c and #c.parts or 0, 1, -1 do
      local o = c.parts[i]
      local all = widths[o.w] or { h = 0 }
      widths[o.w] = all
      local key = table.concat({ o.w, o.h, o.start, o.colour }, " ")
      if not seen[key] then
        seen[key] = all.h
        all[#all + 1] = { x = 0, y = all.h, w = o.w, h = o.h, start = o.start, colour = o.colour }
        all.h = all.h + o.h
      end
      for _, v in ipairs({ o.w, o.h, seen[key], o.x - x0, o.y - y0, (o.hf and 1 or 0) + (o.vf and 2 or 0) }) do
        list[n][#list[n] + 1] = v
      end
    end
  end
  local out = {}
  for w, all in pairs(widths) do
    if Native.there then
      out[w] = Native.call("objects", flat({}, all, 0, 0), sp.tiles.s, sp.bpp4, table.concat(sp.pal), w, all.h)
    else
      local px = draw(sp, all, w, all.h, 0, 0)
      for i = 1, #px do
        px[i] = px[i] or CLEAR
      end
      out[w] = table.concat(px)
    end
  end
  return out, list
end

-- All cells with their animations, in the form of src/rom/fieldsprites.lua: { w, h, count, rgba, anims }. Where that would
-- be large (M.LARGE px, or M.TALL lines, more than some graphics cards take) `pieces` and `cells` instead of rgba, as
-- the console has them: things that fall down the whole screen in 136 steps are the same few figures again and again,
-- 30 MB as finished pictures.
M.LARGE, M.TALL = 256 * 1024, 4096
function M.animated(cg, pl, ce, an)
  local sp, cells = open(cg, pl, ce), {}
  local x0, y0, x1, y1 = 0, 0, 1, 1
  for i = 0, sp.cells:u16(0) - 1 do
    Native.pause()
    sp.moved = firstTile(sp.cells, i)
    local oams, W, H, x, y = parts(sp, i)
    cells[i] = oams and { parts = oams, w = W, h = H, x = x, y = y } or false
    if oams then
      x0, y0, x1, y1 = math.min(x0, x), math.min(y0, y), math.max(x1, x + W), math.max(y1, y + H)
    end
  end
  local out = { w = x1 - x0, h = y1 - y0, count = sp.cells:u16(0), anims = {} }
  local rows, clear, list = {}, string.char(0, 0, 0, 0), {}
  local large = out.w * out.h * out.count > M.LARGE or out.h * out.count > M.TALL
  if large then
    out.pieces, out.cells = pieces(sp, cells, out.count, x0, y0)
  end
  for i = 0, large and -1 or out.count - 1 do
    Native.pause()
    local c = cells[i]
    if Native.there and c then
      flat(list, c.parts, -x0, i * out.h - y0)
    elseif c then
      c.px = draw(sp, c.parts, c.w, c.h, c.x, c.y)
    end
    for y = y0, Native.there and y0 - 1 or y1 - 1 do
      local row = {}
      for x = x0, x1 - 1 do
        local p = c
          and x >= c.x
          and x < c.x + c.w
          and y >= c.y
          and y < c.y + c.h
          and c.px[(y - c.y) * c.w + (x - c.x) + 1]
        row[#row + 1] = p or clear
      end
      rows[#rows + 1] = table.concat(row)
    end
  end
  if Native.there and not large then
    out.rgba = Native.call("objects", list, sp.tiles.s, sp.bpp4, table.concat(sp.pal), out.w, out.h * out.count)
  elseif not large then
    out.rgba = table.concat(rows)
  end
  local a = M.sections(an).KNBA -- animations: 16 bytes each, frames of 8 bytes, then what a frame shows
  local seqs, frames, data = a:u32(4), a:u32(8), a:u32(12)
  for i = 0, a:u16(0) - 1 do
    Native.pause()
    local list, first = { length = 0 }, frames + a:u32(seqs + 16 * i + 12)
    local kind = a:u16(seqs + 16 * i + 4)
    for f = 0, a:u16(seqs + 16 * i) - 1 do
      local what = data + a:u32(first + 8 * f)
      local flip = M.mirrored(kind, a, what)
      list.length = list.length + a:u16(first + 8 * f + 4)
      list[#list + 1] = {
        ax = flip and out.w + x0 or -x0,
        ay = -y0,
        bw = out.w,
        bh = out.h,
        flip = flip,
        frame = a:u16(what),
        ticks = a:u16(first + 8 * f + 4),
      }
      M.shifted(kind, a, what, list[#list])
    end
    out.anims[i] = list
  end
  return out
end

-- Numbers the makers wrote to the cells of a NCER (its part "UCAT"), as decimal digits. Lost Evolution has them for people:
-- { how much room they need, size of the shadow, x and y of what stands over the head } (0x02085490, 0x02085530).
function M.marks(ce)
  local k = M.sections(ce).KBEC
  local at = k and k.n >= 24 and k:u32(20) or 0
  if at == 0 or at + 16 > k.n or k:str(at, 4) ~= "TACU" then return {} end
  at = at + 8
  local out, list = {}, at + k:u32(at + 4)
  for i = 0, k:u16(at) - 1 do
    local v = k:s16(at + k:u32(list + 4 * i)) -- they are never longer
    local n = tonumber(("%x"):format(math.abs(v))) or 0 -- 0x26 means 26
    out[i + 1] = v < 0 and -n or n
  end
  return out
end

-- read(n) returns the four files of sprite n. Answers a function that gives sprite n, nil for those that are broken.
-- The last ones stay (src/cache.lua); keep: as in src/diskcache.lua.
function M.library(read, keep)
  keep = keep or function(_, make) return make() end
  local have = Cache.new(160)
  return function(n, colours)
    local key = colours and colours ~= n and n .. "-" .. colours or n
    local had = have:get(key)
    if had == nil then
      local ok, sprite = pcall(keep, "menu-" .. key, function() return M.animated(read(n, colours or n)) end)
      if not ok and Native.short(sprite) then error(sprite, 0) end
      had = have:put(key, ok and Fold.add(sprite) or false)
    end
    return had or nil
  end
end

-- A background picture, NCGR + NCLR + NSCR: the upper left w x h tiles of the screen as { w, h, rgba }.
-- Screens 64 tiles wide are kept as squares of 32 x 32, left to right, then down.
-- Colour 0 of each row (of the palette with 256 colours) is transparent.
-- more (optional): x, y = the first cell; cell(tx, ty) = where a cell stands in the list; tile(n) = reader and number
-- of the tile to draw instead of tile n, or nothing for an empty cell; swap = { [colour] = colour to take instead }.
function M.screen(cg, pl, sc, w, h, more)
  local rh, ns = M.sections(cg).RAHC, M.sections(sc).NRCS
  local size, toff = rh:u32(16), rh:u32(20)
  local D = Bytes.new(rh:slice(toff, math.min(rh.n, toff + size)))
  return M.compose(rh:u32(4) == 3, D, M.palette(pl), ns, ns:u16(0) / 8, 12, w, h, more)
end

-- For many pictures that share their colours and their screen of 32 tiles in a row: a function of the NCGR of one that
-- returns the rgba of the rows from `first` on, `h` of them. What they share is read only once.
function M.frames(pl, sc, first, h)
  local ns = M.sections(sc).NRCS
  if not Native.there or ns:u16(0) ~= 256 then
    return function(cg) return M.screen(cg, pl, sc, 32, h, { y = first }).rgba end
  end
  local cells, strip = ns:slice(12 + 64 * first, 12 + 64 * (first + h)), bytes(M.palette(pl))
  for i = 1, 256 do
    strip[i] = i > 1 and strip[i] or CLEAR
  end
  strip = table.concat(strip, "", 1, 256)
  return function(cg)
    local rh = M.sections(cg).RAHC
    local size, from = rh:u32(16), rh:u32(20)
    return (Native.call("cells", cells, 32, h, rh:slice(from, math.min(rh.n, from + size)), 0, rh:u32(4) == 3, strip))
  end
end

-- The same out of the bare parts without heads, a screen of just w x h tiles
function M.bare(tiles, colours, screen, w, h)
  local p, pal = Bytes.new(colours), {}
  for i = 0, p.n - 2, 2 do
    pal[#pal + 1] = colour(p:u16(i))
  end
  return M.compose(
    true,
    Bytes.new(tiles),
    pal,
    Bytes.new(screen),
    w,
    0,
    w,
    h,
    { cell = function(x, y) return y * w + x end }
  )
end

-- The end of M.compose in C++. Tiles that come from somewhere else are gathered first.
local function tiled(bpp4, D, colours, ns, start, w, h, cell, tile)
  local list, known, tiles, size = {}, {}, {}, bpp4 and 32 or 64
  local function entry(e)
    if not tile then return e end
    local from, n = tile(e % 1024, D)
    if not from then return 0 end -- the first one is empty
    tiles[1] = tiles[1] or ("\0"):rep(size)
    local s, at = from:slice(n * size, (n + 1) * size), #tiles
    tiles[at + 1] = s .. ("\0"):rep(size - #s)
    return e - e % 1024 + at % 1024 + floor(at / 1024) * 65536
  end
  for y = 0, h - 1 do
    Native.pause()
    for x = 0, w - 1 do
      local e = ns:u16(start + 2 * cell(x, y))
      known[e] = known[e] or entry(e)
      list[#list + 1] = known[e]
    end
  end
  local strip = {}
  for i = 0, 255 do
    strip[i + 1] = i > 0 and colours[i] or CLEAR
  end
  local from = tile and table.concat(tiles) or D.s
  local rgba = Native.call("cells", list, w, h, from, 0, bpp4, table.concat(strip))
  return { w = w * 8, h = h * 8, rgba = rgba }
end

-- D: the tiles, ns: a screen of `cols` tiles in a row from byte `start` on; the rest as above
function M.compose(bpp4, D, pal, ns, cols, start, w, h, more)
  local clear, colours = CLEAR, {}
  for i, c in ipairs(bytes(pal)) do
    colours[i - 1] = c
  end
  if more and more.swap then
    local new = {}
    for a, b in pairs(more.swap) do
      new[a] = colours[b]
    end
    for a, s in pairs(new) do
      colours[a] = s
    end
  end
  local x0, y0, tile = more and more.x or 0, more and more.y or 0, more and more.tile
  local cell = more and more.cell
    or function(tx, ty)
      if cols <= 32 then return ty * cols + tx end
      return 1024 * (rshift(ty, 5) * rshift(cols, 5) + rshift(tx, 5)) + band(ty, 31) * 32 + band(tx, 31)
    end
  if Native.there then
    return tiled(bpp4, D, colours, ns, start, w, h, function(x, y) return cell(x0 + x, y0 + y) end, tile)
  end
  local out, empty, known, size = {}, {}, {}, bpp4 and 32 or 64
  for y = 0, 7 do
    empty[y] = clear:rep(8)
  end
  -- What a cell shows: its eight rows. Most of a picture are cells that come again and again.
  local function paint(e)
    local from, n = D, band(e, 0x3FF)
    if tile then
      from, n = tile(n, D)
    end
    if not from then return empty end
    local rows, row, bank = {}, {}, bpp4 and rshift(e, 12) * 16 or 0
    for y = 0, 7 do
      local Y = band(e, 0x800) ~= 0 and 7 - y or y
      for x = 0, 7 do
        local X = band(e, 0x400) ~= 0 and 7 - x or x
        local q, v = n * size + (bpp4 and Y * 4 + rshift(X, 1) or Y * 8 + X), 0
        if q < from.n then
          v = from:u8(q)
          if bpp4 then
            v = X % 2 == 1 and rshift(v, 4) or band(v, 15)
            if v ~= 0 then v = v + bank end
          end
        end
        row[x + 1] = v ~= 0 and colours[v] or clear
      end
      rows[y] = table.concat(row, "", 1, 8)
    end
    return rows
  end
  local line = {}
  for ty = 0, h - 1 do
    for tx = 0, w - 1 do
      local e = ns:u16(start + 2 * cell(x0 + tx, y0 + ty))
      known[e] = known[e] or paint(e)
      line[tx] = known[e]
    end
    for y = 0, 7 do
      for tx = 0, w - 1 do
        out[#out + 1] = line[tx][y]
      end
    end
  end
  return { w = w * 8, h = h * 8, rgba = table.concat(out) }
end

return M
