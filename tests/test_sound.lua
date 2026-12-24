-- Sound data and synthesizer on invented bytes: luajit tests/test_sound.lua
package.path = "./?.lua;" .. package.path
local Bytes = require("src.rom.bytes")
local Sdat = require("src.rom.sdat")
local Synth = require("src.synth")
local function b(...) return string.char(...) end
local function u16(v) return b(v % 256, math.floor(v / 256) % 256) end
local function u32(v) return u16(v % 65536) .. u16(math.floor(v / 65536)) end

-- Samples: 8 bit with a loop, 16 bit, and compressed (its first word holds the start value)
local w = Sdat.wave(Bytes.new(b(0, 1) .. u16(8000) .. u16(0) .. u16(1) .. u32(1) .. b(0, 64, 128, 192, 1, 2, 3, 4)), 0)
assert(w.n == 8 and w.loop == 4 and w.rate == 8000 and w[2] == 0.5 and w[3] == -1, "8 bit")
w = Sdat.wave(Bytes.new(b(1, 0) .. u16(8000) .. u16(0) .. u16(0) .. u32(1) .. u16(16384) .. u16(49152)), 0)
assert(w.n == 2 and not w.loop and w[1] == 0.5 and w[2] == -0.5, "16 bit")
w = Sdat.wave(
  Bytes.new(b(2, 1) .. u16(8000) .. u16(0) .. u16(1) .. u32(1) .. u16(1000) .. u16(0) .. b(0x04, 0x08, 0, 0)),
  0
)
assert(w.n == 8 and w.loop == 0 and w[1] == (1000 + 0 + 7) / 32768, "compressed")

