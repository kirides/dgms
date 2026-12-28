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
        wave = { rate = 8000, timer = 2094, loop = 0, n = 2, 0.5, -0.5 },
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
local ring = { rate = 8000, timer = 2094, n = 4000 }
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
-- What was measured in the originals (melonDS): a note that fades away no longer listens to its track, a new one that
-- is less important than all others is refused also above 127, and the end of a track lets go of all its notes
do
  local def = { kind = "sample", wave = { rate = 8000, timer = 2094, loop = 0, n = 2, 0.5, -0.5 }, base = 60 }
  def.attack, def.decay, def.sustain, def.release, def.pan = 127, 127, 127, 100, 64
  local archive = { instrument = function() return def end }
  local function song(code, more)
    local tune = { code = Bytes.new(code), base = 0, start = 0, bank = 0, volume = 127, channels = more }
    return Synth.new(archive, tune)
  end
  local one = song(b(0xC7, 0, 60, 127, 2, 0x80, 4, 0xC4, 127, 0xC1, 10, 0x80, 90, 0xFF))
  local before
  for i = 1, 40 do
    one:update()
    local v = one.voices[1]
    if v and v.stage == "release" then
      before = before or v.step
      assert(v.step == before and v.volume == 0, "neither bend nor volume " .. i)
    end
  end
  assert(before and one.tracks[1].bend == 127, "it faded away and the track went on")
  one = song(b(0x80, 90, 0xFF), 100)
  local t = one.tracks[1]
  t.priority = 100
  for _ = 1, 16 do
    one:note(t, 60, 127, 1000)
  end
  t.priority = 90
  assert(not one:note(t, 60, 127, 1000) and one.report.refused == 1, "200 against 190")
  one = song(b(0xC7, 0, 60, 127, 90, 0x80, 1, 0xFF))
  for _ = 1, 8 do
    one:update()
  end
  assert(#one.voices == 1 and one.voices[1].stage == "release", "no note outlives its track")
end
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

-- Effects belong to players that can do so many at once, and one tune fades out before the next begins
do
  local Sound, App = require("src.sound"), require("src.app")
  local content, before, now = App.content, love, 0
  local made = {}
  local function source()
    local s = { on = false, volume = 1 }
    function s.play() s.on = true end
    function s.stop() s.on = false end
    function s.isPlaying() return s.on end
    function s.setVolume(_, v) s.volume = v end
    function s.getFreeBufferCount() return 1 end
    function s.queue() end
    function s.release() end
    made[#made + 1] = s
    return s
  end
  local function data(n)
    return { n = n, setSample = function() end, getSample = function() return 0 end, release = function() end }
  end
  love = {
    timer = { getTime = function() return now end },
    sound = { newSoundData = data },
    audio = { newSource = source, newQueueableSource = source },
  }
  local def =
    { kind = "sample", wave = ring, base = 60, attack = 127, decay = 127, sustain = 127, release = 127, pan = 64 }
  local asked = {}
  local function long(priority)
    local code = Bytes.new(b(60, 127, 90, 0x94, 0, 0, 0))
    return { code = code, base = 0, start = 0, bank = 0, volume = 127, channels = 127, player = 1, priority = priority }
  end
  local archive = {
    tunes = 2,
    effects = 4,
    instrument = function() return def end,
    limit = function() return 2 end,
    effect = function(n) return long(n == 3 and 50 or 100) end,
    tune = function(n)
      asked[#asked + 1] = n
      local code = Bytes.new(b(60, 127, 90, 0x94, 0, 0, 0))
      return { code = code, base = 0, start = 0, bank = 0, volume = 127 }
    end,
  }
  App.content = { game = { sounds = { fade = 16 } }, sound = function() return archive end }
  Sound.reset()
  Sound.start()
  Sound.effect(0)
  Sound.effect(1)
  assert(#made == 2 and made[1].on and made[2].on, "two at once")
  Sound.effect(3)
  assert(made[1].on and made[2].on and not (made[3] and made[3].on), "a less important one is not heard")
  Sound.effect(2)
  assert(not made[1].on and made[2].on and made[#made].on, "the oldest ends for a new one")
  Sound.music(0)
  assert(#asked == 1 and asked[1] == 0, "nothing played: at once")
  local heard = made[#made]
  local whole = heard.volume
  Sound.music(1)
  now = 8 / 60 + 0.001
  Sound.update()
  assert(#asked == 1 and math.abs(heard.volume - whole / 2) < 0.001, "half way it is half as loud")
  now = 17 / 60 + 0.001
  Sound.update()
  assert(asked[2] == 1 and heard.volume == whole, "then the next one at full loudness")
  Sound.reset()
  love, App.content = before, content
end
print("sound tests passed")

-- The music is made a little at a time, and is the same as in one go
do
  local now, queued, waiting = 0, {}, 0
  local function data(n)
    local d = { n = n }
    function d:release() self.gone = true end
    function d:setSample(i, c, v) self[2 * i + c] = v end
    function d:getSample(i, c) return self[2 * i + c] end
    return d
  end
  local source = {
    stop = function() end,
    play = function() end,
    setVolume = function() end,
    isPlaying = function() return true end,
    getFreeBufferCount = function() return 12 - waiting end,
    queue = function(_, d)
      waiting = waiting + 1
      for i = 1, 2 * d.n do
        queued[#queued + 1] = d[i]
      end
    end,
  }
  love = {
    timer = { getTime = function() return now end },
    sound = { newSoundData = data },
    audio = { newQueueableSource = function() return source end },
  }
  local code = b(0xE1) .. u16(120) .. b(69, 127, 48, 0xC4, 64, 69, 127, 200, 0x94, 0, 0, 0)
  local tune = { code = Bytes.new(code), base = 0, start = 0, bank = 0, volume = 127 }
  local instruments = { instrument = archive.instrument, tune = function() return tune end }
  local Sound, App, Settings = require("src.sound"), require("src.app"), require("src.settings")
  App.content, Settings.music = { sound = function() return instruments end }, 1
  Sound.start()
  Sound.music(1)
  assert(waiting == 12, "a new tune is made as far ahead as it goes")
  local most, heard = 0, 0
  for i = 1, 60 do
    now, heard = now + 1 / 60, heard + Synth.RATE / 60
    while heard >= 1024 do
      heard, waiting = heard - 1024, waiting - 1
    end
    local before = #queued
    Sound.update()
    if i > 5 then assert(waiting >= 10, "it keeps up") end
    most = math.max(most, #queued - before)
  end
  assert(most <= 2 * 1024, "never more than a block")
  waiting = 1 -- after a long pause
  Sound.update()
  assert(waiting >= 4, "at least a few blocks are ready again")
  assert(Sound.due(8 * 1024, 0.1) == Sound.due(8 * 1024, 1 / 30), "a long picture is not made up for at once")
  local whole, l, r = Synth.new(instruments, tune), {}, {}
  for i = 1, #queued / 2 do
    l[i], r[i] = 0, 0
  end
  whole:render(l, r, #queued / 2)
  for i = 1, #queued / 2 do
    assert(math.abs(queued[2 * i - 1] - l[i]) < 1e-9 and math.abs(queued[2 * i] - r[i]) < 1e-9, "the same sound")
  end
end

-- A new effect is heard from its first blocks on, while the rest is made a little at a time; it is the same as in one
-- go, and from then on it is there at once
do
  local now, kept, streams = 0, {}, {}
  local function data(n)
    local d = { n = n }
    function d:release() self.gone = true end
    function d:setSample(i, c, v) self[2 * i + c] = v end
    function d:getSample(i, c) return self[2 * i + c] end
    return d
  end
  local function source()
    local s = { waiting = 0, queued = {}, plays = 0, playing = false }
    function s:stop()
      self.playing, self.waiting, self.queued = false, 0, {}
    end
    function s:play()
      self.playing, self.plays = true, self.plays + 1
    end
    function s:setVolume() end
    function s:release() self.gone = true end
    function s:isPlaying() return self.playing end
    function s:getFreeBufferCount() return 12 - self.waiting end
    function s:queue(d)
      assert(not d.gone and not self.gone, "what was let go is not used again")
      self.waiting = self.waiting + 1
      for i = 1, 2 * d.n do
        self.queued[#self.queued + 1] = d[i]
      end
    end
    return s
  end
  love = {
    timer = { getTime = function() return now end },
    sound = { newSoundData = data },
    audio = {
      newQueueableSource = function()
        streams[#streams + 1] = source()
        return streams[#streams]
      end,
      newSource = function(d)
        kept[#kept + 1] = source()
        kept[#kept].data = d
        return kept[#kept]
      end,
      getActiveSourceCount = function() return 0 end,
    },
  }
  local code = b(0xE1) .. u16(120) .. b(69, 127, 96, 69, 127, 96, 0xFF) -- two seconds
  local def = { code = Bytes.new(code), base = 0, start = 0, bank = 0, volume = 127 }
  local instruments =
    { instrument = archive.instrument, effect = function(n) return n ~= 9 and def or nil end, tune = function() end }
  local Sound, App, Settings = require("src.sound"), require("src.app"), require("src.settings")
  Sound.reset()
  App.content, Settings.effects = { sound = function() return instruments end }, 1
  Sound.effect(9)
  assert(#streams == 0 and Sound.left(9) == 0, "there is no such effect")
  Sound.effect(5)
  local s = streams[1]
  assert(s.playing and #s.queued == 2 * 2048 and #kept == 0, "heard at once, but only the beginning is made")
  local most, heard, frames = 0, 0, 0
  while s.playing do
    now, heard, frames = now + 1 / 60, heard + Synth.RATE / 60, frames + 1
    while heard >= 1024 and s.waiting > 0 do
      heard, s.waiting = heard - 1024, s.waiting - 1
    end
    if s.waiting == 0 then s.playing = false end
    local before = #s.queued
    if s.playing or now < 1.9 then
      assert(s.playing, "it never runs dry")
      assert(Sound.left(5) > 0, "scripts wait for it")
      Sound.update()
    end
    most = math.max(most, (#s.queued - before) / 2)
  end
  assert(most <= 2048 and frames > 100, "a little at a time")
  Sound.update()
  local whole, l, r = Synth.new(instruments, def), {}, {}
  local n = #s.queued / 2
  for i = 1, n do
    l[i], r[i] = 0, 0
  end
  whole:render(l, r, n)
  assert(#kept == 1 and #kept[1].data == 2 * n and whole.done, "kept whole")
  for i = 1, n do
    assert(math.abs(s.queued[2 * i - 1] - l[i]) < 1e-9 and math.abs(s.queued[2 * i] - r[i]) < 1e-9, "the same sound")
    assert(kept[1].data[2 * i] == s.queued[2 * i], "the kept one too")
  end
  Sound.effect(5)
  assert(#streams == 1 and kept[1].plays == 1, "the second time it is there")
  Sound.stop(5)
  assert(not kept[1].playing)
  -- once more before it is ready: from the beginning, and only once at a time; stopped, it is made all the same
  Sound.effect(6)
  Sound.effect(6)
  assert(#streams == 2 and #streams[2].queued == 2 * 2048 and streams[2].playing, "from the beginning")
  Sound.effect(nil)
  assert(not streams[2].playing, "the last one stops")
  for _ = 1, 300 do
    now = now + 1 / 60
    Sound.update()
  end
  assert(#kept == 2 and not streams[2].playing and streams[2].plays == 2, "stays silent")
  assert(Sound.left(6) == 0, "over")
end

-- Where the sound is made on another core (src/mixer.lua), its blocks go to the same places
do
  local now, streams, kept, closed = 0, {}, {}, 0
  local function data(n)
    local d = { n = n }
    function d:release() self.gone = true end
    function d:setSample(i, c, v) self[2 * i + c] = v end
    function d:getSample(i, c) return self[2 * i + c] end
    function d:getPointer() return self end
    return d
  end
  local function source()
    local s = { waiting = 0, queued = {}, playing = false }
    function s:stop()
      self.playing, self.waiting, self.queued = false, 0, {}
    end
    function s:play() self.playing = true end
    function s:setVolume() end
    function s:release() self.gone = true end
    function s:isPlaying() return self.playing end
    function s:getFreeBufferCount() return self.most - self.waiting end
    function s:queue(d)
      assert(not d.gone and not self.gone, "what was let go is not used again")
      self.waiting = self.waiting + 1
      for i = 1, 2 * d.n do
        self.queued[#self.queued + 1] = d[i]
      end
    end
    return s
  end
  love = {
    timer = { getTime = function() return now end },
    sound = { newSoundData = data },
    audio = {
      newQueueableSource = function(_, _, _, most)
        streams[#streams + 1] = source()
        streams[#streams].most = most
        return streams[#streams]
      end,
      newSource = function(d)
        kept[#kept + 1] = source()
        kept[#kept].data = d
        return kept[#kept]
      end,
      getActiveSourceCount = function() return 0 end,
    },
  }
  local function def(code) return { code = Bytes.new(code), base = 0, start = 0, bank = 3, volume = 127 } end
  local tune = def(b(0xE1) .. u16(120) .. b(69, 127, 0x83, 0, 0xFF)) -- 4 s, longer than what is kept ready
  local effect = def(b(0xE1) .. u16(120) .. b(69, 127, 24, 0xFF))
  local instruments = {
    instrument = archive.instrument,
    effect = function() return effect end,
    tune = function(n) return n == 1 and tune or nil end,
    files = function(n) return n == 3 and "bank", { "wave", false, false, false } end,
  }
  local perFrame = 3 -- blocks the other core makes between two pictures
  local all = {}
  package.preload["dgms.synth"] = function()
    return function(code, start, base, volume, bank, w1, w2, w3, w4, ahead, most)
      assert(bank == "bank" and w1 == "wave" and not w2 and not w3 and not w4 and volume == 127 and base == start)
      local j = { ready = {}, over = false, n = 0 }
      j.song = Synth.new(instruments, code == tune.code.s and tune or effect)
      function j.work(count)
        while count > 0 and #j.ready < ahead and not j.over do
          local l, r, d = {}, {}, {}
          for i = 1, 1024 do
            l[i], r[i] = 0, 0
          end
          j.song:render(l, r, 1024)
          for i = 1, 1024 do
            d[2 * i - 1], d[2 * i] = l[i], r[i]
          end
          count, j.n, j.ready[#j.ready + 1] = count - 1, j.n + 1, d
          j.over = j.song.done or most and j.n >= most
        end
      end
      all[#all + 1] = j
      local job = {}
      function job:take(to)
        local d = table.remove(j.ready, 1)
        for i, v in ipairs(d or {}) do
          to[i] = v
        end
        return d ~= nil
      end
      function job:ready(count) -- waits
        if count then j.work(count - #j.ready) end
        return #j.ready, j.over, 1
      end
      function job:close()
        closed, j.over, j.ready = closed + 1, true, {}
      end
      return job
    end
  end
  package.loaded["src.mixer"], package.loaded["src.sound"] = nil, nil
  local Sound, App, Settings = require("src.sound"), require("src.app"), require("src.settings")
  App.content, Settings.effects, Settings.music = { sound = function() return instruments end }, 1, 1
  Sound.start()
  Sound.music(1)
  local m = streams[1]
  assert(m.playing and m.waiting == 8, "it is heard at once")
  local function pass(seconds, each)
    for _ = 1, seconds * 60 do
      now = now + 1 / 60
      for _, s in ipairs(streams) do
        s.heard = (s.heard or 0) + Synth.RATE / 60
        while s.heard >= 1024 and s.waiting > 0 do
          s.heard, s.waiting = s.heard - 1024, s.waiting - 1
        end
        if s.waiting == 0 then s.playing = false end
      end
      for _, j in ipairs(all) do
        j.work(perFrame)
      end
      Sound.update()
      if each then each() end
    end
  end
  pass(1)
  assert(m.waiting >= 47 and Sound.stats().voices == 1 and Sound.stats().ahead > 1.4, "as far ahead as it goes")
  local function same(got, song)
    local whole, l, r = Synth.new(instruments, song), {}, {}
    for i = 1, #got / 2 do
      l[i], r[i] = 0, 0
    end
    whole:render(l, r, #got / 2)
    for i = 1, #got / 2 do
      assert(got[2 * i - 1] == l[i] and got[2 * i] == r[i], "the same sound")
    end
    return whole.done
  end
  assert(not same(m.queued, tune))
  Sound.effect(5)
  local e = streams[2]
  assert(e.playing and e.waiting == 2 and #kept == 0 and Sound.left(5) > 0, "an effect too")
  local got = e.queued
  pass(1)
  assert(
    #kept == 1 and #kept[1].data == #got and same(got, effect) and closed == 1 and Sound.left(5) == 0,
    "kept whole"
  )
  Sound.effect(5)
  assert(#all == 2 and kept[1].playing, "the second time it is there")
  pass(4)
  assert(not m.playing and same(m.queued, tune), "to its end")
  Sound.music(1)
  assert(#all == 3 and m.playing and closed == 2, "once more")
  Sound.music(nil)
  assert(closed == 3 and not m.playing)
  package.preload["dgms.synth"], package.loaded["vita.synth"] = nil, nil
end
