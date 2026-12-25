-- Where the tables of a game are in this ROM. data/games/<id>/ has their addresses in one ROM, the reference. A ROM
-- with that very program takes them as they are; any other, one with a translation for example, is searched:
-- data/games/<id>/signature.lua, made by tools/signatures.lua, knows for each address
--   code: pieces of the program that load this address. What changes when something moves (addresses, how far a jump
--         goes) does not count. This finds a table that was moved or written anew.
--   data: pieces of the table itself, for the few that no code names, and where the code was changed.
--   names: how many entries a table of names has, for one that neither finds, see L.names.
-- The first two are only checksums. The code decides, since the old table may still lie where it was.
--   L.find(rom, game) -> { key = which signatures, known = bool, moves = { [address there] = address here } }
--   L.fit(game, places) -> the game with the addresses of this ROM; `searched` says that it is not the reference
--   L.write(places), L.read(s, game): as text, so that a start need not search again
local Log = require("src.log")
local nds = require("src.rom.nds")
local T = require("src.lang").text
local byte, floor = string.byte, math.floor
local L = { SIZE = 8, RAM = 0x02000000, TOP = 0x02400000 } -- words in a piece; the memory of the console
-- Two checksums of 26 bits: every product stays exact in a double
local P1, B1, P2, B2 = 67108859, 48271337, 67108837, 39916801
local MAIN = -1 -- number of the main program among the overlays

local function signature(game)
  local ok, sig = pcall(require, "data.games." .. game.id .. ".signature")
  return ok and sig or nil
end

-- A word as it counts in a piece: jumps without how far, loads from beside the code without where, addresses as one
function L.plain(a, b, c, d)
  local kind = d % 16
  if d == 2 and c < 0x40 then return 1 end
  if d >= 16 then
    if kind == 10 or kind == 11 then return d * 16777216 end
    if kind == 5 and c % 128 == 0x1F then return d * 16777216 + c * 65536 + floor(b / 16) * 4096 end
  end
  return a + b * 256 + c * 65536 + d * 16777216
end

