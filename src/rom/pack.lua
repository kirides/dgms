-- A ROM in compressed blocks, about 45 % of its size: any place can be read without unpacking the rest. Kept instead of
-- a plain copy where storage is short (the browser, src/store.lua).
--   P.pack(rom, step): the packed bytes. rom: bytes or a src/rom/romfile.lua; step(share) is called now and then with 0
--     to 1
--   P.open(f): from an open file, of LÖVE or of Lua, a reader like src/rom/romfile.lua
-- Layout: "DWPACK01", size of the ROM, size of a block, then where each block starts and where the last one ends (all
-- 32 bit, from the start of the file), then the blocks as zlib. A block that does not get smaller is kept as it is: it
-- has its full size.
local bytes = require("src.rom.bytes")
local Romfile = require("src.rom.romfile")
local P = { BLOCK = 0x8000 }
local MAGIC, HEAD, KEEP = "DWPACK01", 16, 8

local function u32(v)
  return string.char(v % 256, math.floor(v / 256) % 256, math.floor(v / 65536) % 256, math.floor(v / 16777216))
end

function P.pack(rom, step)
  local r = type(rom) == "string" and bytes.new(rom) or rom
  local count = math.ceil(r.n / P.BLOCK)
  local at, places, out = HEAD + 4 * (count + 1), {}, {}
  for i = 1, count do
    local from = (i - 1) * P.BLOCK
    local s = r:str(from, math.min(P.BLOCK, r.n - from))
    local small = love.data.compress("string", "zlib", s)
    if #small >= #s then small = s end
    places[i], out[i] = u32(at), small
    at = at + #small
    if step and i % 8 == 0 then step(i / count) end
  end
  places[count + 1] = u32(at)
  return MAGIC .. u32(r.n) .. u32(P.BLOCK) .. table.concat(places) .. table.concat(out)
end

function P.open(f)
  local lua = io.type(f)
  local function get(at, n)
    if lua then
      f:seek("set", at)
    else
      f:seek(at)
    end
    return n > 0 and f:read(n) or ""
  end
  local head = get(0, HEAD)
  assert(#head == HEAD and head:sub(1, 8) == MAGIC, "This is no packed ROM.")
  local h = bytes.new(head)
  local size, block = h:u32(8), h:u32(12)
  local count = math.ceil(size / block)
  local places = bytes.new(get(HEAD, 4 * (count + 1)))
  assert(places.n == 4 * (count + 1), "The packed ROM is cut off.")
  local kept, order = {}, {} -- the last few blocks, unpacked
  local function piece(i)
    local s = kept[i]
    if s then return s end
    local from, to = places:u32(4 * i), places:u32(4 * i + 4)
    s = get(from, to - from)
    assert(#s == to - from, "The packed ROM is cut off.")
    local full = math.min(block, size - i * block)
    if #s < full then s = love.data.decompress("string", "zlib", s) end
    assert(#s == full, "The packed ROM is damaged.")
    kept[i] = s
    order[#order + 1] = i
    if #order > KEEP then kept[table.remove(order, 1)] = nil end
    return s
  end
  return Romfile.new(function(at, n)
    local out, stop = {}, math.min(at + n, size)
    while at < stop do
      local i = math.floor(at / block)
      local o = at - i * block
      local s = piece(i)
      if o > 0 or #s > stop - at then s = s:sub(o + 1, o + stop - at) end
      out[#out + 1] = s
      at = at + #s
    end
    return table.concat(out)
  end, size, function() f:close() end)
end

return P
