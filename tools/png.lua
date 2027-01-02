-- PNG for tools that run without LÖVE: png(w, h, rgba) -> bytes of the file. Packed simply: repeats of the px to the left
-- and of the row above, with the codes that deflate has without a table. Pictures of the games get 10 to 30 times smaller.
local bit, ffi = require("bit"), require("ffi")
local band, bor, bxor, lshift, rshift = bit.band, bit.bor, bit.bxor, bit.lshift, bit.rshift

local crcs = ffi.new("uint32_t[256]")
for n = 0, 255 do
  local c = n
  for _ = 1, 8 do
    c = band(c, 1) == 1 and bxor(0xEDB88320, rshift(c, 1)) or rshift(c, 1)
  end
  crcs[n] = c
end

local function be32(v)
  return string.char(rshift(v, 24), band(rshift(v, 16), 255), band(rshift(v, 8), 255), band(v, 255))
end

local function part(name, data)
  local c, all = -1, name .. data
  local p = ffi.cast("const uint8_t *", all)
  for i = 0, #all - 1 do
    c = bxor(tonumber(crcs[band(bxor(c, p[i]), 255)]), rshift(c, 8))
  end
  return be32(#data) .. all .. be32(bit.bnot(c))
end

-- Codes are written from their highest bit on, all else from the lowest
local function turned(v, n)
  local out = 0
  for _ = 1, n do
    out, v = bor(lshift(out, 1), band(v, 1)), rshift(v, 1)
  end
  return out
end

-- The fixed codes of deflate (RFC 1951, 3.2.6) for bytes, the end (256) and lengths
local CODE, BITS = {}, {}
for v = 0, 287 do
  local code, n
  if v < 144 then
    code, n = 0x30 + v, 8
  elseif v < 256 then
    code, n = 0x190 + v - 144, 9
  elseif v < 280 then
    code, n = v - 256, 7
  else
    code, n = 0xC0 + v - 280, 8
  end
  CODE[v], BITS[v] = turned(code, n), n
end
-- length 3 to 258 -> its code, bits behind it and their value
local LENGTH = {}
do
  local code, from = 257, 3
  for extra = 0, 5 do
    for _ = 1, extra == 0 and 8 or 4 do
      for k = 0, 2 ^ extra - 1 do
        LENGTH[from + k] = { code, extra, k }
      end
      code, from = code + 1, from + 2 ^ extra
    end
  end
  LENGTH[258] = { 285, 0, 0 }
end

-- How a distance is written: bits and their number
local function distance(d)
  if d <= 4 then return turned(d - 1, 5), 5 end
  local extra, from = 1, 5
  local code = 4
  while d >= from + 2 ^ (extra + 1) do
    from, extra, code = from + 2 ^ (extra + 1), extra + 1, code + 2
  end
  if d >= from + 2 ^ extra then
    from, code = from + 2 ^ extra, code + 1
  end
  return bor(turned(code, 5), lshift(d - from, 5)), 5 + extra
end

local function deflate(raw, above)
  local n, p = #raw, ffi.cast("const uint8_t *", raw)
  local out, o = ffi.new("uint8_t[?]", math.ceil(n * 9 / 8) + 64), 0
  local hold, held = 0, 0
  local function put(v, count) -- count: up to 18, so that all fits into 32 bits
    hold = bor(hold, lshift(v, held))
    held = held + count
    while held >= 8 do
      out[o], o = band(hold, 255), o + 1
      hold, held = rshift(hold, 8), held - 8
    end
  end
  put(3, 3) -- the last block, with fixed codes
  local i = 0
  local leftCode, leftBits = distance(4)
  local upCode, upBits
  if above <= 32768 then
    upCode, upBits = distance(above)
  end
  while i < n do
    local most, left, up = math.min(258, n - i), 0, 0
    if i >= 4 then
      while left < most and p[i + left] == p[i + left - 4] do
        left = left + 1
      end
    end
    if upCode and i >= above and left < most then
      while up < most and p[i + up] == p[i + up - above] do
        up = up + 1
      end
    end
    local long = math.max(left, up)
    if long >= 4 then
      local l = LENGTH[long]
      put(CODE[l[1]], BITS[l[1]])
      if l[2] > 0 then put(l[3], l[2]) end
      if left >= up then
        put(leftCode, leftBits)
      else
        put(upCode, upBits)
      end
      i = i + long
    else
      put(CODE[p[i]], BITS[p[i]])
      i = i + 1
    end
  end
  put(CODE[256], BITS[256])
  put(0, 7) -- fills the last byte
  return ffi.string(out, o)
end

return function(w, h, rgba)
  assert(#rgba == 4 * w * h, "not four bytes for each px")
  local lines, a, b = {}, 1, 0
  for y = 0, h - 1 do
    lines[y + 1] = "\0" .. rgba:sub(4 * w * y + 1, 4 * w * (y + 1))
  end
  local raw = table.concat(lines)
  lines = nil
  local p = ffi.cast("const uint8_t *", raw)
  for i = 0, #raw - 1 do
    a = (a + p[i]) % 65521
    b = (b + a) % 65521
  end
  local sum = string.char(math.floor(b / 256), b % 256, math.floor(a / 256), a % 256)
  local head = be32(w) .. be32(h) .. "\8\6\0\0\0"
  return "\137PNG\r\n\26\n"
    .. part("IHDR", head)
    .. part("IDAT", "\120\1" .. deflate(raw, 4 * w + 1) .. sum)
    .. part("IEND", "")
end
