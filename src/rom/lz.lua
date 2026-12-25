-- Nintendo BIOS-style decompression: LZ77 (type 0x10) and RLE (type 0x30).
-- Input and output are Lua strings; anything else is returned unchanged.
local Native = require("src.native")
local unpack = unpack or table.unpack
local floor = math.floor

-- The bytes stand in one table that is used again for every file, and leave it as strings whenever it is full: a table
-- for each file would take 16 times its size and be garbage at once. LZ77 looks back over at most BACK bytes.
local BACK, FULL = 4096, 16384
local out = {}

-- The first n bytes of a table as strings of at most 4096, added to parts
local function hand(parts, bytes, n)
  for i = 1, n, 4096 do
    parts[#parts + 1] = string.char(unpack(bytes, i, math.min(i + 4095, n)))
  end
end

-- Hands over all but the last BACK of the o bytes and moves those to the front. Returns how many went.
local function shift(parts, o)
  local gone = o - BACK
  hand(parts, out, gone)
  for i = 1, BACK do
    out[i] = out[gone + i]
  end
  return gone
end

local function decomp(s)
  local t = s:byte(1)
  if t ~= 0x10 and t ~= 0x30 then return s end
  if Native.there then return Native.call("lz", s) end
  local n = s:byte(2) + s:byte(3) * 256 + s:byte(4) * 65536
  local parts, o, p = {}, 0, 5 -- n: bytes to come, counted from the front of the table; o: those that are there
  if t == 0x30 then
    while o < n do
      if o >= FULL then
        local gone = shift(parts, o)
        o, n = o - gone, n - gone
      end
      local f = s:byte(p)
      p = p + 1
      if f >= 0x80 then
        local v = s:byte(p)
        p = p + 1
        for _ = 1, (f % 128) + 3 do
          if o >= n then break end
          o = o + 1
          out[o] = v
        end
      else
        for _ = 1, (f % 128) + 1 do
          if o >= n then break end
          o = o + 1
          out[o] = s:byte(p)
          p = p + 1
        end
      end
    end
  else
    while o < n do
      if o >= FULL then
        local gone = shift(parts, o)
        o, n = o - gone, n - gone
      end
      local fl = s:byte(p)
      p = p + 1
      for _ = 0, 7 do
        if o >= n then break end
        if fl >= 128 then
          local x = s:byte(p) * 256 + s:byte(p + 1)
          p = p + 2
          local d = (x % 4096) + 1
          for _ = 1, floor(x / 4096) + 3 do
            if o >= n then break end
            o = o + 1
            out[o] = o > d and out[o - d] or 0
          end
        else
          o = o + 1
          out[o] = s:byte(p)
          p = p + 1
        end
        fl = (fl * 2) % 256
      end
    end
  end
  hand(parts, out, o)
  return table.concat(parts)
end

-- LZ77 with longer copies (type 0x11), as the films of Lost Evolution have it. Apart from the others, since plain data may
-- begin with this byte as well.
local function longer(s)
  assert(s:byte(1) == 0x11, "not packed this way")
  if Native.there then return Native.call("longer", s) end
  local n = s:byte(2) + s:byte(3) * 256 + s:byte(4) * 65536
  local bytes, o, p = {}, 0, 5
  while o < n do
    local fl = s:byte(p)
    p = p + 1
    for _ = 0, 7 do
      if o >= n then break end
      if fl >= 128 then
        local a, b, c, d = s:byte(p, p + 3)
        local kind, len, back = floor(a / 16), nil, nil
        if kind == 0 then
          len, back, p = a * 16 + floor(b / 16) + 0x11, (b % 16) * 256 + c, p + 3
        elseif kind == 1 then
          len, back, p = (a % 16) * 4096 + b * 16 + floor(c / 16) + 0x111, (c % 16) * 256 + d, p + 4
        else
          len, back, p = kind + 1, (a % 16) * 256 + b, p + 2
        end
        for _ = 1, math.min(len, n - o) do
          o = o + 1
          bytes[o] = bytes[o - back - 1] or 0
        end
      else
        o = o + 1
        bytes[o] = s:byte(p)
        p = p + 1
      end
      fl = (fl * 2) % 256
    end
  end
  local parts = {}
  hand(parts, bytes, o)
  return table.concat(parts)
end

return { decomp = decomp, longer = longer }
