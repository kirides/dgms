-- Field maps of Digimon World DS. Everything here was read from the game's own code unless it says "guess".
--
-- The view looks isometric, but the ROM has no isometric tiles: a map is one or two finished pictures made of ordinary
-- 8x8 tiles, plus a collision mask and an encounter-zone grid. Nothing in it needs depth sorting. Draw order, back to
-- front:
--   1. layer "a" (DS background 2, priority 3)
--   2. the characters, sorted by their y, smaller y first (0x020C53F0)
--   3. layer "b" (background 3, priority 2): tree tops, cliff edges and so on
--   4. layer "c" (background 1, priority 1), only on a few maps
-- `spriteOver` is the exception: on 24 maps the characters are drawn after layer b.
--
-- dat/MAP/<id>, id = 0..203, every file LZ or RLE packed:
--   <id><layer>.c  u32 + 4bpp 8x8 tiles       <id>a.p  u32 + BGR555 colours, for all layers; the programs
--                                             never name b.p and c.p, some of which hold wrong colours
--   <id><layer>.s  u16 w, u16 h in pixels, then one u16 per tile, row by row
--   <id>.0t        u32 w, u32 h, then 1 bit per PIXEL, lowest bit first, 1 = blocked (0x022008C8)
--   <id>.a         u32 w/8, u32 h/8, then one byte per 8x8 cell, low 4 bits = encounter zone (0x02201A64)
--   <id>.d         3 layers x {u16 on, s16 x, y, drifts, size, blends}, u16 evb, eva, character priority, then up to
--                  8 x {bank, first, last colour, step, kind, ticks}: colours that move (-1 = none). "drifts" would
--                  let a layer move by itself with x, y; it is 0 everywhere, so all layers follow the camera.
--   Blending (Dawn 0x02200D3C): colour * eva/16 + what lies below * evb/16, where the layer is not empty.
--   Moving colours (Dawn 0x022033BC, 0x0204D180, 0x0204D4A0, 0x0204C2B0): kind 0 goes round, kind 1 there and back,
--   each time after ticks + 1 frames; last < first turns it round. Guess: 60 frames in a second.
--
-- Overlay 3 holds one script per place (171). The script loads a picture (opcode 0x1D), sets trigger
-- rectangles in 8x8 cells (0x21), links zones to dat/ec groups (0xA3), places objects and people (0x25) and jumps to
-- another place's script (0x39) with the number of the rectangle to arrive in.
local bit = require("bit")
local Bytes = require("src.rom.bytes")
local nds = require("src.rom.nds")
local lz = require("src.rom.lz")
local mapscript = require("src.rom.mapscript")
local Words = require("src.rom.words")
local Native = require("src.native")
local Walk = require("src.walk")
local band, rshift = bit.band, bit.rshift
local char, floor = string.char, math.floor

local M = {}
-- Pictures are put together in plain memory where LuaJIT compiles that: a place has a million px.
local found, ffi = pcall(require, "ffi")
M.memory = found and jit ~= nil and jit.status() == true
local NONE = 0xFFFF

-- One layer -> { w, h, rgba } where rgba is a string for love.image.newImageData(w, h, "rgba8", rgba).
-- Colour 0 of each palette row is transparent.
-- Colours of a .p file: [number] = 4 bytes; the first of every sixteen is empty
function M.palette(P)
  local pal = {}
  for i = 0, floor((P.n - 4) / 2) - 1 do
    local v = P:u16(4 + 2 * i)
    local function c8(sh)
      local x = band(rshift(v, sh), 31)
      return floor(x * 255 / 31 + 0.5)
    end
    pal[i] = i % 16 == 0 and char(0, 0, 0, 0) or char(c8(0), c8(5), c8(10), 255)
  end
  return pal
end

-- The moving colours of a .d file: { from, count, step (negative = backwards), back (there and back), wait (frames) }
function M.cycles(d)
  local out = {}
  for o = 0x2A, math.min(d.n - 12, 0x2A + 7 * 12), 12 do
    local first, last = d:s16(o + 2), d:s16(o + 4)
    if d:s16(o) >= 0 then
      out[#out + 1] = {
        from = d:s16(o) * 16 + math.min(first, last),
        count = math.abs(last - first) + 1,
        step = last < first and -d:s16(o + 6) or d:s16(o + 6),
        back = d:s16(o + 8) == 1,
        wait = d:s16(o + 10) + 1,
      }
    end
  end
  return out
