-- Nintendo BIOS-style decompression: LZ77 (type 0x10) and RLE (type 0x30).
-- Input and output are Lua strings; anything else is returned unchanged.
local Native = require("src.native")
local unpack = unpack or table.unpack
local floor = math.floor

local function tostr(out, n)
  local parts = {}
  for i = 1, n, 4096 do
    parts[#parts + 1] = string.char(unpack(out, i, math.min(i + 4095, n)))
  end
  return table.concat(parts)
end

local function decomp(s)
  local t = s:byte(1)
  if t ~= 0x10 and t ~= 0x30 then return s end
  if Native.there then return Native.call("lz", s) end
  local n = s:byte(2) + s:byte(3) * 256 + s:byte(4) * 65536
  local out, o, p = {}, 0, 5
  if t == 0x30 then
    while o < n do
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
            out[o] = out[o - d] or 0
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
  return tostr(out, o)
end

-- LZ77 with longer copies (type 0x11), as the films of Lost Evolution have it. Apart from the others, since plain data may
-- begin with this byte as well.
local function longer(s)
  assert(s:byte(1) == 0x11, "not packed this way")
  if Native.there then return Native.call("longer", s) end
  local n = s:byte(2) + s:byte(3) * 256 + s:byte(4) * 65536
  local out, o, p = {}, 0, 5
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
          out[o] = out[o - back - 1] or 0
        end
      else
        o = o + 1
        out[o] = s:byte(p)
        p = p + 1
      end
      fl = (fl * 2) % 256
    end
  end
  return tostr(out, o)
end

return { decomp = decomp, longer = longer }
