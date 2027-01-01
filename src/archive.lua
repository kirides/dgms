-- Writes and reads packed files.
--   A.zip({ { name, bytes }, ... }): a .zip with these files, not made smaller
-- Files inside packed ones: .zip, .7z, .gz, .tar and .tar.gz, told by their first bytes, not by their name.
--   A.kind(bytes): "zip", "7z", "gz", "tar" or nil
--   A.files(bytes, step): { { name, size, read = function() return bytes end }, ... }; raises an error (a text for the
--     player) when it can't.
--   A.zipped(read, size, trusted): the same for a .zip that stays in its file
--     Each of them also has where() -> its first byte in the .zip, how many bytes, are they packed (deflate)?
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

-- The files in a .zip that is read piece by piece: read(at, n) gives n bytes from place `at` (0: the first), size: of the
-- .zip. As A.files, but every file is read from the .zip when it is asked for. trusted: without looking at the checksums,
-- which costs a slow device more than the reading.
local SPARE = 64 -- bytes that the head of a file may have more than its name, which other programs write there
function A.zipped(read, size, trusted)
  local tail, e = read(math.max(0, size - 22), 22), nil
  if tail:sub(1, 4) ~= "PK\5\6" then tail = read(math.max(0, size - 22 - 65535), 22 + 65535) end
  for o = #tail - 22, 0, -1 do
    if tail:byte(o + 1) == 80 and tail:sub(o + 1, o + 4) == "PK\5\6" then
      e = o
      break
    end
  end -- the list is at the end
  if not e then error(T("archive.damaged"), 0) end
  local out, at, s = {}, 0, read(u32(tail, e + 16), u32(tail, e + 12))
  for _ = 1, u16(tail, e + 10) do
    if s:sub(at + 1, at + 4) ~= "PK\1\2" then error(T("archive.damaged"), 0) end
    local flags, method, packed, long, n =
      u16(s, at + 8), u16(s, at + 10), u32(s, at + 20), u32(s, at + 24), u16(s, at + 28)
    local head, name = u32(s, at + 42), s:sub(at + 47, at + 46 + n)
    local crc = not trusted and u32(s, at + 16) or nil
    if name:sub(-1) ~= "/" then
      out[#out + 1] = {
        name = name,
        size = long,
        where = function() -- its first byte in the .zip, how many there are, and whether they are packed
          if flags % 2 == 1 or method ~= 0 and method ~= 8 then return nil end
          local got = read(head, 30)
          return head + 30 + u16(got, 26) + u16(got, 28), packed, method == 8
        end,
        read = function()
          if flags % 2 == 1 then error(T("archive.locked"), 0) end
          if head + 30 + n + packed > size then error(T("archive.damaged"), 0) end
          local got = read(head, 30 + n + SPARE + packed) -- mostly all of it at once
          local from = 30 + u16(got, 26) + u16(got, 28)
          local data = from <= 30 + n + SPARE and got:sub(from + 1, from + packed) or read(head + from, packed)
          if method == 8 then
            data = inflate("deflate", data)
          elseif method ~= 0 then
            error(T("archive.method"), 0)
          end
          return checked(data, long, crc)
        end,
      }
    end
    at = at + 46 + n + u16(s, at + 30) + u16(s, at + 32)
  end
  return out
end

