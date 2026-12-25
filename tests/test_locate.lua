-- Tables found by signatures, on a program made up here: luajit tests/test_locate.lua
package.path = "./?.lua;" .. package.path
local L, nds, Bytes = require("src.rom.locate"), require("src.rom.nds"), require("src.rom.bytes")
local RAM, SIZE = L.RAM, L.SIZE
local function u32(v)
  return string.char(v % 256, math.floor(v / 256) % 256, math.floor(v / 65536) % 256, math.floor(v / 16777216) % 256)
end
local seed = 5
local function noise(n)
  local out = {}
  for i = 1, n do
    seed = (seed * 1103515 + 12345) % 2147483648
    out[i] = u32(0xE0000000 + seed % 0x1000000) -- no jump and no load
  end
  return table.concat(out)
end

-- A program: code that loads the addresses of tables 1 to 3, a jump, then four tables. gap: bytes between both
local code, tables = {}, {}
for i = 1, 3 do
  code[i] = { noise(12), noise(9) }
end
for i = 1, 4 do
  tables[i] = noise(64)
end
local function program(gap, own, jump)
  own = own or tables
  local start, at = RAM + 3 * 4 * 25 + gap, {}
  for i = 1, 4 do
    at[i] = start + (i - 1) * 256
  end
  local out = {}
  for i = 1, 3 do -- 12 words, load, jump, 9 words, address, 0
    out[i] = code[i][1] .. u32(0xE59F0000 + 4 * 9) .. u32(0xEB000000 + jump) .. code[i][2] .. u32(at[i]) .. u32(0)
  end
  return table.concat(out) .. ("\0"):rep(gap) .. table.concat(own), at
end

local first, was = program(0, nil, 5)
local function row(s, o, off)
  local a, b = L.sums(L.words(s), o / 4 + 1)
  return { a, b, off }
end
local list = {}
for i = 1, 4 do
  list[was[i]] = {
    code = i < 4 and row(first, (i - 1) * 100 + 4 * 8, 4) or {},
    data = row(first, was[i] - RAM + 32, 32),
  }
end
assert(L.loaded(first, 48) == was[1] and not L.loaded(first, 44))
assert(L.words(first)[14] == 0xEB000000 and L.words(first)[24] == 1, "a jump and an address count as such")
local function find(s) return L.search({ { -1, s, RAM } }, list) end
local function all(moves, at)
  for i = 1, 4 do
    if moves[was[i]] ~= at[i] then return false end
  end
  return true