-- All words of a program, as they count
function L.words(s)
  local out, plain = {}, L.plain
  for i = 1, floor(#s / 4) do
    out[i] = plain(byte(s, 4 * i - 3, 4 * i))
  end
  return out
end

local function sum(words, i, P, B)
  local h = 0
  for k = i, i + L.SIZE - 1 do
    h = (h * B + words[k] % P) % P
  end
  return h
end

-- Both checksums of the piece that begins with word i (from 1 on)
function L.sums(words, i) return sum(words, i, P1, B1), sum(words, i, P2, B2) end

-- Calls found(i, h) for each piece whose first checksum is in `wanted`
function L.scan(words, wanted, found)
  local n, last, h = L.SIZE, 1, 0
  for _ = 1, n do
    last = last * B1 % P1
  end
  for i = 1, #words do
    h = (h * B1 + words[i] % P1) % P1
    if i > n then h = (h - words[i - n] % P1 * last % P1) % P1 end
    if i >= n and wanted[h] then found(i - n + 1, h) end
  end
end

-- What code at offset o loads from beside it: the word, or nil if it is no such command
function L.loaded(s, o)
  local a, b, c, d = byte(s, o + 1, o + 4)
  if not d or d < 16 or d % 16 ~= 5 or c ~= 0x9F then return nil end
  local at = o + 8 + a + b % 16 * 256
  a, b, c, d = byte(s, at + 1, at + 4)
  return d and a + b * 256 + c * 65536 + d * 16777216, at
end

-- The parts of the program that signatures are about: { { id, bytes, address }, ... }
function L.regions(r, overlays)
  local out = { { MAIN, nds.program(r) } }
  for _, id in ipairs(overlays) do
    out[#out + 1] = { id, nds.overlay(r, id) }
  end
  return out
end

-- Which program it is: a checksum of it as it lies in the ROM. Its first bytes are left out, as some dumps have them
-- encrypted.
local SECRET = 0x800
function L.identity(r, overlays)
  local h1, h2 = 0, 0
  local function add(s)
    h1, h2 = (h1 * B1 + #s) % P1, (h2 * B2 + #s) % P2
    s = s .. ("\0"):rep(-#s % 4)
    for i = 1, #s, 4 do
      local a, b, c, d = byte(s, i, i + 3)
      local w = a + b * 256 + c * 65536 + d * 16777216
      h1, h2 = (h1 * B1 + w % P1) % P1, (h2 * B2 + w % P2) % P2
    end
  end
  add(r:str(r:u32(0x20) + SECRET, r:u32(0x2C) - SECRET))
  for _, id in ipairs(overlays) do
    add((nds.stored(r, id)))
  end
  return ("%07x%07x"):format(h1, h2)
end

-- The value most pieces speak for, nil when there is none or two are as good
local function best(votes)
  local value, most, tie = nil, 0, false
  for v, n in pairs(votes) do
    if n > most then
      value, most, tie = v, n, false
    elseif n == most then
      tie = true
    end
  end
  return not tie and value or nil
end

-- Whether a table of names is at offset o: as u32 where each begins, counted from o, then the texts, u16 up to 0xFFFF.
-- Returns how many, else nil.
function L.names(s, o)
  local function u32(at)
    local a, b, c, d = byte(s, at + 1, at + 4)
    return d and a + b * 256 + c * 65536 + d * 16777216 or 0
  end
  local first = u32(o)
  if first < 16 or first > 0x4000 or first % 4 ~= 0 then return nil end
  local last = first
  for k = 1, first / 4 - 1 do
    local at = u32(o + 4 * k)
    if at <= last or at > 0x40000 or at % 2 == 1 or byte(s, o + at - 1) ~= 0xFF or byte(s, o + at) ~= 0xFF then
      return nil
    end
    last = at
  end
  return first / 4
end

-- Tables of names with as many entries as `address` has, of those that no other address was found at. nil unless there
-- is exactly one.
local function byNames(regions, addresses, moves, address)
  local own, taken, found = addresses[address], {}, nil
  for _, to in pairs(moves) do
    taken[to] = true
  end
  for _, region in ipairs(regions) do
    if region[1] == (own.overlay or MAIN) then
      local s, low, high = region[2], own.names * 4 % 256, floor(own.names * 4 / 256)
      for o = 0, #s - 4, 4 do
        if byte(s, o + 1) == low and byte(s, o + 2) == high and not taken[region[3] + o] and L.names(s, o) then
          if found then return nil end
          found = region[3] + o
        end
      end
    end
  end
  return found
end

-- regions: as L.regions gives them. Returns { [address] = address here }, and the addresses that were not found.
function L.search(regions, addresses)
  local wanted, votes, list = {}, {}, {}
  for address, a in pairs(addresses) do
    list[#list + 1] = address
    votes[address] = { code = {}, data = {} }
    for kind in pairs(votes[address]) do
      local t = a[kind] or {}
      for k = 1, #t, 3 do -- two checksums, and how far the command or the piece is from there
        wanted[t[k]] = wanted[t[k]] or {}
        table.insert(wanted[t[k]], { sum = t[k + 1], off = t[k + 2], address = address, kind = kind })
      end
    end
  end
  table.sort(list)
  for _, region in ipairs(regions) do
    local id, s, base = region[1], region[2], region[3]
    local words = L.words(s)
    L.scan(words, wanted, function(i, h)
      local second = sum(words, i, P2, B2)
      for _, w in ipairs(wanted[h]) do
        if w.sum == second then
          local value
          if w.kind == "code" then
            value = L.loaded(s, 4 * (i - 1) + 4 * w.off)
            if value and (value < L.RAM or value >= L.TOP) then value = nil end
          elseif (addresses[w.address].overlay or MAIN) == id then
            value = base + 4 * (i - 1) - w.off
          end
          local v = votes[w.address][w.kind]
          if value then v[value] = (v[value] or 0) + 1 end
        end
      end
    end)
  end

  local moves, missing = {}, {}
  for _, address in ipairs(list) do
    moves[address] = best(votes[address].code) or best(votes[address].data)
  end
  for _, address in ipairs(list) do
    if not moves[address] and addresses[address].names then
      moves[address] = byNames(regions, addresses, moves, address)
    end
  end
  -- What was not found lies between two that were: when both moved by the same, so did it. Or it goes on with a row of
  -- tables of one size, as those for the sizes, the EXP and the food of a farm.
  local function near(i, step)
    local own = addresses[list[i]].overlay
    repeat
      i = i + step
      local a = list[i]
      if a and addresses[a].overlay == own and moves[a] then return moves[a] - a end
    until not a
  end
  local guessed = {}
  for i, address in ipairs(list) do
    if not moves[address] then
      local below, above = near(i, -1), near(i, 1)
      local a, b = list[i - 1], list[i - 2]
      local row = b and address - a == a - b and moves[a] and moves[b] and moves[a] - a == moves[b] - b
      if below and (below == above or row) then
        guessed[address] = address + below
      else
        missing[#missing + 1] = address
      end
    end
  end
  for address, to in pairs(guessed) do
    moves[address] = to
  end
  return moves, missing
end

function L.find(rom, game)
  local sig = signature(game)
  if not sig then return { known = true, moves = {} } end
  local r = nds.reader(rom)
  local out = { key = sig.key, moves = {}, known = false }
  local name = sig.known[L.identity(r, sig.overlays)]
  if name then
    out.known = true
    Log.info("import", "%s: the program of %s", game.id, name)
    return out
  end
  local moves, missing = L.search(L.regions(r, sig.overlays), sig.addresses)
  if #missing > 0 then
    for i, address in ipairs(missing) do
      missing[i] = ("%08X"):format(address)
    end
    Log.warn("import", "%s: another program, not found: %s", game.id, table.concat(missing, " "))
    error(T("launch.differs", game.title), 0)
  end
  local all, moved = 0, 0
  for address, to in pairs(moves) do
    all = all + 1
    if to ~= address then
      out.moves[address], moved = to, moved + 1
    end
  end
  Log.info("import", "%s: another program, all %d tables found, %d of them elsewhere", game.id, all, moved)
  return out
end

function L.fit(game, places)
  if places.known then return game end
  local moves = places.moves
  local made = {}
  local function copy(t)
    if made[t] ~= nil then return made[t] end
    made[t] = t -- in a circle
    local out
    for k, v in pairs(t) do
      local new = type(v) == "number" and moves[v] or type(v) == "table" and copy(v) or v
      if new ~= v then
        if not out then
          out = {}
          for k2, v2 in pairs(t) do
            out[k2] = v2
          end
          setmetatable(out, getmetatable(t))
        end
        out[k] = new
      end
    end
    made[t] = out or t
    return made[t]
  end
  local out = {}
  for k, v in pairs(copy(game)) do
    out[k] = v
  end
  out.searched = true
  return out
end

function L.write(places)
  local out = { places.key or "-", places.known and "known" or "found" }
  for from, to in pairs(places.moves) do
    out[#out + 1] = ("%d %d"):format(from, to)
  end
  return table.concat(out, "\n") .. "\n"
end

-- nil when it was written for other signatures or is damaged
function L.read(s, game)
  local sig = signature(game)
  local key, known, rest = (s or ""):match("^(%S+)\n(%a+)\n(.*)$")
  if not sig or key ~= sig.key or s:sub(-1) ~= "\n" then return nil end
  local out = { key = key, known = known == "known", moves = {} }
  for from, to in rest:gmatch("(%d+) (%d+)\n") do
    out.moves[tonumber(from)] = tonumber(to)
  end
  return out
end

return L
