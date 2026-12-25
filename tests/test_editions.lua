-- The Japanese ROMs: what is other there, and texts under the numbers of the USA versions.
package.path = "./?.lua;" .. package.path
local Games, Words, Texts = require("src.games"), require("src.rom.words"), require("src.rom.dwtexts")
local Bytes, nds = require("src.rom.bytes"), require("src.rom.nds")
local function rom(code) return ("\0"):rep(12) .. code .. ("\0"):rep(64) end

local japan = require("data.games.japan")
for usa, japanese in pairs({ ADNE = "ADNJ", A3VE = "A3VJ", A6RE = "A6RJ" }) do
  local a, b = Games.find(rom(usa)), Games.find(rom(japanese))
  assert(a.id == b.id and a.reader == b.reader and a.arm9 == b.arm9, usa)
  assert(b.charset == japan and a.charset ~= japan and b.title ~= a.title and b.credits.file == a.credits.file)
  assert(b == Games.find(rom(japanese)), "always the same table")
end
assert(Games.find(rom("A3VJ")).title ~= Games.find(rom("A6RJ")).title)
assert(japan[1] == "0" and japan[304] == "bit" and japan.unset["よびらん"])
for code in pairs(japan) do
  assert(type(code) == "number")
end

-- Texts that stand further on in the file
local steps = { { 3, 1 }, { 5, 2 } }
for here, there in pairs({ [0] = 0, [2] = 2, [3] = 4, [4] = 5, [5] = 7, [9] = 11 }) do
  assert(Words.there(steps, here) == there and Words.here(steps, there) == here, here)
end
local function file(list)
  local texts = {}
  for i, s in ipairs(list) do
    texts[i] = s .. "\255\255"
  end
  return Texts.join(texts, #texts)
end
local function decode(b, at) return (b:str(at, b.n - at):match("^(.-)\255\255")) end
local raw, _, here = Words.messages(
  function(n) return Bytes.new(file({ "a", "b", "x", "c" })), n end,
  decode,
  { f = { { 2, 1 } } }
)
assert(raw("f", 1) == "b" and raw("f", 2) == "c" and raw("f", 3) == "" and raw("g", 2) == "x")
assert(here("f", 3) == 2 and here("g", 3) == 3)

-- Other files
local layout = {
  count = 4,
  files = { [1] = 2 },
  first = 2,
  per = 2,
  rows = { { 0, 1, 5, 0, 4, script = true }, { 1, 2, 5, 2, 4, script = true }, { 3, 1, 6, 0, 9, steps = true } },
}
local there = { [0] = file({ "zero" }), [2] = file({ "two" }), [5] = file({ "p", "-", "q", "r" }), [6] = file({ "s" }) }
local t = Texts.new(layout, function(n) return there[n] end)
local function read(n)
  local b = Bytes.new(t.open(n))
  local out = {}
  for i = 0, b:u32(0) / 4 - 1 do
    out[i + 1] = decode(b, b:u32(4 * i))
  end
  return table.concat(out, ",")
end
assert(read(0) == "zero" and read(1) == "two" and read(2) == "p,q" and read(3) == "r,s")
assert(t.ours(0) == 0 and t.ours(2) == 1 and t.ours(3) == 2 and t.step(0) == 3 and t.count(9) == 4)
local same = Texts.new(nil, function(n) return n end)
assert(same.open(7) == 7 and same.ours(7) == 7 and same.step(7) == 7 and same.count(7) == 7)

-- Names of files in capitals or not
local function u16(v) return string.char(v % 256, math.floor(v / 256)) end
local function u32(v) return u16(v % 65536) .. u16(math.floor(v / 65536)) end
local names = "\131dat" .. u16(0xF001) .. "\0"
local inner = "\5A.bin\0"
local fnt = u32(16) .. u16(0) .. u16(2) .. u32(16 + #names) .. u16(0) .. u16(0xF000) .. names .. inner
local s = ("\0"):rep(0x40) .. u32(0x60) .. u32(0) .. u32(0x60 + #fnt) .. u32(8)
s = s .. ("\0"):rep(0x60 - #s) .. fnt .. u32(1) .. u32(2)
local files = nds.files(nds.reader(s))
assert(files["DAT/a.BIN"][2] == 2 and files["dat/A.bin"] and not files["dat/b.bin"] and not files["x/a.bin"])
print("ok")