end
assert(all(find(first), was))
local second, at = program(0x340, nil, 77)
local moves, missing = find(second)
assert(#missing == 0 and all(moves, at) and at[1] ~= was[1], "everything moved")

-- written anew, as the names in a translation: the code still says where. The old table may still be there.
local other = { tables[1], noise(64), tables[3], tables[4] }
second, at = program(0x340, other, 1)
second = second .. tables[2]
assert(all(find(second), at), "the code decides")

-- the code changed too: it lies between two that moved by the same
second = second:sub(1, 132) .. noise(8) .. second:sub(165)
moves, missing = find(second)
assert(#missing == 0 and moves[was[2]] == RAM + #second - 256 or moves[was[2]] == at[2])
second = second:sub(1, #second - 256)
moves, missing = find(second)
assert(#missing == 0 and moves[was[2]] == at[2], "from its neighbours")
-- the last one has no neighbour behind it, but it goes on with a row of tables of one size
local unread = { tables[1], tables[2], tables[3], noise(64) }
second, at = program(0x340, unread, 1)
moves, missing = find(second)
assert(#missing == 0 and moves[was[4]] == at[4], "a row")
list[was[4] + 4], list[was[4]] = list[was[4]], nil
moves, missing = find(second)
assert(#missing == 1 and missing[1] == was[4] + 4 and not moves[was[4] + 4])
list[was[4]], list[was[4] + 4] = list[was[4] + 4], nil

-- a table of names is known by how it is built, when there is only one with so many
local function u16(v) return u32(v):sub(1, 2) end
local function names(n, letter)
  local head, body = "", ""
  for i = 1, n do
    head = head .. u32(4 * n + #body)
    body = body .. u16(letter):rep(i % 3) .. u16(0xFFFF)
  end
  local s = head .. body
  return s .. ("\0"):rep(-#s % 4)
end
assert(L.names(names(30, 7), 0) == 30 and L.names(noise(64), 0) == nil and L.names("", 0) == nil)
local far = was[4] + 0x1000
list[far] = { code = {}, data = {}, names = 30 }
moves, missing = find(second .. names(29, 5) .. names(30, 6))
assert(#missing == 0 and moves[far] == RAM + #second + #names(29, 5))
assert(#select(2, find(second .. names(30, 5) .. names(30, 6))) == 1, "two of them: nobody can tell")
list[far] = nil
assert(#select(2, find(noise(300))) == 4, "another program")

-- the tables of a game: only the changed ones are new, the game itself stays as it is
local game = { id = "none", a = { x = was[1], y = 3 }, b = { z = { 7 } } }
game.c = game.a
local fitted = L.fit(game, { known = false, moves = { [was[1]] = 99 } })
assert(fitted.a.x == 99 and fitted.a.y == 3 and fitted.c == fitted.a and fitted.b == game.b and fitted.searched)
assert(game.a.x == was[1] and not game.searched and L.fit(game, { known = true, moves = {} }) == game)

-- kept as text, for these signatures only
package.loaded["data.games.none.signature"] = { key = "k1", known = {}, overlays = {}, addresses = list }
local text = L.write({ key = "k1", known = false, moves = { [was[1]] = 99, [was[2]] = 5 } })
local places = L.read(text, game)
assert(not places.known and places.moves[was[1]] == 99 and places.moves[was[2]] == 5)
assert(not L.read(text:sub(1, -2), game) and not L.read(nil, game) and not L.read("", game))
package.loaded["data.games.none.signature"].key = "k2"
assert(not L.read(text, game))

-- a whole ROM: known, searched, and too different
local function rom(p) return ("\0"):rep(0x20) .. u32(0x200) .. u32(0) .. u32(RAM) .. u32(#p) .. ("\0"):rep(0x1D0) .. p end
local pad = ("\0"):rep(0x800)
local sig = package.loaded["data.games.none.signature"]
sig.known[L.identity(nds.reader(rom(first .. pad)), {})] = "this one"
assert(L.find(rom(first .. pad), game).known)
second, at = program(0x340, nil, 77)
places = L.find(rom(second .. pad), game)
assert(not places.known and places.moves[was[1]] == at[1])
local ok, why = pcall(L.find, rom(noise(1000)), { id = "none", title = "Game" })
assert(not ok and why:find("Game"), why)
assert(L.find("", { id = "nobody" }).known, "a game without signatures")

-- every signature is there for the addresses of its game, and has something to find each by
for _, path in ipairs(require("data.games.init")) do
  local g, seen, count = require(path), {}, 0
  local s = require("data.games." .. g.id .. ".signature")
  local function walk(t)
    if seen[t] then return end
    seen[t] = true
    for _, v in pairs(t) do
      if type(v) == "table" then walk(v) end
      if type(v) == "number" and v >= RAM and v < L.TOP then
        local a = assert(s.addresses[v], ("%s: %08X has no signature, see tools/signatures.lua"):format(g.id, v))
        count = count + 1
        assert(#a.code + #a.data > 0 and #a.code % 3 == 0 and #a.data % 3 == 0)
      end
    end
  end
  walk(g)
  assert(count > 0 and next(s.known))
end

-- a program behind the ROM
local r = nds.extended(Bytes.new("abcdefgh"), "12345678")
assert(r:str(1, 2) == "bc" and r:str(nds.BEHIND + 1, 2) == "23" and r:slice(nds.BEHIND, nds.BEHIND + 3) == "123")
assert(r:u8(0) == 97 and r:u16(nds.BEHIND) == 0x3231 and SIZE == 8)
print("ok")
