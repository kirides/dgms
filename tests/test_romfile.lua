-- A ROM that stays in its file reads the same as one in memory, and the list of files: luajit tests/test_romfile.lua
package.path = "./?.lua;" .. package.path
local Bytes, Romfile, nds = require("src.rom.bytes"), require("src.rom.romfile"), require("src.rom.nds")
local function u16(v) return string.char(v % 256, math.floor(v / 256) % 256) end
local function u32(v) return u16(v % 65536) .. u16(math.floor(v / 65536)) end

-- a made-up ROM: program at 0x4000, list of files with folders a, a/b and an empty one, then the files
local names = "\5hello"
  .. "\129a"
  .. u16(0xF001)
  .. "\129e"
  .. u16(0xF003)
  .. "\0"
  .. "\1x"
  .. "\129b"
  .. u16(0xF002)
  .. "\1y"
  .. "\0"
  .. "\4deep\0"
  .. "\0"
local at = { 32, 32 + 6 + 4 + 4 + 1, 0, 0 }
at[3] = at[2] + 2 + 4 + 2 + 1
at[4] = at[3] + 6
local fnt = u32(at[1])
  .. u16(0)
  .. u16(4)
  .. u32(at[2])
  .. u16(1)
  .. u16(0xF000)
  .. u32(at[3])
  .. u16(3)
  .. u16(0xF001)
  .. u32(at[4])
  .. u16(4)
  .. u16(0xF000)
  .. names
local noise, seed = {}, 7
for i = 1, 200000 do
  seed = (seed * 1103515 + 12345) % 2147483648
  noise[i] = string.char(math.floor(seed / 65536) % 256)
end
noise = table.concat(noise)
local FNT, FAT, DATA = 0x6000, 0x6400, 0x7000
local places = { { 0, 10 }, { 10, 70000 }, { 70000, 70001 }, { 90000, 200000 } }
local fat = ""
for _, p in ipairs(places) do
  fat = fat .. u32(DATA + p[1]) .. u32(DATA + p[2])
end
local head = ("TEST"):rep(3)
  .. "CODE"
  .. ("\0"):rep(16)
  .. u32(0x4000)
  .. u32(0)
  .. u32(0x02000000)
  .. u32(0x1800)
  .. ("\0"):rep(16)
  .. u32(FNT)
  .. u32(#fnt)
  .. u32(FAT)
  .. u32(#fat)
local function pad(s, n) return s .. noise:sub(1, n - #s) end
local rom = pad(pad(pad(pad(head, 0x4000) .. noise:sub(500, 500 + 0x17FF), FNT) .. fnt, FAT) .. fat, DATA) .. noise

local reads, bytes, closed = 0, 0, false
local function open()
  return Romfile.new(function(o, n)
    reads, bytes = reads + 1, bytes + n
    return rom:sub(o + 1, o + n)
  end, #rom, function() closed = true end)
end
local a, b = Bytes.new(rom), open()
assert(b.n == #rom and bytes < 0x2400, "only the program and the list are read at first")
for _, name in ipairs({ "u8", "u16", "u32", "s8", "s16" }) do
  for i = 0, 3000 do
    local o = i * 7919 % (#rom - 4)
    assert(a[name](a, o) == b[name](b, o), name .. " at " .. o)
  end
  for o = 0x7FF8, 0x8008 do
    assert(a[name](a, o) == b[name](b, o), "where two pages meet")
  end
end
for i = 0, 400 do
  local o, n = i * 104729 % #rom, i * i % 40000
  assert(a:str(o, n) == b:str(o, n) and a:slice(o, o + n) == b:slice(o, o + n), "piece")
end
assert(b:str(5, 0) == "" and b:str(#rom - 3, 10) == a:str(#rom - 3, 10) and b:u8(#rom) == nil)
local n = 0
for _ in pairs(b.pages) do
  n = n + 1
end
assert(n <= 32 and n == b.count, "it does not grow")
reads = 0
for o = 0x4000, 0x57FF do
  b:u8(o)
end
assert(reads == 0, "the program is in memory")

for _, r in ipairs({ a, open() }) do
  local files = nds.files(r)
  assert(files["nothing"] == nil and files["a/b/c/d"] == nil and files["e/x"] == nil and files["a"] == nil)
  assert(nds.read(r, files, "a/b/deep") == noise:sub(90001, 200000) and nds.read(r, files, "hello") == noise:sub(1, 10))
  assert(files["a/x"][2] == DATA + 70000 and files["a/y"][1] == DATA + 70000 and nds.read(r, files, "a/z") == nil)
  local f = nds.open(r, files, "a/x")
  assert(
    f:u8(0) == noise:byte(11)
      and f:u16(60000) == a:u16(DATA + 60010)
      and f:str(5, 9) == noise:sub(16, 24)
      and f:slice(69980, 80000) == noise:sub(69991, 70000)
  )
end
b.close()
assert(closed)
assert(not pcall(Romfile.new, function() return "" end, 0))

-- a file of Lua
local name = os.tmpname()
local f = assert(io.open(name, "wb"))
f:write(rom)
f:close()
local r = Romfile.file(assert(io.open(name, "rb")))
assert(r.n == #rom and r:str(100000, 5000) == a:str(100000, 5000))
r.close()
os.remove(name)
print("romfile ok")
