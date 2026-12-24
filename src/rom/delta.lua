-- Files of an archive in another language: only what differs from the ROM, so that a ROM in one language can show the
-- pictures and letters of another. Made by tools/lang_pictures.lua.
--
-- u32 number of files, then for each: u8 length and name of the archive, u32 number in it, u32 size and u32 sum of the
-- file it is made from, u32 number of pieces, and the pieces: u32 length, u32 where it lies in the old file, or NEW and
-- the bytes themselves.
local Bytes = require("src.rom.bytes")
local M = {}
local NEW, KEY = 0xFFFFFFFF, 16

local function u32(v)
  return string.char(v % 256, math.floor(v / 256) % 256, math.floor(v / 65536) % 256, math.floor(v / 16777216))
end

-- Tells whether a file is the one that was meant (Adler-32 without its last step)
local function sum(s)
  local a, b = 1, 0
  for i = 1, #s do
    a = (a + s:byte(i)) % 65521
    b = (b + a) % 65521
  end
  return b * 65536 + a
end

-- The pieces that make `new` out of `old`
local function pieces(old, new)
  local at, out, i, from = {}, {}, 1, 1
  for k = #old - KEY + 1, 1, -1 do
    at[old:sub(k, k + KEY - 1)] = k
  end
  local function fresh(stop)
    if stop >= from then out[#out + 1] = u32(stop - from + 1) .. u32(NEW) .. new:sub(from, stop) end
  end
  while i <= #new do
    local same = old:sub(i, i + KEY - 1) == new:sub(i, i + KEY - 1) and i or at[new:sub(i, i + KEY - 1)]
    if same and i + KEY - 1 <= #new then
      fresh(i - 1)
      local n = KEY
      while i + n <= #new and same + n <= #old and old:byte(same + n) == new:byte(i + n) do
        n = n + 1
      end
      out[#out + 1] = u32(n) .. u32(same - 1)
      i = i + n
      from = i
    else
      i = i + 1
    end
  end
  fresh(#new)
  return u32(#out) .. table.concat(out)
end

-- files: { { archive, number, old, new }, ... }
function M.pack(files)
  local out = { u32(#files) }
  for _, f in ipairs(files) do
    out[#out + 1] = string.char(#f[1]) .. f[1] .. u32(f[2]) .. u32(#f[3]) .. u32(sum(f[3])) .. pieces(f[3], f[4])
  end
  return table.concat(out)
end

-- Returns change(archive, number, bytes) -> the bytes in the other language, or the same when they are not the ones it
-- was made from
function M.open(s)
  local r, at, files = Bytes.new(s), 4, {}
  for _ = 1, r:u32(0) do
    local n = r:u8(at)
    local name = r:str(at + 1, n)
    at = at + 1 + n
    files[name] = files[name] or {}
    files[name][r:u32(at)] = at + 4
    local count = r:u32(at + 12)
    at = at + 16
    for _ = 1, count do
      at = at + 8 + (r:u32(at + 4) == NEW and r:u32(at) or 0)
    end
  end
  return function(name, number, old)
    local p = old and files[name] and files[name][number]
    if not p or #old ~= r:u32(p) or sum(old) ~= r:u32(p + 4) then return old end
    local out, q = {}, p + 12
    for i = 1, r:u32(p + 8) do
      local n, from = r:u32(q), r:u32(q + 4)
      q = q + 8
      if from == NEW then
        out[i] = r:str(q, n)
        q = q + n
      else
        out[i] = old:sub(from + 1, from + n)
      end
    end
    return table.concat(out)
  end
end

return M
