-- "Prepare pictures" (src/fill.lua) puts the same on the disk with C++ and several tasks at a time as without, and stops
-- when it is told to:  luajit tests/test_fill.lua [library of tests/native.sh] [places]
package.path = "./?.lua;" .. package.path
if arg[1] then package.preload["dgms.pictures"] = assert(package.loadlib(arg[1], "luaopen_dgms_pictures")) end
local PLACES = tonumber(arg[2]) or 12
local files, ffi = {}, require("ffi")
ffi.cdef("typedef struct { long s, ns; } spec; int clock_gettime(int, spec *);")
local spec = ffi.new("spec")
local function clock() -- by the wall: os.clock() counts all threads, but not on Windows
  if ffi.os == "Windows" then return os.clock() end
  ffi.C.clock_gettime(1, spec)
  return tonumber(spec.s) + tonumber(spec.ns) / 1e9
end
local function same(_, _, s) return s end
love = {
  timer = { getTime = clock },
  data = { compress = same, decompress = same },
  filesystem = {
    getInfo = function(p) return files[p] and { size = files[p].size or #files[p] } end,
    getDirectoryItems = function(p)
      local out = {}
      for path in pairs(files) do
        if path:sub(1, #p + 1) == p .. "/" then out[#out + 1] = path:sub(#p + 2) end
      end
      return out
    end,
    read = function(p) return files[p] end,
    write = function(p, s)
      files[p] = s
      return true
    end,
    append = function(p, s)
      if p:match("bin$") then -- in pieces: it grows large
        files[p] = files[p] or { size = 0 }
        files[p][files[p].size], files[p].size = s, files[p].size + #s
      else
        files[p] = (files[p] or "") .. s
      end
      return true
    end,
    newFile = function(p)
      local at, file = 0, {}
      function file.seek(_, n)
        at = n
        return true
      end
      function file.read(_, n)
        for from, s in pairs(files[p]) do
          if from ~= "size" and from <= at and at < from + #s then return s:sub(at - from + 1, at - from + n) end
        end
      end
      function file.close() end
      return file
    end,
    createDirectory = function() return true end,
    remove = function(p) files[p] = nil end,
  },
}
package.loaded["src.settings"] = { diskCache = true, reflections = true }
package.loaded["src.gfx"] = {}
local Native = require("src.native")
local there = Native.there
local Disk, Fill, Maps = require("src.diskcache"), require("src.fill"), require("src.rom.maps")

-- A game of its own: places of 512 x 512 px in three layers, which are packed as in the ROM
local char = string.char
local function u16(v) return char(v % 256, math.floor(v / 256) % 256) end
local function packed(s) -- LZ77 without any copies
  local out = { "\16" .. u16(#s % 65536) .. char(math.floor(#s / 65536)) }
  for i = 1, #s, 8 do
    out[#out + 1] = "\0" .. s:sub(i, i + 7)
  end
  return table.concat(out)
end
local rom, seed = {}, 99
local function dice(n)
  seed = seed * 16807 % 2147483647
  return seed % n
end
local colours, cells, d = { "\0\0\0\0" }, {}, ("\0"):rep(0x28) .. u16(3) .. u16(65535):rep(48)
for i = 1, 256 do
  colours[i + 1] = u16(dice(32768))
end
local function lay(n, l)
  local tiles = { "\0\0\0\0" }
  for i = 1, 8192 do
    tiles[i + 1] = u16(dice(3) == 0 and 0 or dice(65536))
  end
  for i = 1, 64 * 64 do
    cells[i] = u16(dice(65536))
  end
  rom[n .. l .. ".c"], rom[n .. l .. ".s"] =
    packed(table.concat(tiles)), packed(u16(512) .. u16(512) .. table.concat(cells))
end
for n = 0, 2 do
  for _, l in ipairs({ "a", "b", "c" }) do
    lay(n, l)
  end
end
local lz = require("src.rom.lz")
local function file(name)
  local n, rest = name:match("^(%d+)(.*)$")
  if rest == ".d" then return d end
  if rest == "a.p" then return table.concat(colours) end
  if rest == ".0t" or rest == ".a" then return u16(8) .. "\0\0" .. u16(8) .. "\0\0" .. ("\0"):rep(64) end
  if tonumber(n) == 5 then error("a broken place") end
  return lz.decomp(rom[tonumber(n) % 3 .. rest])
end
local rule = { colours = { "52bdff" }, moving = true }
local content = {
  species = {},
  game = {},
  maps = { count = PLACES, water = setmetatable({}, { __index = function() return rule end }) },
}
content.maps.info = function(i) return { picture = i } end

-- Menu sprites to 39: 20 is broken, 21 has not enough memory at first, 30 never has
local tried
local function menu(keep)
  tried = {}
  return require("src.rom.nitro").library(function() end, function(name)
    local n = tonumber(name:match("%d+"))
    tried[n] = (tried[n] or 0) + 1
    if n == 20 or n >= 40 then error("broken") end
    if n == 30 or n == 21 and tried[n] == 1 then error("not enough memory") end
    return keep(name, function() return { n = n } end)
  end)
end

local function run(native, stopAfter)
  files, Native.there = {}, native
  Disk.clear()
  local keep = Disk.keeper("test")
  content.maps.picture = function(n) return Maps.read(file, n, nil, keep) end
  content.menuSprite = menu(keep)
  local job, start = Fill.new({ id = "test" }, content), clock()
  repeat
    local over = job:step(stopAfter or 0.1)
    assert(over or job.progress >= 0 and job.progress <= 1, "goes on")
    if stopAfter then job.stop = true end
  until over
  local took, out = clock() - start, {}
  for name in files["cache/test/pictures.idx"]:gmatch("(%S+) %d+ %d+\n") do
    out[name] = assert(keep(name))
  end
  assert(Native.held() == 0, "nothing stays")
  return out, took, job
end

local function equal(a, b)
  if type(a) ~= "table" then return a == b end
  for k, v in pairs(a) do
    if not equal(v, b[k]) then return false end
  end
  for k in pairs(b) do
    if a[k] == nil then return false end
  end
  return true
end
local plain, slow, job = run(false)
local count = 0
for _ in pairs(plain) do
  count = count + 1
end
assert(count == 4 * (PLACES - 1) + 38 and job.done and not job.error, "all but what is broken")
assert(tried[21] == 2 and tried[30] == 2 and tried[20] == 1 and plain["menu-21"] and plain["menu-39"], "once more")
assert(tried[47] and not tried[80], "ends behind the last one")

print(("Lua %.2f s"):format(slow))
if there then
  local quick, took
  quick, took, job = run(true)
  assert(job.done and equal(plain, quick) and tried[21] == 2, "the same with C++")
  print(("C++ %.2f s"):format(took))
  local part
  part, took, job = run(true, 0.001)
  assert(not job.done and took < 5, "stops")
  for name, v in pairs(part) do
    assert(equal(v, plain[name]), "what is there is whole")
  end
end
print("ok")
