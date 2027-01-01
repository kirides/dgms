-- The pictures behind a battle, dat/BTMAP (Dawn and Dusk: dat/btmap), numbered from 0. Of each number n:
--   <n>ac tiles, <n>as screen: the picture, 64 x 32 tiles of which 59 are used (472 x 256 pixels), more than the 256 x
--     192 the DS shows
--   <n>bc, <n>bs: things in front of the enemies, 64 x 64 tiles. The game lays the four squares of 32 x 32 side by
--     side; the last two end
--     at their first empty column (Dawn 0x0207DA60). It goes by faster than the picture (0x02251100): both reach their
--       ends together.
--   <n>ap colours of both
--   <n>a0n to <n>a7n, <n>b0n to <n>b7n: tiles that change, with <n>a0c and so on (0x022514C4). s16 each: ten numbers,
--     in the first file the
--     places of the enemies, x and y of their feet in the picture; the first and the last tile to replace; then steps
--       of { ticks, first
--     and last tile of the file } until -1, over and over.
-- All with the headers of Nintendo's tools (src/rom/nitro.lua), packed by run lengths.
-- Which one: the first number of an encounter group (Digimon World DS), the place (Dawn and Dusk, src/rom/dwmaps.lua)
-- or a script.
local Bytes = require("src.rom.bytes")
local Cache = require("src.cache")
local Fold = require("src.fold")
local Native = require("src.native")
local nitro = require("src.rom.nitro")
local Num = require("src.num")
local M = { w = 59, h = 32 }

local function changing(file, name, most)
  local list, owner = {}, {}
  for i = 0, (most or 8) - 1 do
    local s = file(name .. i .. "n")
    local c = s and #s >= 26 and file(name .. i .. "c")
    if not c then break end
    local r = Bytes.new(s)
    local rh = nitro.sections(c).RAHC
    local a =
      { first = r:s16(20), last = r:s16(22), steps = {}, ticks = 0, tiles = Bytes.new(rh:slice(rh:u32(20), rh.n)) }
    for o = 24, #s - 6, 6 do
      if r:s16(o) < 0 then break end
      a.steps[#a.steps + 1] = { ticks = r:s16(o), from = r:s16(o + 2) }
      a.ticks = a.ticks + r:s16(o)
    end
    if #a.steps > 0 then
      list[#list + 1] = a
      for n = a.first, a.last do
        owner[n] = a
      end
    end
  end
  return list, owner
end

-- One layer: { w, h, rgba, changes = { { x, y, ticks, steps, pictures = { [first tile] = picture } }, ... } }, plain
-- values that can be kept on the disk. cut: cells with tiles
-- that change are left out of rgba, where they may be see-through. most: how many files of changing tiles count.
local function layer(file, n, name, colours, w, h, cell, cut, most, keep)
  local c, s = file(n .. name .. "c"), file(n .. name .. "s")
  if not (c and s) then return nil end
  local list, owner = changing(file, n .. name, most)
  if #list > 0 then -- the part of the layer that each of them covers
    local ns = nitro.sections(s).NRCS
    for ty = 0, h - 1 do
      Native.pause()
      for tx = 0, w - 1 do
        local a = owner[ns:u16(12 + 2 * cell(tx, ty)) % 1024]
        if a then
          a.x1, a.y1 = math.min(a.x1 or tx, tx), math.min(a.y1 or ty, ty)
          a.x2, a.y2 = math.max(a.x2 or tx, tx), math.max(a.y2 or ty, ty)
        end
      end
    end
  end
  -- older versions kept the picture alone
  local out = keep("behind-" .. n .. name)
    or nitro.screen(c, colours, s, w, h, {
      cell = cell,
      tile = function(t, D)
        if cut and owner[t] then return nil end
        return D, t
      end,
    })
  out.changes = {}
  for _, a in ipairs(list) do
    Native.pause()
    if a.x1 then
      local pictures = {}
      for _, step in ipairs(a.steps) do
        pictures[step.from] = pictures[step.from]
          or nitro.screen(c, colours, s, a.x2 - a.x1 + 1, a.y2 - a.y1 + 1, {
            x = a.x1,
            y = a.y1,
            cell = cell,
            tile = function(t)
              if owner[t] == a then return a.tiles, t - a.first + step.from end
            end,
          })
      end
      out.changes[#out.changes + 1] =
        { x = 8 * a.x1, y = 8 * a.y1, ticks = a.ticks, steps = a.steps, pictures = pictures }
    end
  end
  return out
end

-- Gives each part of a layer that changes its step(ticks) -> picture
local function move(l)
  for _, a in ipairs(l and l.changes or {}) do
    a.step = function(ticks)
      local t, k = math.floor(ticks) % (a.ticks + 1), 1 -- the first step lasts one tick longer, as in the original
      while t > a.steps[k].ticks and k < #a.steps do
        t = t - a.steps[k].ticks
        k = k + 1
      end
      return a.pictures[a.steps[k].from]
    end
  end
end

local function square(tx, ty) return 1024 * math.floor(tx / 32) + ty * 32 + tx % 32 end

-- The strip in front: how many tiles wide it is, and where a cell of it stands
local function strip(s)
  local ns, used = nitro.sections(s).NRCS, {}
  for q = 2, 3 do
    local k = 0
    while k < 32 and ns:u16(12 + 2 * (1024 * q + k)) ~= 0 do
      k = k + 1
    end
    used[q] = k
  end
  return 64 + used[2] + used[3],
    function(tx, ty)
      if tx < 64 + used[2] then return square(tx, ty) end
      return 3 * 1024 + ty * 32 + tx - 64 - used[2]
    end
end

-- file(name) returns the unpacked file or nil. Returns a function: number -> the layer of the picture with places = { {
-- x, y }, ... } and front, the layer before the enemies, or nil; the last ones stay.
-- used: how many files of changing tiles the program names, { back =, front =, [number] = back of that picture }; nil:
-- all there are. Dawn and Dusk kept those of Digimon World DS beside new pictures they do not fit (names at 0x02256730
-- and 0x02256600 in Dawn). keep: as in src/diskcache.lua, for the pictures.
function M.new(file, used, keep)
  keep = keep or function(_, make) return make and make() end
  local have = Cache.new(3)
  local function make(n)
    local c, s, p, at = file(n .. "ac"), file(n .. "as"), file(n .. "ap"), file(n .. "a0n")
    if not (c and s and p) then return nil end
    local pic = layer(file, n, "a", p, M.w, M.h, square, false, used and (used[n] or used.back), keep)
    pic.places = {}
    if at and #at >= 20 then
      local r = Bytes.new(at)
      for i = 0, 4 do
        pic.places[i + 1] = { r:s16(4 * i), r:s16(4 * i + 2) }
      end
    end
    local fs = file(n .. "bs")
    if fs then
      local w, cell = strip(fs)
      pic.front = layer(file, n, "b", p, w, M.h, cell, true, used and used.front, keep)
    end
    return pic
  end
  return function(n)
    local pic = have:get(n)
    if pic == nil then
      -- all of it together: the files alone take longer to unpack than this to read
      pic = keep("field-" .. n, function() return make(n) end) or false
      if pic then
        move(pic)
        move(pic.front)
      end
      have:put(n, pic and Fold.add(pic))
    end
    return pic or nil
  end
end

-- Where the layer in front begins when the view of `view` pixels stands at `camera` in the picture
function M.ahead(pic, camera, view)
  local room = pic.w - view
  if room <= 0 then return (pic.front.w - view) / 2 end
  return Num.clamp(camera / room, 0, 1) * (pic.front.w - view)
end

return M
