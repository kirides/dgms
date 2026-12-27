-- Builds a tiny fake NDS image (FNT/FAT + an LZ77 file + dat/sk records) and checks the readers.
package.path = "./?.lua;" .. package.path
local Bytes = require("src.rom.bytes")
local nds = require("src.rom.nds")
local lz = require("src.rom.lz")

local function u16(v) return string.char(v % 256, math.floor(v / 256) % 256) end
local function u32(v) return u16(v % 65536) .. u16(math.floor(v / 65536)) end

-- files: root contains dir "dat" (id 0xF001) which contains "sk" (0xF002) with file "0"
-- and root file "hello.bin" (LZ compressed)
local plain = ("ABCD"):rep(10)
-- LZ77: 4 literals then one back-ref (disp 4, len 18) then one (disp 4, len 18)
local comp = string.char(0x10)
  .. u16(#plain % 65536)
  .. string.char(0)
  .. string.char(0x0C)
  .. "ABCD"
  .. string.char(0xF0, 0x03, 0xF0, 0x03)
local skrec = u32(5) .. u32(0xFFFFFFFF) .. u32(0xFFFFFFFF) .. u32(1) .. u32(11) .. u32(17) .. u32(90)
skrec = skrec .. ("\0"):rep(88 - #skrec)
skrec = skrec:sub(1, 84) .. u32(2) -- field 21 = degenerates to species 2
local skfile = u32(4) .. skrec

-- FNT main table: 3 dirs x 8 bytes
local sub0 = string.char(9) .. "hello.bin" .. string.char(0x83) .. "dat" .. u16(0xF001) .. string.char(0)
local sub1 = string.char(0x82) .. "sk" .. u16(0xF002) .. string.char(0)
local sub2 = string.char(1) .. "0" .. string.char(0)
local mainLen = 24
local fnt = u32(mainLen)
  .. u16(0)
  .. u16(3)
  .. u32(mainLen + #sub0)
  .. u16(1)
  .. u16(0xF000)
  .. u32(mainLen + #sub0 + #sub1)
  .. u16(1)
  .. u16(0xF001)
  .. sub0
  .. sub1
  .. sub2
local header = ("\0"):rep(0x200)
local fntOff = 0x200
local fatOff = fntOff + #fnt
local dataOff = fatOff + 16
local fat = u32(dataOff) .. u32(dataOff + #comp) .. u32(dataOff + #comp) .. u32(dataOff + #comp + #skfile)
local function put(s, off, v) return s:sub(1, off) .. v .. s:sub(off + #v + 1) end
header = put(header, 0x0C, "TEST")
header = put(header, 0x40, u32(fntOff))
header = put(header, 0x48, u32(fatOff))
local rom = header .. fnt .. fat .. comp .. skfile
local r = Bytes.new(rom)
local files = nds.files(r)
assert(files["hello.bin"], "hello.bin missing")
assert(files["dat/sk/0"], "dat/sk/0 missing")
local out = lz.decomp(nds.read(r, files, "hello.bin"))
assert(out == plain, "lz mismatch: " .. out)
local recs = nds.records(r, files, "sk", 88)
assert(#recs == 1 and #recs[1].rec == 88, "records")
assert(Bytes.new(recs[1].rec):u32(0) == 5 and Bytes.new(recs[1].rec):u32(84) == 2, "record fields")
-- RLE
local rle = string.char(0x30) .. u16(6) .. string.char(0) .. string.char(0x81, 0x41) .. string.char(0x01, 0x42, 0x43)
assert(lz.decomp(rle) == "AAAABC", "rle")
-- signed reads
assert(
  Bytes.new(string.char(0xFF, 0xFF, 0x34, 0x12)):s16(0) == -1
    and Bytes.new(string.char(0xFF, 0xFF, 0x34, 0x12)):s16(2) == 0x1234,
  "s16"
)
-- level growth: base stats at the base level, averaged floor((min + 0..range-1) / 10) per level above it
local Rules = require("data.rules")
local gain = { range = 20, min = 10 } -- rolls 1.0 .. 2.9, so 1 or 2, average 1.5
local growth = {
  gains = { [0] = { hp = gain, sp = gain, atk = gain, def = gain, spirit = gain, spd = gain } },
  exp = { [0] = { [5] = 77 } },
}
local sp =
  { base = { level = 5, statType = 0, growth = 0, hp = 100, sp = 50, atk = 20, def = 20, spirit = 20, spd = 20 } }
assert(Rules.stats(sp, 5, growth).hp == 100 and Rules.stats(sp, 9, growth).hp == 106, "growth")
assert(Rules.expPerLevel(5, sp, growth) == 77, "exp table")
-- field maps: a 16x8 picture of two tiles, the second one mirrored and in palette row 1
local Maps = require("src.rom.maps")
local tiles = u32(1) .. string.char(0x10) .. ("\0"):rep(31) -- pixel 1 of row 0 has colour 1
local cols = u32(32) .. (u16(0) .. u16(31) .. ("\0"):rep(28)) .. (u16(0) .. u16(31 * 1024) .. ("\0"):rep(28))
local pic = Maps.picture(tiles, cols, u16(16) .. u16(8) .. u16(0) .. u16(0x1400))
assert(pic.w == 16 and pic.h == 8 and #pic.index == 16 * 8, "picture size")
local rgba = Maps.rgba(pic)
local function px(x, y) return { rgba:byte((y * 16 + x) * 4 + 1, (y * 16 + x) * 4 + 4) } end
assert(px(1, 0)[1] == 255 and px(1, 0)[4] == 255 and px(0, 0)[4] == 0, "picture tile")
assert(px(14, 0)[3] == 255 and px(9, 0)[4] == 0, "picture flip and palette")
-- mask: 1 bit per pixel, lowest bit first; zones: one byte per 8x8 cell
local blocked = Maps.mask(u32(16) .. u32(2) .. string.char(0x02, 0x00, 0x00, 0x80))
assert(
  blocked(1, 0) and not blocked(0, 0) and blocked(15, 1) and not blocked(14, 1) and blocked(-1, 0) and blocked(16, 0),
  "mask"
)
local zone = Maps.zoneGrid(u32(2) .. u32(1) .. string.char(3, 0x1F))
assert(zone(7, 7) == 3 and zone(8, 0) == 15 and zone(16, 0) == nil, "zones")
-- script: if flag 5 is set use group 7, else group 9
local function w(...)
  local t = {}
  for i, v in ipairs({ ... }) do
    t[i] = u16(v)
  end
  return table.concat(t)
end
local code = Bytes.new(w(0x06, 7, 0x8005, 0xA3, 0, 7, 0x07, 4, 0xA3, 0, 9, 0x00))
local ops = require("data.games.dwds.scriptops")
assert(Maps.setup(code, ops, 0, { [5] = true })[0] == 7 and Maps.setup(code, ops, 0, {})[0] == 9, "zone groups")
-- an entrance that moves with story flag 5 (map 20 of Digimon World DS does this)
do
  local ops3 = setmetatable({ [0x21] = 6 }, { __index = ops })
  local moved = Bytes.new(w(0x06, 11, 0x8005, 0x21, 0, 1, 2, 3, 4, 0, 0x07, 8, 0x21, 0, 5, 6, 7, 8, 0, 0x00))
  local there, usual = select(3, Maps.setup(moved, ops3, 0, { [5] = true })), select(3, Maps.setup(moved, ops3, 0, {}))
  assert(there[0] and usual[0] and there[0].x1 ~= usual[0].x1, "entrances follow story flags")
end

-- damage, by hand: atk part (40 + 0.75*20) * 1 / 4 * (2 + 14/14) = 41.25; def part (10 + 10/2) * (0.4 + 14/64) = 9.28
local function fixed(v)
  return function(n) return math.min(n, v) end
end
local A = { level = 0, stats = { atk = 40, spirit = 20 } }
local D = { level = 0, stats = { def = 10, spirit = 10 }, eva = 0, resist = { 500, 1000 } }
local skill = { acc = 100, crit = 0, element = 0 }
assert(Rules.damage(A, D, skill, 14, fixed(6)) == 31, "damage") -- floor(31.97), random part 100%
skill.element = 2
assert(Rules.damage(A, D, skill, 14, fixed(6)) == 15, "resistance halves")
skill.crit = 100
local dmg, crit = Rules.damage(A, D, skill, 14, fixed(6))
assert(dmg == 22 and crit, "critical")
skill.acc = 0
assert(Rules.damage(A, D, skill, 14, fixed(6)) == nil, "miss")
assert(Rules.wildSpeed(50, fixed(11)) == 55 and Rules.wildSpeed(200, fixed(11)) == 208, "wild speed")
local rolls = { 11, 1 }
assert(Rules.wildSpeed(50, function() return table.remove(rolls, 1) end) == 45, "they can be slower, too")
-- script: place sprite 9 at 40, 50 in slot 4, turn it to the left
local _, things = Maps.setup(Bytes.new(w(0x25, 9, 40, 50, 0, 0x100, 0, 4, 0x6D, 4, 5, 0x00)), ops, 0, {})
assert(
  #things == 1 and things[1].sprite == 9 and things[1].x == 40 and things[1].y == 50 and things[1].dir == 5,
  "objects"
)
-- field sprite: two 8x8 frames, one animation of both
local FS = require("src.rom.fieldsprites")
local anim = w(0, 0, 0, 0, 0)
  .. w(4, 7, 6, 4, 1, 0, 5)
  .. w(4, 7, 6, 4, 0, 1, 3)
  .. ("\255\255"):rep(7)
  .. ("\254\255"):rep(7)
local fsp = FS.decode(
  anim,
  u32(2) .. u32(32) .. string.char(0x10) .. ("\0"):rep(31) .. ("\0"):rep(32),
  u16(0) .. u16(31) .. ("\0"):rep(28)
)
do -- a turn takes the box from the picture shown, but not from a sprite with a body of its own
  local thing = { sprite = { anims = fsp.anims }, w = 99, h = 99 }
  FS.turn(thing, 7)
  assert(thing.w ~= 99 and thing.h ~= 99)
  local person = { sprite = { anims = fsp.anims, body = { w = 16, h = 10 } }, w = 8, h = 10 }
  FS.turn(person, 7)
  assert(person.dir == 7 and person.w == 8 and person.h == 10)
end
fsp.outline = FS.outline(u32(8) .. u32(8) .. string.char(0x02) .. ("\0"):rep(7))
assert(
  fsp.w == 8
    and fsp.h == 8
    and fsp.count == 2
    and #fsp.rgba == 8 * 16 * 4
    and fsp.rgba:byte(5) == 255
    and fsp.rgba:byte(4) == 0,
  "field sprite"
)
assert(FS.at(fsp, 0, 4).frame == 0 and FS.at(fsp, 0, 5).frame == 1 and FS.at(fsp, 0, 8).flip, "animation")
assert(fsp.outline(1, 0) and not fsp.outline(0, 0) and not fsp.outline(9, 0), "outline")
print("rom reader tests passed")
