-- Writes and reads packed files.
--   A.zip({ { name, bytes }, ... }): a .zip with these files, not made smaller
-- Files inside packed ones: .zip, .7z, .gz, .tar and .tar.gz, told by their first bytes, not by their name.
--   A.kind(bytes): "zip", "7z", "gz", "tar" or nil
--   A.files(bytes, step): { { name, size, read = function() return bytes end }, ... }; raises an error (a text for the
--     player) when it can't.
--   step(share) is called now and then with 0 to 1 while something slow goes on.
local T = require("src.lang").text
local A = {}
local floor = math.floor

local function u16(s, o)
  local a, b = s:byte(o + 1, o + 2)
  return b and a + b * 256 or error(T("archive.damaged"), 0)
end

local function u32(s, o) return u16(s, o) + u16(s, o + 2) * 65536 end

function A.kind(s)
  if s:sub(1, 2) == "\31\139" then return "gz" end
  if s:sub(1, 4) == "PK\3\4" then return "zip" end
  if s:sub(1, 6) == "7z\188\175\39\28" then return "7z" end
  if s:sub(258, 262) == "ustar" then return "tar" end
end

-- CRC-32, or nil where there is no bit library: a check that is worth having, not one to do without.
local hasBit, bit = pcall(require, "bit")
local crcs
function A.crc(s)
  if not hasBit then return nil end
  local bxor, band, rshift = bit.bxor, bit.band, bit.rshift
  if not crcs then
    crcs = {}
    for i = 0, 255 do
      local c = i
      for _ = 1, 8 do
        c = band(c, 1) == 1 and bxor(rshift(c, 1), 0xEDB88320) or rshift(c, 1)
      end
      crcs[i] = c
    end
  end
  local c, t = -1, crcs
  for i = 1, #s do
    c = bxor(rshift(c, 8), t[band(bxor(c, s:byte(i)), 255)])
  end
  return bxor(c, -1) % 2 ^ 32
end

local function checked(data, size, crc)
  if #data ~= size or crc and (A.crc(data) or crc) ~= crc then error(T("archive.damaged"), 0) end
  return data
end

local function inflate(format, s)
  local ok, out = pcall(love.data.decompress, "string", format, s)
  if not ok then error(T("archive.damaged"), 0) end
  return out
end

local open = {}