-- Instruments: one for all keys, one definition per key, ranges of keys
local function def(kind, number, base) return u16(number) .. u16(0) .. b(base, 127, 127, 127, 127, 64) end
local single, drums = def(2, 3, 60), b(40, 41) .. u16(1) .. def(1, 7, 40) .. u16(3) .. def(3, 0, 41)
local split = b(50, 127, 0, 0, 0, 0, 0, 0) .. u16(1) .. def(1, 8, 45) .. u16(1) .. def(1, 9, 70)
local at = 0x3C + 12
local bank = Bytes.new(
  ("\0"):rep(0x38)
    .. u32(3)
    .. b(2)
    .. u16(at)
    .. b(0)
    .. b(16)
    .. u16(at + #single)
    .. b(0)
    .. b(17)
    .. u16(at + #single + #drums)
    .. b(0)
    .. single
    .. drums
    .. split
)
local d = Sdat.instrument(bank, 0, 99)
assert(d.kind == "pulse" and d.duty == 3 and d.base == 60, "for all keys")
assert(
  Sdat.instrument(bank, 1, 40).number == 7
    and Sdat.instrument(bank, 1, 41).kind == "noise"
    and not Sdat.instrument(bank, 1, 42),
  "per key"
)
assert(
  Sdat.instrument(bank, 2, 50).number == 8
    and Sdat.instrument(bank, 2, 51).number == 9
    and not Sdat.instrument(bank, 3, 1),
  "ranges"
)

local archive = { instrument = function(_, program, key) return Sdat.instrument(bank, program, key) end }
local function play(code, seconds)
  local s = Synth.new(archive, { code = Bytes.new(code), base = 0, start = 0, bank = 0, volume = 127 })
  local n = math.floor(seconds * Synth.RATE)
  local L, R = {}, {}
  for i = 1, n do
    L[i], R[i] = 0, 0
  end
  s:render(L, R, n)
  return s, L, R
end

local function rises(x, from, to)
  local n = 0
  for i = from + 1, to do
    if x[i - 1] <= 0 and x[i] > 0 then n = n + 1 end
  end
  return n
end

-- Tempo 120: a quarter (48) takes half a second. Key 69 is an A, 440 Hz; the bend of 64 with range 2 makes it a
-- semitone higher.
local s, L, R = play(b(0xE1) .. u16(120) .. b(69, 127, 48, 0xC4, 64, 69, 127, 48, 0xFF), 2)
assert(math.abs(rises(L, 1000, 1000 + Synth.RATE / 4) - 110) <= 1, "pitch")
assert(math.abs(rises(L, 18000, 18000 + Synth.RATE / 4) - 116.5) <= 1.5, "bend")
assert(s.done and L[Synth.RATE + 2000] == 0 and L[Synth.RATE - 600] ~= 0, "length")
-- To the right, and a repeated part: 3 times an eighth, called from a second track
s, L, R = play(b(0x93, 1, 11, 0, 0, 0xC0, 127, 0x80, 1, 0xFF, 0, 0xD4, 3, 0xC0, 127, 69, 127, 24, 0xFC, 0xFF), 2)
local left, right = 0, 0
for i = 1, #L do
  left, right = left + math.abs(L[i]), right + math.abs(R[i])
end
assert(left == 0 and right > 0 and s.done, "pan")
assert(R[math.floor(0.7 * Synth.RATE)] ~= 0 and R[math.floor(0.8 * Synth.RATE)] == 0, "three times")
-- More notes than channels: those that have just begun stay, one that fades away gives its place first, important ones
-- are kept
local function voices(notes, extra)
  local one = Synth.new({
    instrument = function(_, program, key)
      return {
        kind = program == 0 and "sample" or program == 1 and "pulse" or "noise",
        wave = { rate = 8000, loop = 0, n = 2, 0.5, -0.5 },
        duty = 3,
        base = 60,
        attack = 100,
        decay = 127,
        sustain = 127,
        release = 20,
        pan = 64,
      }
    end,
  }, { code = Bytes.new(b(0xFF)), base = 0, start = 0, bank = 0, volume = 127 })
  local t = one.tracks[1]
  for i = 1, notes do
    one:note(t, 20 + i, 127, 1000)
    if i % 4 == 0 then
      for _, v in ipairs(one.voices) do
        one:shape(v)
      end
    end
  end
  return one, t
end
local full, t = voices(16)
assert(#full.voices == 16 and full.report.stolen == 0, "16 at once")
local newest = full:note(t, 90, 127, 1000)
local second = full:note(t, 91, 127, 1000)
assert(#full.voices == 16 and not newest.done and not second.done and full.report.stolen == 2, "new notes stay")
local fading = full.voices[5]
fading.stage = "release"
full:note(t, 92, 127, 1000)
assert(fading.done and full.report.stolen == 2, "a fading note goes first")
t.priority = 10
assert(not full:note(t, 93, 127, 1000) and full.report.refused == 1, "less important")
full, t = voices(8)
t.program = 1
for i = 1, 7 do
  full:note(t, 40 + i, 127, 1000)
end
assert(#full.voices == 14 and full.report.stolen == 1, "six channels for pulses")
-- A drum with the release 255 rings out, however short its note is
local ring = { rate = 8000, n = 4000 }
for i = 1, 4000 do
  ring[i] = 0.5
end
local hit = Synth.new({
  instrument = function()
    return {
      kind = "sample",
      wave = ring,
      base = 60,
      attack = 127,
      decay = 127,
      sustain = 127,
      release = 255,
      pan = 64,
    }
  end,
}, { code = Bytes.new(b(60, 127, 1, 0xFF)), base = 0, start = 0, bank = 0, volume = 127 })
L, R = {}, {}
for i = 1, Synth.RATE do
  L[i], R[i] = 0, 0
end
hit:render(L, R, Synth.RATE)
assert(math.abs(L[1000] - L[15000]) < 0.03 and L[15000] > 0.1 and L[17000] == 0 and hit.done, "a drum rings out")
-- A tune that jumps back never ends
assert(not play(b(60, 100, 12, 0x94, 0, 0, 0), 3).done, "for ever")
-- The archive is read once, when it is needed
local reads, open = 0, Sdat.open
Sdat.open = function(s) return { s } end
local get = Sdat.lazy(function()
  reads = reads + 1
  return "file"
end)
assert(reads == 0 and get()[1] == "file" and get() == get() and reads == 1, "read once")
Sdat.open = open
-- The main menu, shops and the farm ask for their tune when they open; a game without one keeps the tune of the place
do
  local Sound, App = require("src.sound"), require("src.app")
  local music, content, asked = Sound.music, App.content, nil
  Sound.music = function(n) asked = n end
  local function heard(id, name)
    App.content, asked = { game = require("data.games." .. id .. ".game") }, nil
    Sound.scene(name)
    return asked
  end
  assert(heard("dwds", "page") == 25 and heard("dwds", "farm") == 21 and heard("dwds", "counter") == nil, "first game")
  for _, id in ipairs({ "dawn", "dusk" }) do
    assert(heard(id, "page") == 28 and heard(id, "counter") == 28 and heard(id, "farm") == nil, id)
  end
  Sound.music, App.content = music, content
end

-- a press sounds once the scene has seen it, and the scene may answer with something else
do
  local Sound, App = require("src.sound"), require("src.app")
  local effect, content, heard = Sound.effect, App.content, {}
  Sound.effect = function(n) heard[#heard + 1] = n end
  App.content = { game = require("data.games.dwds.game") }
  Sound.press("ok")
  assert(#heard == 0)
  Sound.release()
  Sound.release()
  assert(#heard == 1 and heard[1] == 1)
  Sound.press("ok")
  Sound.answer("no")
  Sound.release()
  assert(#heard == 2 and heard[2] == 4, "refused")
  Sound.answer("pay")
  assert(heard[3] == 10, "a click: at once")
  App.content = { game = require("data.games.dawn.game") }
  Sound.answer("pay")
  assert(#heard == 3, "no sound of its own there")
  Sound.press("ok")
  Sound.answer("pay")
  Sound.release()
  assert(#heard == 4 and heard[4] == 1, "the press keeps its usual one")
  Sound.effect, App.content = effect, content
end
print("sound tests passed")