function open.zip(s)
  return A.zipped(function(at, n) return s:sub(at + 1, at + n) end, #s)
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
-- What the parts of the header are called
local END, HEADER, STREAMS, FILES, PACKED, UNPACKED, PARTS = 0, 1, 4, 5, 6, 7, 8
local SIZES, CRC, COUNTS, EMPTY, NAMES, PACKED_HEADER = 9, 10, 13, 14, 17, 23
local START = 32 -- bytes before the first stream

local function damaged() error(T("archive.damaged"), 0) end

-- Reads the numbers of a header h from byte `at` on
local Header = {}
Header.__index = Header
local function header(h, at) return setmetatable({ h = h, at = at }, Header) end

function Header:byte()
  self.at = self.at + 1
  return self.h:byte(self.at) or damaged()
end

function Header:str(n)
  self.at = self.at + n
  return self.h:sub(self.at - n + 1, self.at)
end

function Header:number() -- the ones at the top of the first byte count the bytes that follow
  local first, mask, v, k = self:byte(), 128, 0, 1
  while mask >= 1 do
    if first < mask then return v + first * k end
    first = first - mask
    v = v + self:byte() * k
    k, mask = k * 256, mask / 2
  end
  return v
end

function Header:numbers(n)
  local out = {}
  for i = 1, n do
    out[i] = self:number()
  end
  return out
end

function Header:bits(n)
  local out, b = {}, 0
  for i = 0, n - 1 do
    if i % 8 == 0 then b = self:byte() end
    out[i + 1] = floor(b / 2 ^ (7 - i % 8)) % 2 == 1
  end
  return out
end

function Header:digests(n)
  local has = self:byte() == 0 and self:bits(n) or nil
  local out = {}
  for i = 1, n do
    if not has or has[i] then
      out[i] = u32(self.h, self.at)
      self.at = self.at + 4
    end
  end
  return out
end

function Header:name() -- only for its ending and to show it
  local out = {}
  while true do
    local a, b = self:byte(), self:byte()
    if a == 0 and b == 0 then return table.concat(out) end
    out[#out + 1] = b == 0 and a < 128 and string.char(a) or "?"
  end
end

-- Where the packed streams are: the first byte, and the size of each
function Header:packedStreams()
  local from, n, sizes = START + self:number(), self:number(), {}
  local id = self:number()
  while id ~= END do
    if id == SIZES then
      sizes = self:numbers(n)
    elseif id == CRC then
      self:digests(n)
    end
    id = self:number()
  end
  return from, sizes
end

-- One folder: { coders = { { id, ins, outs, props } }, ins, outs }
function Header:folder()
  local f = { coders = {}, outs = 0, ins = 0 }
  for k = 1, self:number() do
    local b, c = self:byte(), { ins = 1, outs = 1 }
    c.id = self:str(b % 16)
    if floor(b / 16) % 2 == 1 then
      c.ins, c.outs = self:number(), self:number()
    end
    if floor(b / 32) % 2 == 1 then c.props = self:str(self:number()) end
    f.coders[k], f.outs, f.ins = c, f.outs + c.outs, f.ins + c.ins
  end
  self:numbers(2 * (f.outs - 1)) -- how the coders are connected
  return f
end

-- How the streams are packed: folders with { from, packed, size, crc }
function Header:folders(from, sizes)
  local out, stream = {}, 1
  self:number()
  local n = self:number()
  if self:byte() ~= 0 then error(T("archive.method"), 0) end
  for i = 1, n do
    local f = self:folder()
    local count = f.ins - f.outs + 1
    if count > 1 then self:numbers(count) end
    f.from, f.packed = from, sizes[stream] or 0
    for _ = 1, count do
      from = from + (sizes[stream] or 0)
      stream = stream + 1
    end
    out[i] = f
  end
  self:number()
  for _, f in ipairs(out) do
    f.size = self:numbers(f.outs)[1]
  end
  if self:number() == CRC then
    local crc = self:digests(n)
    for i, f in ipairs(out) do
      f.crc = crc[i]
    end
    self:number()
  end
  return out
end

-- The files in the folders: f.files = their sizes, f.crcs
function Header:parts(folders)
  local id = self:number()
  if id == COUNTS then
    for _, f in ipairs(folders) do
      f.files = {}
      for k = 1, self:number() do
        f.files[k] = f.size
      end
    end
    id = self:number()
  end
  local sized = id == SIZES
  for _, f in ipairs(folders) do
    local left = f.size
    for k = 1, #f.files - 1 do
      f.files[k] = sized and self:number() or 0
      left = left - f.files[k]
    end
    if #f.files > 0 then f.files[#f.files] = left end -- what is left over
  end
  if sized then id = self:number() end
  while id ~= END do
    if id ~= CRC then damaged() end
    local all = {}
    for _, f in ipairs(folders) do
      for k = 1, (#f.files ~= 1 or not f.crc) and #f.files or 0 do
        all[#all + 1] = { f, k }
      end
    end
    for i, crc in pairs(self:digests(#all)) do
      all[i][1].crcs[all[i][2]] = crc
    end
    id = self:number()
  end
end

function Header:streams()
  local from, sizes, folders, id = 0, {}, {}, self:number()
  if id == PACKED then
    from, sizes = self:packedStreams()
    id = self:number()
  end
  if id == UNPACKED then
    folders = self:folders(from, sizes)
    id = self:number()
  end
  for _, f in ipairs(folders) do
    f.files, f.crcs = { f.size }, {}
  end
  if id == PARTS then
    self:parts(folders)
    self:number()
  end
  return folders
end

-- The names of the files, and which of them are empty
function Header:files()
  local names, empty, n = {}, {}, self:number()
  local id = self:number()
  while id ~= END do
    local size = self:number()
    local after = self.at + size
    if id == EMPTY then
      empty = self:bits(n)
    elseif id == NAMES and self:byte() == 0 then
      for i = 1, n do
        names[i] = self:name()
      end
    end
    self.at = after
    id = self:number()
  end
  return names, empty
end

-- Folder f of the file s, unpacked
local function unfold(s, f, step)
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
    local d = require("src.lzma").new(step and function(n) step(n / f.size) end)
    local failed
    -- no pcall around it: step may be a yield, which must not cross one in every Lua
    if c.id == LZMA then
      failed = d.lzma(s, f.from + 1, c.props:byte(1), f.size)
    else
      failed = d.lzma2(s, f.from + 1)
    end
    if failed then damaged() end
    data = d.result()
  else
    error(T("archive.method"), 0)
  end
  return checked(data, f.size, f.crc)
end

open["7z"] = function(s, step)
  if u32(s, 20) == 0 then return {} end -- no header, no files
  local h = header(s, START + u32(s, 12) + u32(s, 16) * 2 ^ 32)
  local id = h:number()
  while id == PACKED_HEADER do
    h = header(unfold(s, h:streams()[1] or damaged()), 0)
    id = h:number()
  end
  if id ~= HEADER then damaged() end
  local folders, names, empty = {}, {}, {}
  id = h:number()
  if id == STREAMS then
    folders = h:streams()
    id = h:number()
  end
  if id == FILES then
    names, empty = h:files()
  end

  local last, bytes -- the folder that was unpacked last, for the next file in it
  local function whole(f)
    if last ~= f then
      bytes = unfold(s, f, step)
      last = f
    end
    return bytes
  end
  local out, i = {}, 0
  for _, f in ipairs(folders) do
    local from = 0
    for k, size in ipairs(f.files) do
      repeat -- folders and empty files have no stream
        i = i + 1
      until not empty[i]
      local start = from
      out[#out + 1] = {
        name = names[i] or "",
        size = size,
        read = function() return checked(whole(f):sub(start + 1, start + size), size, f.crcs[k]) end,
      }
      from = from + size
    end
  end
  return out
end

function A.files(bytes, step) return open[A.kind(bytes)](bytes, step) end

return A