function open.gz(s, step)
  local out = inflate("gzip", s)
  if A.kind(out) == "tar" then return open.tar(out, step) end
  return { { name = "", size = #out, read = function() return out end } }
end

function open.tar(s)
  local out, at, long = {}, 0, nil
  local function text(o, n) return (s:sub(at + o + 1, at + o + n):match("^[^%z]*")) end
  while at + 512 <= #s and s:byte(at + 1) ~= 0 do
    local size, kind = tonumber(text(124, 12):match("[0-7]+") or "", 8), text(156, 1)
    if not size then error(T("archive.damaged"), 0) end
    local from = at + 512
    if kind == "L" then
      long = s:sub(from + 1, from + size):match("^[^%z]*") -- the name of the next one, when it is long
    elseif kind == "" or kind == "0" then
      out[#out + 1] =
        { name = long or text(0, 100), size = size, read = function() return s:sub(from + 1, from + size) end }
      long = nil
    elseif kind ~= "x" and kind ~= "g" then
      long = nil
    end
    at = from + math.ceil(size / 512) * 512
  end
  return out
end

function open.zip(s)
  local e
  for o = #s - 22, math.max(0, #s - 22 - 65535), -1 do
    if s:sub(o + 1, o + 4) == "PK\5\6" then
      e = o
      break
    end
  end -- the list is at the end
  if not e then error(T("archive.damaged"), 0) end
  local out, at = {}, u32(s, e + 16)
  for _ = 1, u16(s, e + 10) do
    if s:sub(at + 1, at + 4) ~= "PK\1\2" then error(T("archive.damaged"), 0) end
    local flags, method, packed, size, n =
      u16(s, at + 8), u16(s, at + 10), u32(s, at + 20), u32(s, at + 24), u16(s, at + 28)
    local head, name = u32(s, at + 42), s:sub(at + 47, at + 46 + n)
    local crc = u32(s, at + 16)
    if name:sub(-1) ~= "/" then
      out[#out + 1] = {
        name = name,
        size = size,
        read = function()
          if flags % 2 == 1 then error(T("archive.locked"), 0) end
          local from = head + 30 + u16(s, head + 26) + u16(s, head + 28)
          local data = s:sub(from + 1, from + packed)
          if method == 8 then
            data = inflate("deflate", data)
          elseif method ~= 0 then
            error(T("archive.method"), 0)
          end
          return checked(data, size, crc)
        end,
      }
    end
    at = at + 46 + n + u16(s, at + 30) + u16(s, at + 32)
  end
  return out
end

function A.zip(files)
  local function le(v, n)
    local out = {}
    for i = 1, n do
      out[i] = string.char(v % 256)
      v = floor(v / 256)
    end
    return table.concat(out)
  end
  local d = os.date("*t")
  local made = le(d.hour * 2048 + d.min * 32 + floor(d.sec / 2), 2)
    .. le((math.max(1980, d.year) - 1980) * 512 + d.month * 32 + d.day, 2)
  local body, list, at = {}, {}, 0
  for _, f in ipairs(files) do
    local name, data = f[1], f[2]
    local about = le(20, 2)
      .. le(0, 2)
      .. le(0, 2)
      .. made
      .. le(A.crc(data), 4)
      .. le(#data, 4)
      .. le(#data, 4)
      .. le(#name, 2)
      .. le(0, 2)
    body[#body + 1] = "PK\3\4" .. about .. name .. data
    list[#list + 1] = "PK\1\2" .. le(20, 2) .. about .. le(0, 10) .. le(at, 4) .. name
    at = at + #body[#body]
  end
  local index = table.concat(list)
  return table.concat(body)
    .. index
    .. "PK\5\6"
    .. le(0, 4)
    .. le(#files, 2)
    .. le(#files, 2)
    .. le(#index, 4)
    .. le(at, 4)
    .. le(0, 2)
end

-- 7z: at the end a header with lists of numbers, mostly packed itself. "Folders" are streams that hold one file or
-- several in a row.
local COPY, LZMA, LZMA2, DEFLATE, AES = "\0", "\3\1\1", "\33", "\4\1\8", "\6\241\7\1"
open["7z"] = function(s, step)
  local h, at = s, 0 -- what is read now: the file, or its header once that is unpacked
  local function byte()
    at = at + 1
    return h:byte(at) or error(T("archive.damaged"), 0)
  end
  local function number() -- the ones at the top of the first byte count the bytes that follow
    local first, mask, v, k = byte(), 128, 0, 1
    while mask >= 1 do
      if first < mask then return v + first * k end
      first = first - mask
      v = v + byte() * k
      k, mask = k * 256, mask / 2
    end
    return v
  end
  local function bits(n)
    local out, b = {}, 0
    for i = 0, n - 1 do
      if i % 8 == 0 then b = byte() end
      out[i + 1] = floor(b / 2 ^ (7 - i % 8)) % 2 == 1
    end
    return out
  end
  local function digests(n)
    local has = byte() == 0 and bits(n) or nil
    local out = {}
    for i = 1, n do
      if not has or has[i] then
        out[i] = u32(h, at)
        at = at + 4
      end
    end
    return out
  end

  local function streams()
    local from, sizes, folders = 0, {}, {}
    local id = number()
    if id == 6 then -- where the packed streams are
      from = 32 + number()
      local n = number()
      id = number()
      while id ~= 0 do
        if id == 9 then
          for i = 1, n do
            sizes[i] = number()
          end
        elseif id == 10 then
          digests(n)
        end
        id = number()
      end
      id = number()
    end
    if id == 7 then -- how they are packed
      number()
      local n = number()
      if byte() ~= 0 then error(T("archive.method"), 0) end
      local stream = 1
      for i = 1, n do
        local f = { coders = {}, outs = 0, ins = 0, from = from }
        for k = 1, number() do
          local b = byte()
          local idSize, c = b % 16, { ins = 1, outs = 1 }
          c.id = h:sub(at + 1, at + idSize)
          at = at + idSize
          if floor(b / 16) % 2 == 1 then
            c.ins, c.outs = number(), number()
          end
          if floor(b / 32) % 2 == 1 then
            local m = number()
            c.props = h:sub(at + 1, at + m)
            at = at + m
          end
          f.coders[k], f.outs, f.ins = c, f.outs + c.outs, f.ins + c.ins
        end
        for _ = 1, 2 * (f.outs - 1) do
          number()
        end
        local packed = f.ins - f.outs + 1
        if packed > 1 then
          for _ = 1, packed do
            number()
          end
        end
        f.packed = sizes[stream] or 0
        for _ = 1, packed do
          from = from + (sizes[stream] or 0)
          stream = stream + 1
        end
        folders[i] = f
      end
      number()
      for _, f in ipairs(folders) do
        f.sizes = {}
        for k = 1, f.outs do
          f.sizes[k] = number()
        end
        f.size = f.sizes[1]
      end
      id = number()
      if id == 10 then
        local crc = digests(n)
        for i, f in ipairs(folders) do
          f.crc = crc[i]
        end
        id = number()
      end
      id = number()
    end
    for _, f in ipairs(folders) do
      f.files, f.crcs = { f.size }, {}
    end
    if id == 8 then -- the files in them
      id = number()
      if id == 13 then
        for _, f in ipairs(folders) do
          f.files = {}
          for k = 1, number() do
            f.files[k] = f.size
          end
        end
        id = number()
      end
      if id == 9 then id = "sizes" end
      for _, f in ipairs(folders) do
        local left = f.size
        for k = 1, #f.files - 1 do
          f.files[k] = id == "sizes" and number() or 0
          left = left - f.files[k]
        end
        if #f.files > 0 then f.files[#f.files] = left end
      end
      if id == "sizes" then id = number() end
      while id ~= 0 do
        if id ~= 10 then error(T("archive.damaged"), 0) end
        local all, count = {}, 0
        for _, f in ipairs(folders) do
          if #f.files ~= 1 or not f.crc then
            for k = 1, #f.files do
              count = count + 1
              all[count] = { f, k }
            end
          end
        end
        for i, crc in pairs(digests(count)) do
          all[i][1].crcs[all[i][2]] = crc
        end
        id = number()
      end
      number()
    end
    return folders
  end

  local kept -- the last folder that was unpacked, for the next file in it
  local function whole(f, tell)
    if kept and kept.f == f then return kept.data end
    for _, c in ipairs(f.coders) do
      if c.id == AES then error(T("archive.locked"), 0) end
    end
    local c, data = f.coders[1], nil
    if #f.coders ~= 1 then error(T("archive.method"), 0) end
    if c.id == COPY then
      data = s:sub(f.from + 1, f.from + f.packed)
    elseif c.id == DEFLATE then
      data = inflate("deflate", s:sub(f.from + 1, f.from + f.packed))
    elseif c.id == LZMA or c.id == LZMA2 then
      local d, failed = require("src.lzma").new(tell and function(n) tell(n / f.size) end)
      -- no pcall around it: step may be a yield, which must not cross one in every Lua
      if c.id == LZMA then
        failed = d.lzma(s, f.from + 1, c.props:byte(1), f.size)
      else
        failed = d.lzma2(s, f.from + 1)
      end
      if failed then error(T("archive.damaged"), 0) end
      data = d.result()
    else
      error(T("archive.method"), 0)
    end
    data = checked(data, f.size, f.crc)
    kept = { f = f, data = data }
    return data
  end

  at = 32 + u32(s, 12) + u32(s, 16) * 2 ^ 32
  if u32(s, 20) == 0 then return {} end
  local id = number()
  while id == 23 do -- the header is packed itself
    local f = streams()[1] or error(T("archive.damaged"), 0)
    h, at = whole(f), 0
    id = number()
  end
  if id ~= 1 then error(T("archive.damaged"), 0) end
  local folders, names, empty = {}, {}, {}
  id = number()
  if id == 4 then
    folders = streams()
    id = number()
  end
  if id == 5 then
    local n = number()
    id = number()
    while id ~= 0 do
      local size = number()
      local after = at + size
      if id == 14 then
        empty = bits(n)
      elseif id == 17 and byte() == 0 then
        for i = 1, n do
          local name = {}
          while true do
            local a, b = byte(), byte()
            if a == 0 and b == 0 then break end
            name[#name + 1] = b == 0 and a < 128 and string.char(a) or "?" -- only for its ending and to show it
          end
          names[i] = table.concat(name)
        end
      end
      at = after
      id = number()
    end
  end
  local out, i = {}, 0
  for _, f in ipairs(folders) do
    local from = 0
    for k, size in ipairs(f.files) do
      i = i + 1
      while empty[i] do
        i = i + 1
      end -- folders and empty files have no stream
      local start = from
      out[#out + 1] = {
        name = names[i] or "",
        size = size,
        read = function() return checked(whole(f, step):sub(start + 1, start + size), size, f.crcs[k]) end,
      }
      from = from + size
    end
  end
  return out
end

function A.files(bytes, step) return open[A.kind(bytes)](bytes, step) end

return A
