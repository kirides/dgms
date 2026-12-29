-- The two compressions of Digimon Story: Lost Evolution. Input and output are Lua strings.
local Native = require("src.native")
local unpack = unpack or table.unpack
local char, floor = string.char, math.floor
local M = {}

local function join(out, n)
  local parts = {}
  for i = 1, n, 4096 do
    parts[#parts + 1] = char(unpack(out, i, math.min(i + 4095, n)))
  end
  return table.concat(parts)
end

-- LZSS by Haruhiko Okumura, as in the .PAK files: u32 bytes that follow, then groups of eight with one byte of flags,
-- lowest bit first. 1 = a byte as it is, 0 = a, b: a copy of (b & 15) + 3 bytes from place a | (b & 0xF0) << 4 of a
-- window of 4096 bytes, which is empty at first and filled from 0xFEE on.
function M.expand(s, size)
  if Native.there then return Native.call("expand", s, size) end
  local out, o, p, last = {}, 0, 5, #s
  while o < size and p <= last do
    local flags = s:byte(p)
    p = p + 1
    for _ = 1, 8 do
      if o >= size or p > last then break end
      if flags % 2 == 1 then
        o = o + 1
        out[o] = s:byte(p)
        p = p + 1
      else
        local a, b = s:byte(p, p + 1)
        p = p + 2
        local n = b % 16
        -- how far back: the next byte goes to place (0xFEE + o) % 4096
        local back = (0xFEE + o - a - (b - n) * 16) % 4096
        if back == 0 then back = 4096 end
        for _ = 1, n + 3 do
          o = o + 1
          out[o] = out[o - back] or 0
        end
      end
      flags = floor(flags / 2)
    end
  end
  return join(out, math.min(o, size))
end

-- The main program and its overlays are packed from the end to the beginning (BLZ of the Nintendo SDK). s: the packed
-- bytes; keep: how many bytes at the end are wanted, all of them without it. Returns them, and how long the whole is.
function M.backwards(s, keep)
  local n = #s
  local a, b, c, head = s:byte(n - 7, n - 4)
  local d, e, f, g = s:byte(n - 3, n)
  local more = d + e * 256 + f * 65536 + g * 16777216
  if more == 0 then return keep and s:sub(-keep) or s, n end
  local r, stop, whole = n - head, n - (a + b * 256 + c * 65536), n + more
  local want = math.min(keep or whole, whole)
  local function filled(tail) -- what is before the packed part lies there as it is
    if #tail < want then tail = s:sub(1, whole - #tail):sub(-(want - #tail)) .. tail end
    return tail, whole
  end
  if stop >= 0 and Native.knows("backwards") then return filled((Native.call("backwards", s, r, stop, want))) end
  local out, o = {}, 0 -- from the last byte on
  while r > stop and o < want do
    local flags = s:byte(r)
    r = r - 1
    for _ = 1, 8 do
      if r <= stop then break end
      if flags >= 128 then
        local lo, hi = s:byte(r - 1, r)
        r = r - 2
        local len = floor(hi / 16) + 3
        local back = hi % 16 * 256 + lo + 3
        for _ = 1, len do
          o = o + 1
          out[o] = out[o - back] or 0
        end
        flags = flags - 128
      else
        o = o + 1
        out[o] = s:byte(r)
        r = r - 1
      end
      flags = flags * 2
    end
  end
  return filled(join(out, math.min(o, want)):reverse())
end

return M
