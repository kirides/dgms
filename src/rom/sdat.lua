-- Nintendo's sound archive (SDAT) as every DS game built with the usual tools has it: tunes (SSEQ), an archive of short
-- effects (SSAR), instruments (SBNK) and samples (SWAR). Decodes nothing until it is asked for; src/synth.lua plays it.
--
-- archive.tune(n), archive.effect(n) -> { code = Bytes, start = offset of its first command, base = what jumps count
-- from,
--   bank = n, volume = 0..127, channels = what it adds to the importance of its notes, priority, player } or nil
-- archive.limit(player) -> how many of its songs can sound at once
-- archive.instrument(bank, program, key) -> { kind = "sample", wave } , { kind = "pulse", duty = 0..7 } or { kind =
-- "noise" }, with
--   base (the key at which it sounds as recorded), attack, decay, sustain, release, pan; or nil
-- wave = { rate, timer = what the sound unit counts for one sample, loop = first sample of the loop or nil, n, [1..n] = -1..1 }
local bit = require("bit")
local Bytes = require("src.rom.bytes")
local band, rshift, floor, max = bit.band, bit.rshift, math.floor, math.max
local M = {}
local MOST = 1e6 -- numbers of samples that stay, 8 MB with LuaJIT

local INDEX = { [0] = -1, -1, -1, -1, 2, 4, 6, 8 }
local STEP = { [0] = 7 }
do -- the 89 step sizes of IMA ADPCM
  local text = "8 9 10 11 12 13 14 16 17 19 21 23 25 28 31 34 37 41 45 50 55 60 66 73 80 88 97 107 118 130 143 157 173 190 209 230 253 "
    .. "279 307 337 371 408 449 494 544 598 658 724 796 876 963 1060 1166 1282 1411 1552 1707 1878 2066 2272 2499 2749 3024 3327 3660 "
    .. "4026 4428 4871 5358 5894 6484 7132 7845 8630 9493 10442 11487 12635 13899 15289 16818 18500 20350 22385 24623 27086 29794 32767"
  for v in text:gmatch("%d+") do
    STEP[#STEP + 1] = tonumber(v)
  end
end

-- s: the sample as a string, starting with its 12-byte header
function M.wave(r, p)
  local format, loops = r:u8(p), r:u8(p + 1) ~= 0
  local first, words = r:u16(p + 6), r:u16(p + 6) + r:u32(p + 8)
  local w, d = { rate = r:u16(p + 2), timer = r:u16(p + 4) }, p + 12
  if w.timer == 0 then w.timer = floor(16756991 / max(1, w.rate)) end
  local perWord = format == 0 and 4 or format == 1 and 2 or 8
  if format == 0 then
    for i = 0, words * 4 - 1 do
      w[i + 1] = r:s8(d + i) / 128
    end
  elseif format == 1 then
    for i = 0, words * 2 - 1 do
      w[i + 1] = r:s16(d + 2 * i) / 32768
    end
  else
    local v, k, n = r:s16(d), math.min(88, r:u16(d + 2)), 0
    for q = d + 4, d + words * 4 - 1 do
      local b = r:u8(q)
      for _ = 1, 2 do
        local c, step = band(b, 15), STEP[k]
        local diff = rshift(step, 3)
        if band(c, 1) ~= 0 then diff = diff + rshift(step, 2) end
        if band(c, 2) ~= 0 then diff = diff + rshift(step, 1) end
        if band(c, 4) ~= 0 then diff = diff + step end
        v = band(c, 8) ~= 0 and math.max(-32767, v - diff) or math.min(32767, v + diff)
        k = math.max(0, math.min(88, k + INDEX[band(c, 7)]))
        n = n + 1
        w[n] = v / 32768
        b = rshift(b, 4)
      end
    end
    first = first - 1 -- the header counts as a word of the loop start
  end
  w.n = #w
  w.lead = format == 2 and 11 or 3 -- so many samples pass before the first one is heard
  if loops then w.loop = math.max(0, first * perWord) end
  return w
end

local function definition(r, p, kind)
  if kind == 0 or kind == 5 or kind > 5 then return nil end
  local d = {
    base = r:u8(p + 4),
    attack = r:u8(p + 5),
    decay = r:u8(p + 6),
    sustain = r:u8(p + 7),
    release = r:u8(p + 8),
    pan = r:u8(p + 9),
  }
  if kind == 2 then
    d.kind, d.duty = "pulse", band(r:u16(p), 7)
  elseif kind == 3 then
    d.kind = "noise"
  else
    d.kind, d.number, d.archive = "sample", r:u16(p), r:u16(p + 2)
  end
  return d
end

-- r: Bytes of a SBNK file
function M.instrument(r, program, key)
  if program >= r:u32(0x38) then return nil end
  local e = 0x3C + 4 * program
  local kind, p = r:u8(e), r:u16(e + 1) + 65536 * r:u8(e + 3)
  if kind == 16 then -- one definition per key
    local low, high = r:u8(p), r:u8(p + 1)
    if key < low or key > high then return nil end
    p = p + 2 + 12 * (key - low)
  elseif kind == 17 then -- up to eight ranges of keys
    local at
    for i = 0, 7 do
      if key <= r:u8(p + i) then
        at = i
        break
      end
    end
    if not at then return nil end
    p = p + 8 + 12 * at
  else
    return definition(r, p, kind)
  end
  return definition(r, p + 2, r:u16(p))
end

-- content.sound: the archive of the game, opened when the first sound is played. read() returns the file, or a reader
-- of it. first: number of its first tune, in a game that keeps its effects as tunes in front of that.
function M.lazy(read, first)
  local archive
  return function()
    archive = archive or M.open(read(), first)
    return archive
  end
end

function M.open(s, first)
  local r = type(s) == "string" and Bytes.new(s) or s
  local info, fat = r:u32(0x18), r:u32(0x20)
  local cache = {}
  local function file(id)
    if not cache[id] then
      local e = fat + 12 + 16 * id
      cache[id] = Bytes.new(r:str(r:u32(e), r:u32(e + 4)))
    end
    return cache[id]
  end
  local function entry(kind, n)
    local list = info + r:u32(info + 8 + 4 * kind)
    if n < 0 or n >= r:u32(list) then return nil end
    local e = r:u32(list + 4 + 4 * n)
    return e ~= 0 and info + e or nil
  end
  local function count(kind) return r:u32(info + r:u32(info + 8 + 4 * kind)) end
  -- count: of tunes, effect archives, instrument banks, sample archives, players, groups, stream players and streams
  local A = { tunes = count(0) - (first or 0), effects = first or 0, count = count }
  local fx = not first and entry(1, 0)
  if fx then A.effects = file(r:u16(fx)):u32(0x1C) end

  local function about(song, from, at)
    song.bank, song.volume, song.channels = from:u16(at), from:u8(at + 2), from:u8(at + 3)
    song.priority, song.player = from:u8(at + 4), from:u8(at + 5)
    return song
  end
  function A.limit(player)
    local e = entry(4, player)
    return e and r:u8(e) or 1
  end
  local function sequence(n)
    local e = entry(0, n)
    if not e then return nil end
    local code = file(r:u16(e))
    return about({ code = code, base = code:u32(0x18), start = code:u32(0x18) }, r, e + 4)
  end
  function A.tune(n) return n >= 0 and sequence((first or 0) + n) or nil end
  function A.effect(n)
    if n < 0 or n >= A.effects then return nil end
    if first then return sequence(n) end
    local code = file(r:u16(fx))
    local e, base = 0x20 + 12 * n, code:u32(0x18)
    if code:u32(e) == 0xFFFFFFFF then return nil end
    return about({ code = code, base = base, start = base + code:u32(e) }, code, e + 4)
  end

  local waves, found, turn = {}, {}, 0 -- waves[k] = { wave, the turn it was asked for last }
  -- Before another tune begins: the samples of tunes long gone go. They are the largest thing of all in memory, a list
  -- of numbers each, up to 56 MB together in Lost Evolution. Those of the tune before stay: it often comes back, as
  -- after a battle. most: how many numbers may stay in all
  function A.tidy(most)
    local list, sum = {}, 0
    for k, w in pairs(waves) do
      list[#list + 1], sum = k, sum + w[1].n
    end
    table.sort(list, function(a, b) return waves[a][2] < waves[b][2] end)
    local gone = {}
    for _, k in ipairs(list) do
      if sum <= (most or MOST) or waves[k][2] >= turn then break end
      sum = sum - waves[k][1].n
      gone[waves[k][1]], waves[k] = true, nil
    end
    for id, d in pairs(found) do
      if d and d.wave and gone[d.wave] then found[id] = nil end
    end
    turn = turn + 1
    return sum
  end

  -- The files of a bank as strings, for a synthesizer that is not written in Lua (src/mixer.lua): the instruments, and
  -- a list of up to four with samples, false where there is none. nil: no such bank
  function A.files(bank)
    local e = entry(2, bank)
    if not e then return nil end
    local list = {}
    for i = 0, 3 do
      local a = r:u16(e + 4 + 2 * i)
      local w = a ~= 0xFFFF and entry(3, a)
      list[i + 1] = w and file(r:u16(w)).s or false
    end
    return file(r:u16(e)).s, list
  end

  function A.instrument(bank, program, key)
    local id = bank * 0x1000000 + program * 256 + key
    if found[id] and found[id].wave then waves[found[id].from][2] = turn end
    if found[id] == nil then
      local e = entry(2, bank)
      local d = e and M.instrument(file(r:u16(e)), program, key) or false
      if d and d.kind == "sample" then
        local a = r:u16(e + 4 + 2 * d.archive)
        local w = a ~= 0xFFFF and entry(3, a)
        local swar = w and file(r:u16(w))
        if not swar or d.number >= swar:u32(0x38) then
          d = false
        else
          local k = a * 65536 + d.number
          waves[k] = waves[k] or { M.wave(swar, swar:u32(0x3C + 4 * d.number)) }
          waves[k][2] = turn
          d.wave, d.from = waves[k][1], k
        end
      end
      found[id] = d
    end
    return found[id] or nil
  end
  return A
end

return M
