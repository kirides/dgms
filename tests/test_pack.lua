-- A ROM in compressed blocks reads the same as the whole one: luajit tests/test_pack.lua
package.path = "./?.lua;" .. package.path
local Bytes = require("src.rom.bytes")
-- stands in for zlib: one letter many times becomes short, all else grows
local unpacked = 0
love = {
  data = {
    compress = function(_, _, s)
      local c = s:sub(1, 1)
      return s == c:rep(#s) and "R" .. c .. #s or "=" .. s
    end,
    decompress = function(_, _, s)
      unpacked = unpacked + 1
      assert(s:sub(1, 1) == "R")
      return s:sub(2, 2):rep(tonumber(s:sub(3)))
    end,
  },
}
local Pack = require("src.rom.pack")

local noise, seed = {}, 7
for i = 1, 300000 do
  seed = (seed * 1103515 + 12345) % 2147483648
  noise[i] = string.char(math.floor(seed / 65536) % 256)
end
noise = table.concat(noise)
-- an empty head (no program, no list of files), noise, a long empty stretch, noise that ends inside a block
local rom = ("\0"):rep(0x200) .. noise:sub(1, 150000) .. ("\255"):rep(200000) .. noise:sub(1, 100001)
local a, last = Bytes.new(rom), 0
local packed = Pack.pack(rom, function(share)
  assert(share >= last and share <= 1)
  last = share
end)
assert(#packed < #rom - 100000 and last > 0)
assert(packed == Pack.pack(a), "from a reader")

local function file(s)
  local at, f = 0, { closed = false }
  function f.seek(_, o) at = o end
  function f.read(_, n)
    local r = s:sub(at + 1, at + n)
    at = at + #r
    return r
  end
  function f.close() f.closed = true end
  return f
end
local f = file(packed)
local b = Pack.open(f)
assert(b.n == #rom and b:str(0, b.n) == rom, "all of it")
for i = 0, 3000 do
  local o = i * 7919 % (#rom - 4)
  assert(a:u8(o) == b:u8(o) and a:u16(o) == b:u16(o) and a:u32(o) == b:u32(o), "at " .. o)
end
for i = 0, 400 do
  local o, n = i * 104729 % #rom, i * i % 80000
  assert(a:str(o, n) == b:str(o, n), "piece")
end
assert(b:str(#rom - 3, 10) == rom:sub(-3) and b:u8(#rom) == nil)
unpacked = 0
for o = 250000, 251000 do
  b:u8(o)
end
assert(unpacked <= 1, "a block that was just used is not unpacked again")
b.close()
assert(f.closed)
assert(
  not pcall(Pack.open, file("something else, longer than a head")) and not pcall(Pack.open, file(packed:sub(1, 40)))
)
local cut = Pack.open(file(packed:sub(1, #packed - 50)))
assert(not pcall(cut.str, cut, #rom - 40, 40), "cut off")
print("pack ok")
