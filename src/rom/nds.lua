-- NDS cartridge file system (FNT + FAT): path -> {start, stop} byte offsets.
local Bytes = require("src.rom.bytes")
local okumura = require("src.rom.okumura")
local pause = require("src.native").pause
local rest = require("src.slice").rest
local M = {}

-- What the readers read from: rom is the bytes of a whole ROM, or a src/rom/romfile.lua that leaves them in the file
function M.reader(rom) return type(rom) == "string" and Bytes.new(rom) or rom end

function M.header(r)
  return {
    title = r:str(0, 12):gsub("%z+$", ""),
    code = r:str(0x0C, 4),
    arm9_offset = r:u32(0x20),
    arm9_ram = r:u32(0x28),
    fnt = r:u32(0x40),
    fat = r:u32(0x48),
  }
end

-- { [path] = { from, to } }. A folder is read when something in it is asked for the first time, so do not walk through
-- this with pairs.
function M.files(r)
  local h, folders, seen, low = M.header(r), { [""] = 0xF000 }, {}, {} -- low: { [path in small letters] = path }
  local files = {}
  local function open(dir) -- in small letters, as the keys of folders and seen
    if dir ~= "" then
      local up = dir:match("^(.*)/[^/]*$") or ""
      if not seen[up] then open(up) end
    end
    if not folders[dir] then
      seen[dir] = true
      return
    end
    local e, pre = h.fnt + folders[dir] % 0x1000 * 8, dir == "" and "" or (low[dir] or dir) .. "/"
    local p, fid = h.fnt + r:u32(e), r:u16(e + 4)
    local names = 0
    while true do
      names = names + 1
      if names % 64 == 0 then pause() end -- others may ask for the same folder now, and read it themselves
      local n = r:u8(p)
      if n == 0 then break end
      local l = n % 128
      local name = pre .. r:str(p + 1, l)
      p = p + 1 + l
      if n >= 128 then
        folders[name:lower()], low[name:lower()] = r:u16(p), name
        p = p + 2
      else
        low[name:lower()] = name
        rawset(files, name, { r:u32(h.fat + fid * 8), r:u32(h.fat + fid * 8 + 4) })
        fid = fid + 1
      end
    end
    seen[dir] = true
  end
  return setmetatable(files, {
    __index = function(_, path)
      local small = path:lower()
      local dir = small:match("^(.*)/[^/]*$") or ""
      if not seen[dir] then open(dir) end
      return low[small] and rawget(files, low[small])
    end,
  })
end

-- dat/<dir>/<n> files: a u32 offset table followed by fixed-size records.
function M.records(r, files, dir, size)
  local out, n = {}, 0
  while files["dat/" .. dir .. "/" .. n] do
    local path = "dat/" .. dir .. "/" .. n
    local s = files[path][1]
    local cnt = r:u32(s) / 4
    for k = 0, cnt - 1 do
      rest()
      local off = r:u32(s + 4 * k)
      out[#out + 1] = { path = path, off = off, rec = r:slice(s + off, s + off + size) }
    end
    n = n + 1
  end
  return out
end

-- An overlay of the main processor: its bytes as they lie in the ROM, the address it is loaded to, and whether it is
-- packed. A patch may have packed it or not, whatever the original did.
function M.stored(r, id)
  local entry = r:u32(0x50) + 32 * id
  local at = M.header(r).fat + 8 * r:u32(entry + 24)
  return r:slice(r:u32(at), r:u32(at + 4)), r:u32(entry + 4), r:u8(entry + 31) % 2 == 1
end

-- The same, unpacked: bytes, address
function M.overlay(r, id)
  local s, from, packed = M.stored(r, id)
  return packed and okumura.backwards(s) or s, from
end

-- The main program, unpacked: bytes, address, and whether it is packed in the ROM. keep: only so many bytes at its end
local MAGIC = "\33\6\192\222" -- behind the addresses that the program needs to unpack itself
function M.program(r, keep)
  local h = M.header(r)
  local s = r:str(h.arm9_offset, r:u32(0x2C))
  local at = s:find(MAGIC, 1, true)
  local stop = at and at > 9 and Bytes.new(s):u32(at - 9) or 0 -- 0: it is not packed
  if stop == 0 then
    local tail = keep and s:sub(-keep) or s
    return tail, h.arm9_ram + #s - #tail, false
  end
  local tail, size = okumura.backwards(s:sub(1, stop - h.arm9_ram), keep)
  return tail, h.arm9_ram + size - #tail, true
end

-- The ROM with something else behind it: what is asked for from BEHIND on comes from s
M.BEHIND = 2 ^ 33
function M.extended(r, s)
  local own, out = Bytes.new(s), { n = r.n, close = r.close }
  for _, name in ipairs({ "u8", "u16", "u32", "s8", "s16", "str" }) do
    out[name] = function(_, o, n)
      if o >= M.BEHIND then return own[name](own, o - M.BEHIND, n) end
      return r[name](r, o, n)
    end
  end
  function out.slice(_, a, e) return out.str(out, a, e - a) end
  if r.view then
    function out.view(_, a, e) return r:view(a, e) end
  end
  return out
end

-- Read a whole file as a string.
function M.read(r, files, path)
  local f = files[path]
  if not f then return nil end
  return r:slice(f[1], f[2])
end

-- The same as a reader; of a ROM that stays in its file only the pieces that are used are read.
function M.open(r, files, path)
  local f = files[path]
  return r.view and r:view(f[1], f[2]) or Bytes.new(r:slice(f[1], f[2]))
end

return M
