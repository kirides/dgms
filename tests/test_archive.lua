-- Packed files: luajit tests/test_archive.lua   The .7z files were made with py7zr, by LZMA2 and LZMA, both with a
-- packed header; they hold a.txt, an empty file and games/b.nds.
package.path = "./?.lua;" .. package.path
require("src.lang")
local A = require("src.archive")
local function bytes(hex)
  return (hex:gsub("..", function(h) return string.char(tonumber(h, 16)) end))
end
local LZMA2 = bytes(
  "377abcaf271c00045068f488a601000000000000160000000000000074ccc8e3e004a6011f5d00371bcaeee1dd18c7a7832cb3c50760e4cb880246da"
    .. "1e29f2ff253409a79ac889078c410e9e5b79519aa22a4b7a08d793d6291f9b68e7d3acd8751119ef4a546427f120f1966d278407e7d293bb00cabee5"
    .. "194ba2813d21792565a47396b52507da3886cd5c088ab1c20bd3c88ba978bb2dc4f30f593a711c07438a84c5bf1a82f67a2db91492f39bcf715af950"
    .. "0f391c739fc1fde80054f6dd02775639137c554e9e8a43af65c9d9713fca7727e2fde6b65d92baac6c8660ce9edf7a31be96349557de85be72098399"
    .. "d82b68fe28f9148b578d9f5d56b1d6a25724379bc6520a9771904c7e266477ee2d172d0187f16ffe62bdb984934c7602f9f462e80c93e6cb731d1f21"
    .. "b233b428a40dd59dd2a4025d989f97cd9d3a23309ac88ecbec0000e0009400775d0000813307ae0fd538af0ed724d3feb3702209022605460af9b70f"
    .. "f732dcca1a56ad8d7276e3cf92c82509bb347bd6ffd5afbede7573c20b2139259efc5db6922dd1d448ac5f8eceb1a603f68f65820af6707fe7a78fe0"
    .. "91b7a1ad2506aa2902ec40e8113c67df75a7112e96d87a37f25e3e44a648000000001706812701097f00070b010001212101180c80950000"
)
local LZMA = bytes(
  "377abcaf271c00040c9f06bda60100000000000017000000000000004ebdcb4000371bcaeee1dd18c7a7832cb3c50760e4cb880246da1e29f2ff2534"
    .. "09a79ac889078c410e9e5b79519aa22a4b7a08d793d6291f9b68e7d3acd8751119ef4a546427f120f1966d278407e7d293bb00cabee5194ba2813d21"
    .. "792565a47396b52507da3886cd5c088ab1c20bd3c88ba978bb2dc4f30f593a711c07438a84c5bf1a82f67a2db91492f39bcf715af9500f391c739fc1"
    .. "fde80054f6dd02775639137c554e9e8a43af65c9d9713fca7727e2fde6b65d92baac6c8660ce9edf7a31be96349557de85be72098399d82b68fe28f9"
    .. "148b578d9f5d56b1d6a25724379bc6520a9771904c7e266477ee2d172d0187f16ffe62bdb984934c7602f9f462e80c93e6cb731d1f21b233b428a40d"
    .. "d59dd2a4025d989f97cd9d3a23309ac891f79f03fffe99949be0009400795d0000813307ae0fd538a3b65724d3feb37e31e2969bb0f6422f51a1fae0"
    .. "7d496f0371b7210c2774b970d06d5c2aa7acf50f2d4eae5e326942e690c12fe3fae108bdc44e7286d2b5635ef8019676d78a6eeb4e782afa66adeaef"
    .. "f2e2978d5800336236bdd437a9757b20d74ef66cba75a33765b154590aec80000000170681250109808100070b010001212101180c80950000"
)

local function long(n)
  return string.char(n % 256, math.floor(n / 256) % 256, math.floor(n / 65536) % 256, math.floor(n / 2 ^ 24))
end

local function get(s, name)
  for _, f in ipairs(A.files(s)) do
    if f.name == name then
      local d = f.read()
      assert(#d == f.size)
      return d
    end
  end
end
local rom = get(LZMA2, "games/b.nds")
assert(rom:sub(1, 16) == "0123456789ABA6RE" and #rom == 1186 and A.crc(rom) == 424863926)
assert(
  get(LZMA2, "a.txt") == "note\n"
    and get(LZMA, "a.txt") == "note\n"
    and get(LZMA, "games/b.nds") == rom
    and #A.files(LZMA) == 3
)

-- one wrong byte is noticed
local bad = LZMA2:sub(1, 200) .. string.char((LZMA2:byte(201) + 1) % 256) .. LZMA2:sub(202)
assert(not pcall(get, bad, "games/b.nds"))

-- a .zip without packing, a .tar, and both unpacked by the functions of LÖVE where they are packed
local function zip(name, data, method, flags)
  local two = function(n) return long(n):sub(1, 2) end
  local about = two(flags or 0)
    .. two(method)
    .. long(0)
    .. long(A.crc(data))
    .. long(#data)
    .. long(#data)
    .. two(#name)
    .. two(0)
  local head = "PK\3\4" .. two(20) .. about .. name .. data
  local list = "PK\1\2" .. two(20) .. two(20) .. about .. two(0) .. two(0) .. two(0) .. long(0) .. long(0) .. name
  return head .. list .. "PK\5\6" .. two(0) .. two(0) .. two(1) .. two(1) .. long(#list) .. long(#head) .. two(0)
end
local z = zip("b.nds", rom, 0)
assert(A.kind(z) == "zip" and get(z, "b.nds") == rom)
local ok, why = pcall(get, zip("b.nds", rom, 0, 1), "b.nds")
assert(not ok and why:find("password"), why)
ok, why = pcall(get, zip("b.nds", rom, 12), "b.nds")
assert(not ok and why:find("not supported"), why)
local function tar(name, data)
  local head = name
    .. ("\0"):rep(124 - #name)
    .. ("%011o\0"):format(#data)
    .. ("\0"):rep(20)
    .. "0"
    .. ("\0"):rep(100)
    .. "ustar\0"
    .. "00"
  return head .. ("\0"):rep(512 - #head) .. data .. ("\0"):rep(-#data % 512)
end
local t = tar("a.txt", "note\n") .. tar("b.nds", rom) .. ("\0"):rep(1024)
assert(A.kind(t) == "tar" and get(t, "b.nds") == rom and #A.files(t) == 2)
love = { data = {
  decompress = function(_, format)
    assert(format == "gzip")
    return t
  end,
} }
assert(get("\31\139 packed", "b.nds") == rom)
love.data.decompress = function() return rom end
assert(A.files("\31\139 packed")[1].read() == rom)
assert(A.kind(rom) == nil)
-- one written here
local made = A.zip({ { "a.txt", "note\n" }, { "empty", "" }, { "b.nds", rom } })
assert(
  A.kind(made) == "zip"
    and #A.files(made) == 3
    and get(made, "a.txt") == "note\n"
    and get(made, "empty") == ""
    and get(made, "b.nds") == rom
)
-- one that stays in its file: read piece by piece, the list and then what is asked for
local reads = 0
local files = A.zipped(function(at, n)
  reads = reads + 1
  return made:sub(at + 1, at + n)
end, #made, true)
assert(reads == 1 and #files == 3 or reads <= 3)
reads = 0
assert(files[3].name == "b.nds" and files[3].read() == rom and reads == 1)
local cut = made:sub(1, -30)
assert(not pcall(A.zipped, function(at, n) return cut:sub(at + 1, at + n) end, #cut, true))
print("archive tests passed")