end

-- How far the colours of c have moved after `frames` frames; the first move is at once.
function M.shift(c, frames)
  local n = floor(frames / c.wait) + 1
  if c.back then
    local way = math.max(1, floor(c.count / math.abs(c.step)) - 1)
    n = n % (2 * way)
    if n > way then n = 2 * way - n end
  end
  return n * c.step % c.count
end

-- 256 colours of 4 bytes with the moving ones in their places
function M.colours(pal, cycles, frames)
  local out = {}
  for i = 0, 255 do
    out[i] = pal[i] or char(0, 0, 0, 0)
  end
  for _, c in ipairs(cycles) do
    local by = M.shift(c, frames)
    for i = 0, c.count - 1 do
      out[c.from + (i + by) % c.count] = pal[c.from + i] or out[c.from + i]
    end
  end
  return table.concat(out, "", 0, 255)
end

-- Whether one of the moving colours is among those that Native.call("cells") has seen, from colour `first` on
function M.uses(seen, moving, first)
  for v in pairs(moving or {}) do
    if v >= first and seen:byte(v + 1) == 1 then return true end
  end
  return false
end

-- A picture in 256 colours: { w, h, index, palette, moves }. index: one byte for each px, the number of its colour (0 =
-- empty); that is a quarter of what the colours themselves take. moving: { [colour] = true }, moves: uses one of them
function M.picture(c, p, s, moving)
  local C, P, S = Bytes.new(c), Bytes.new(p), Bytes.new(s)
  local w, h = S:u16(0), S:u16(2)
  local tw, th = w / 8, h / 8
  local used = false
  local function paint()
    local rows, cache = {}, {} -- cache: map entry -> 8 strings of 8 pixels
    local function tile(e)
      local t = cache[e]
      if t then return t end
      t = {}
      local off, hf, vf, pr = 4 + band(e, 0x3FF) * 32, band(e, 0x400) ~= 0, band(e, 0x800) ~= 0, rshift(e, 12) * 16
      for y = 0, 7 do
        local row, src = {}, off + (vf and 7 - y or y) * 4
        for x = 0, 7 do
          local X = hf and 7 - x or x
          local q = src + rshift(X, 1)
          local b = q < C.n and C:u8(q) or 0
          local v = X % 2 == 1 and rshift(b, 4) or band(b, 15)
          if moving and v ~= 0 and moving[pr + v] then used = true end
          row[x + 1] = char(v ~= 0 and pr + v or 0)
        end
        t[y] = table.concat(row)
      end
      cache[e] = t
      return t
    end
    for ty = 0, th - 1 do
      local line = {}
      for tx = 0, tw - 1 do
        line[tx + 1] = tile(S:u16(4 + 2 * (ty * tw + tx)))
      end
      for y = 0, 7 do
        local out = {}
        for i = 1, tw do
          out[i] = line[i][y]
        end
        rows[#rows + 1] = table.concat(out)
      end
    end
    return table.concat(rows)
  end
  local function quick()
    local out, tiles, known, count = ffi.new("uint8_t[?]", w * h), ffi.new("uint8_t[?]", w * h), {}, 0
    local from, to = ffi.cast("uint32_t *", tiles), ffi.cast("uint32_t *", out)
    local src, map = ffi.cast("const uint8_t *", C.s), ffi.cast("const uint8_t *", S.s)
    for ty = 0, th - 1 do
      for tx = 0, tw - 1 do
        local at = 4 + 2 * (ty * tw + tx)
        local e = map[at] + 256 * map[at + 1]
        local t = known[e]
        if not t then
          t, count = count, count + 1
          known[e] = t
          local first, across, down =
            4 + band(e, 0x3FF) * 32, band(e, 0x400) ~= 0 and 7 or 0, band(e, 0x800) ~= 0 and 7 or 0
          local bank = rshift(e, 12) * 16
          for i = 0, 63 do
            local q = first + rshift(i, 1)
            local v = q < C.n and src[q] or 0
            v = i % 2 == 1 and rshift(v, 4) or band(v, 15)
            if v ~= 0 then
              v = v + bank
              if moving and moving[v] then used = true end
              tiles[64 * t + 8 * bit.bxor(rshift(i, 3), down) + bit.bxor(band(i, 7), across)] = v
            end
          end
        end
        local a, b, step = 16 * t, (ty * 8 * w + tx * 8) / 4, w / 4
        for _ = 0, 7 do
          to[b], to[b + 1] = from[a], from[a + 1]
          a, b = a + 2, b + step
        end
      end
    end
    return ffi.string(out, w * h)
  end
  local whole = w % 8 == 0 and h % 8 == 0 and S.n >= 4 + 2 * tw * th
  if Native.there and whole then
    local index, seen = Native.call("cells", s:sub(5), tw, th, c, 4, true)
    return { w = w, h = h, index = index, palette = M.palette(P), moves = M.uses(seen, moving, 1) }
  end
  local index = M.memory and whole and quick() or paint()
  return { w = w, h = h, index = index, palette = M.palette(P), moves = used }
end

-- The 256 colours as one string, the first one empty
function M.strip(pal)
  local out = {}
  for i = 0, 255 do
    out[i + 1] = i > 0 and pal[i] or char(0, 0, 0, 0)
  end
  return table.concat(out)
end

-- The bytes of its colours
function M.rgba(pic)
  local clear, of = char(0, 0, 0, 0), {}
  for i = 0, 255 do
    of[char(i)] = i > 0 and pic.palette[i] or clear
  end
  if Native.there then return Native.call("paint", pic.index, M.strip(pic.palette)) end
  return (pic.index:gsub("[%z\1-\255]", of))
end

-- Collision mask -> function(x, y) in pixels, true = blocked. Outside the map is blocked.
function M.mask(s)
  local r = Bytes.new(s)
  local w, h = r:u32(0), r:u32(4)
  local function blocked(x, y)
    x, y = floor(x), floor(y)
    if x < 0 or y < 0 or x >= w or y >= h then return true end
    local i = y * w + x
    return floor(r:u8(8 + floor(i / 8)) / 2 ^ (i % 8)) % 2 == 1
  end
  Walk.whole[blocked] = Walk.bits(s, 8, w, h, true)
  return blocked, w, h
end

-- Zone grid -> function(x, y) in pixels, 0..15, or nil outside the map.
function M.zoneGrid(s)
  local r = Bytes.new(s)
  local w, h = r:u32(0), r:u32(4)
  return function(x, y)
    x, y = floor(x / 8), floor(y / 8)
    if x < 0 or y < 0 or x >= w or y >= h then return nil end
    return r:u8(8 + y * w + x) % 16
  end
end

-- Everything of a picture by its number; file(name) returns an unpacked file or nil. names: the layers the program
-- draws, "abc" without it; keep: as in src/diskcache.lua.
function M.read(file, n, names, keep)
  local cfgd = Bytes.new(file(n .. ".d"))
  local map = { layers = {}, number = n, keep = keep, spriteOver = cfgd:u16(0x28) < 3 }
  local p = file(n .. "a.p")
  local moving = {}
  map.cycles = M.cycles(cfgd)
  for _, c in ipairs(map.cycles) do
    for i = c.from, c.from + c.count - 1 do
      moving[i] = true
    end
  end
  map.palette = p and M.palette(Bytes.new(p))
  for i, l in ipairs({ "a", "b", "c" }) do
    local function make()
      local c, s = file(n .. l .. ".c"), file(n .. l .. ".s")
      if not (c and s) then return false end
      local pic = M.picture(c, p, s, moving)
      pic.palette = nil -- all layers have the same
      return pic
    end
    local pic = p and (names or "abc"):find(l) and (keep and keep("map-" .. n .. l, make) or not keep and make())
    if pic then
      pic.name, pic.palette = l, map.palette
      if cfgd:u16(12 * i - 2) ~= 0 then pic.blend = { cfgd:u16(0x26) / 16, cfgd:u16(0x24) / 16 } end
      map.layers[#map.layers + 1] = pic
    end
  end
  map.blocked, map.w, map.h = M.mask(file(n .. ".0t"))
  map.zone = M.zoneGrid(file(n .. ".a"))
  return map
end

-- How large the layers a, b and c of a picture are, { w, h } or false, and the priority of the characters
-- among them; nothing is painted.
function M.sizes(file, n, names)
  local out = { over = Bytes.new(file(n .. ".d")):u16(0x28) }
  for i, l in ipairs({ "a", "b", "c" }) do
    local s = (names or "abc"):find(l) and file(n .. l .. ".s")
    out[i] = s and { Bytes.new(s):u16(0), Bytes.new(s):u16(2) } or false
  end
  return out
end

-- Script decoding -------------------------------------------------------------
local STOP = { [0] = true, [0x03] = true, [0x38] = true, [0x39] = true }
local GOTO = { [0x01] = true, [0x07] = true } -- a[1] = words to skip, from a[1] itself
local BRANCH = {
  [0x06] = true,
  [0x16] = true,
  [0x32] = true,
  [0x33] = true,
  [0x34] = true,
  [0x35] = true,
  [0xB5] = true,
  [0xB6] = true,
  [0xC0] = true,
  [0xC4] = true,
  [0xC5] = true,
  [0x107] = true,
  [0x108] = true,
  [0x154] = true,
  [0x155] = true,
  [0x157] = true,
  [0x158] = true,
  [0x167] = true,
} -- skip a[1] words when the test fails

local function op(r, ops, p)
  local o = r:u16(p)
  local n = mapscript.size(r, p, ops)
  if not n then error(("map script: unknown opcode %d at %d"):format(o, p), 0) end
  local a = {}
  for i = 1, n do
    a[i] = r:u16(p + 2 * i)
  end
  return o, a, p + 2 + 2 * n
end

-- Every instruction the script at `start` can reach, without subroutines: { [offset] = {op, args, next} }.
function M.reach(r, ops, start)
  local seen, todo = {}, { start }
  while #todo > 0 do
    local p = table.remove(todo)
    while p and not seen[p] do
      local o, a, nx = op(r, ops, p)
      seen[p] = { op = o, args = a, next = nx }
      if STOP[o] then
        p = nil
      elseif GOTO[o] then
        p = p + 2 + 2 * a[1]
      elseif o == 0x04 then
        p = a[1] + a[2] * 65536
      else
        if BRANCH[o] then todo[#todo + 1] = p + 2 + 2 * a[1] end
        p = nx
      end
    end
  end
  return seen
end

local function rectangle(a)
  local f = a[6]
  return {
    x1 = a[2],
    y1 = a[3],
    x2 = a[4],
    y2 = a[5],
    always = f == 0,
    button = band(f, 0x10) ~= 0,
    dirs = { up = band(f, 1) ~= 0, left = band(f, 2) ~= 0, down = band(f, 4) ~= 0, right = band(f, 8) ~= 0 },
  }
end

-- Trigger rectangles, exits and picture number of one place.
-- triggers[k] = { x1, y1, x2, y2 (cells, inclusive), dirs = {up,left,down,right}, always, button }
-- exits[k] = { map = script index, trigger = rectangle to arrive in }
-- team: the script has the team follow the player (0x2B; everywhere but in the Computer Room, and never on a condition)
local function describe(r, ops, starts, index)
  local seen = M.reach(r, ops, starts[index])
  local order = {}
  for p in pairs(seen) do
    order[#order + 1] = p
  end
  table.sort(order)
  local d = { triggers = {}, exits = {} }
  for _, p in ipairs(order) do
    local i = seen[p]
    local a = i.args
    if i.op == 0x1D and not d.picture then
      d.picture = a[1]
    elseif i.op == 0x21 then
      d.triggers[a[1]] = rectangle(a)
    elseif i.op == 0x2B then
      d.team = true
    end
  end
  -- "if variable 2 (the rectangle just entered) == k" ... jump to another place
  for _, p in ipairs(order) do
    local i = seen[p]
    if i.op == 0x32 and i.args[2] == 2 then
      local k, q = i.args[3], i.next
      while seen[q] do
        local j = seen[q]
        if j.op == 0x38 or j.op == 0x39 then
          local target = starts.byOffset[j.args[1] + j.args[2] * 65536]
          if target and not d.exits[k] then d.exits[k] = { map = target, trigger = j.args[3] } end
          break
        elseif STOP[j.op] or GOTO[j.op] then
          break
        end
        q = j.next
      end
    end
  end
  return d
end

-- Follow a script from its start for one set of story flags. Returns the wild groups, { [zone] = dat/ec group id }, and
-- the objects and people it places, { { sprite, x, y (feet), slot, dir (0..7, see fieldsprites.lua) } }. Third, the
-- trigger rectangles as they are with these flags. Only flag tests are evaluated. Other tests are taken as true, and
-- subroutines (0x02) are not followed.
function M.setup(r, ops, start, flags)
  local p, out, objects, bySlot, triggers = start, {}, {}, {}, {}
  local function test(v) return (flags[band(v, 0x7FFF)] and 1 or 0) == rshift(v, 15) end
  for _ = 1, 2000 do
    local o, a, nx = op(r, ops, p)
    if STOP[o] then break end
    local skip = p + 2 + 2 * (a[1] or 0)
    if o == 0xA3 then
      out[a[1]] = a[2] ~= NONE and a[2] or nil
      p = nx
    elseif o == 0x21 then
      triggers[a[1]] = rectangle(a)
      p = nx
    elseif o == 0x25 then -- place a sprite: number, x, y, palette slot, u32 kind, slot
      local b = { sprite = a[1], x = a[2], y = a[3], slot = a[7], dir = 7 }
      objects[#objects + 1], bySlot[a[7]] = b, b
      p = nx
    elseif o == 0x6D then
      if bySlot[a[1]] then bySlot[a[1]].dir = a[2] end
      p = nx
    elseif GOTO[o] then
      p = skip
    elseif o == 0x04 then
      p = a[1] + a[2] * 65536
    elseif o == 0x06 then
      p = test(a[2]) and nx or skip
    elseif o == 0xB5 or o == 0xB6 then
      local all, any = true, false
      for i = 3, #a do
        if test(a[i]) then
          any = true
        else
          all = false
        end
      end
      if o == 0xB5 then
        p = all and nx or skip
      else
        p = any and nx or skip
      end
    elseif o == 0x32 and a[2] == 2 then
      p = skip -- "entered rectangle k": nobody has moved yet
    else
      p = nx
    end
  end
  return out, objects, triggers
end

-- Where the scripts of the places start: { [place] = offset, byOffset = { [offset] = place } }. A script may also go on
-- in the middle of another one: after the last battle of World DS the end begins at 0x33750, inside place 152, with a
-- picture and people of its own. Such an entrance counts as a place too, with the number INNER + offset; .of(number)
-- names the place it lies in. first..last: valid offsets.
local INNER = 0x100000
function M.starts(list, last)
  local own, first, byOffset = {}, math.huge, {}
  for i, p in pairs(list) do
    own[i], byOffset[p], first = p, i, math.min(first, p)
  end
  local starts = {
    byOffset = setmetatable(byOffset, {
      __index = function(_, p)
        if p > first and p < last then return INNER + p end
      end,
    }),
  }
  function starts.of(index)
    if type(index) ~= "number" or index < INNER then return index end
    local best
    for i, p in pairs(own) do
      if p <= index - INNER and (not best or p > own[best]) then best = i end
    end
    return best
  end
  for i, p in pairs(own) do
    starts[i] = p
  end
  return setmetatable(starts, {
    __index = function(_, i)
      if type(i) == "number" and i >= INNER then return i - INNER end
    end,
  })
end

-- Loader ----------------------------------------------------------------------
-- cfg: objects (file offset of the pointers to each picture's fixed objects), address (function(RAM address) -> file
-- offset), say (what scripts read: names, itemName, text, menu), gates (areas of the travel gate), ops (argument
-- counts), count (number of scripts), overlay (id), name (function(index) -> text or nil)
function M.new(r, files, cfg)
  local h = nds.header(r)
  local ovt = r:u32(0x50) + 32 * cfg.overlay
  local fid = r:u32(ovt + 24)
  local base = r:u32(h.fat + 8 * fid)
  local ov = Bytes.new(r:slice(base, r:u32(h.fat + 8 * fid + 4)))
  local list = {}
  for i = 0, cfg.count - 1 do
    list[i] = ov:u32(4 * i)
  end
  local starts = M.starts(list, ov.n)
  -- Scripts behind those of the maps, not places: the talk about favours
  if cfg.quests then
    local p = ov:u32(4 * cfg.quests.script)
    starts[cfg.quests.script] = p - p % 2
  end
  local function file(name)
    local s = nds.read(r, files, "dat/MAP/" .. name)
    return s and lz.decomp(s)
  end

  local maps = { count = cfg.count }
  local info = {}

  -- Cheap part: name, picture number, triggers, exits.
  function maps.info(index)
    if not starts[index] then return nil end
    if not info[index] then
      local d = describe(ov, cfg.ops, starts, index)
      d.index = starts.of(index) -- also what a saved game remembers
      Words.put(d, "name", cfg.name(d.index))
      info[index] = d
    end
    -- place 0 of World DS is empty: no picture, and none of the exits leads there
    return info[index].picture and info[index] or nil
  end

  -- flags: set of story flags, { [0x71] = true, ... }
  function maps.groups(index, flags) return (M.setup(ov, cfg.ops, starts[index], flags or {})) end

  maps.hasArrows = cfg.objects ~= nil -- the exit arrows are among the objects

  -- Objects and people of a place for these flags; .sprite is an id for content.fieldSprite, .dir its animation. First
  -- the fixed ones of the picture (7 x s16: sprite, x, y, animation, depth, priority, palette slot; ends with -1).
  -- Below priority 3 it is drawn over layer b; depth 64 sorts with the characters, 68 lies on the floor (portals), then
  -- those of the script.
  -- With flags == nil only the fixed ones.
  function maps.objects(index, flags)
    local out = {}
    local pic = maps.info(index).picture
    local p = cfg.objects and pic and r:u32(cfg.objects + 4 * pic) or 0
    p = p ~= 0 and cfg.address(p)
    while p and r:s16(p) >= 0 do
      out[#out + 1] = {
        sprite = r:u16(p),
        x = r:s16(p + 2),
        y = r:s16(p + 4),
        dir = r:s16(p + 6),
        over = r:s16(p + 10) < 3,
        depth = (64 - r:s16(p + 8)) / 4,
      }
      p = p + 14
    end
    if not flags then return out end
    local _, placed = M.setup(ov, cfg.ops, starts[index], flags)
    for _, o in ipairs(placed) do
      out[#out + 1] = o
    end
    return out
  end

  -- Where a character stands after arriving in a rectangle, and which way it looks: away from the exit
  -- (0x02093714 uses the rectangle's lower right cell). Story flags may put a rectangle elsewhere.
  function maps.arrival(index, trigger, flags)
    local t = flags and select(3, M.setup(ov, cfg.ops, starts[index], flags))[trigger]
      or maps.info(index).triggers[trigger]
    if not t then return nil end
    return t.x2 * 8, t.y2 * 8
  end

  -- The code of a script: bytes, where it starts, argument counts
  function maps.code(index) return ov, starts[index], cfg.ops end

  -- The running script of a place, see mapscript.lua. state: { flags, vars, items, party, rank } (saved by the game).
  -- more: further fields of its environment, for scripts that are not places.
  function maps.script(index, state, host, more)
    if not (starts[index] or more and more.start) then return nil end
    local say = cfg.say(state)
    local env = {
      code = ov,
      ops = cfg.ops,
      start = index and starts[index],
      mapOf = function(p) return starts.byOffset[p] end,
      flags = state.flags,
      vars = state.vars,
      items = state.items,
      rank = state.rank,
      host = host,
      party = function()
        local set = {}
        for _, l in ipairs({ state.party, state.reserve or {} }) do
          for _, m in ipairs(l) do
            set[m.id] = true
          end
        end
        return set
      end,
      names = say.names,
      itemName = say.itemName,
      text = say.text,
      menu = say.menu,
      quests = cfg.quests,
      gates = cfg.gates,
    }
    for k, v in pairs(more or {}) do
      env[k] = v
    end
    return mapscript.new(env)
  end
  -- Script n that belongs to no place: a scene somebody else starts, see farmscript.lua
  function maps.play(n, state, host, more)
    more.start = ov:u32(4 * n)
    return maps.script(nil, state, host, more)
  end

  -- Everything needed to show and walk one place. Not cached: the pictures are large.
  function maps.load(index)
    local d = maps.info(index)
    if not d then return nil end
    local map = maps.picture(d.picture)
    map.info = d
    return map
  end

  -- The same for a picture by its number; some belong to no place (the farms).
  function maps.picture(n) return M.read(file, n, nil, cfg.keep) end
  function maps.sizes(n) return M.sizes(file, n) end
  return maps
end

return M
