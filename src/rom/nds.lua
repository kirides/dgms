-- NDS cartridge file system (FNT + FAT): path -> {start, stop} byte offsets.
local Bytes = require("src.rom.bytes")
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
  local h, folders, seen = M.header(r), { [""] = 0xF000 }, {}
  local files = {}
  local function open(dir)
    seen[dir] = true
    if dir ~= "" then
      local up = dir:match("^(.*)/[^/]*$") or ""
      if not seen[up] then open(up) end
    end
    if not folders[dir] then return end
    local e, pre = h.fnt + folders[dir] % 0x1000 * 8, dir == "" and "" or dir .. "/"
    local p, fid = h.fnt + r:u32(e), r:u16(e + 4)
    while true do
      local n = r:u8(p)
      if n == 0 then break end
      local l = n % 128
      local name = pre .. r:str(p + 1, l)
      p = p + 1 + l
      if n >= 128 then
        folders[name] = r:u16(p)
        p = p + 2
      else
        rawset(files, name, { r:u32(h.fat + fid * 8), r:u32(h.fat + fid * 8 + 4) })
        fid = fid + 1
      end
    end
  end
  return setmetatable(files, {
    __index = function(_, path)
      local dir = path:match("^(.*)/[^/]*$") or ""
      if seen[dir] then return nil end
      open(dir)
      return rawget(files, path)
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
      local off = r:u32(s + 4 * k)
      out[#out + 1] = { path = path, off = off, rec = r:slice(s + off, s + off + size) }
    end
    n = n + 1
  end
  return out
end

-- An overlay of the main processor that is stored as it is: its bytes and the address it is loaded to.
function M.overlay(r, id)
  local entry = r:u32(0x50) + 32 * id
  local at = M.header(r).fat + 8 * r:u32(entry + 24)
  return r:slice(r:u32(at), r:u32(at + 4)), r:u32(entry + 4)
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
