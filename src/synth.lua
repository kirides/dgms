-- Plays a tune or an effect of src/rom/sdat.lua the way the DS does: a sequencer with 16 tracks and voices with
-- envelopes, both worked on 192 times a second. Pure Lua; song:render(left, right, n) adds n samples to two lists.
-- song.done: it has ended.
local bit = require("bit")
local band, rshift, bxor = bit.band, bit.rshift, bit.bxor
local floor, ceil, max, min, sin, log10 =
  math.floor, math.ceil, math.max, math.min, math.sin, math.log10 or function(x) return math.log(x, 10) end

local S = {}
S.__index = S
S.RATE = 32768
-- What the console reckons with: a sound unit that counts 16756991 times a second, and a timer of 2728 x 64 cycles
-- of the ARM7 for the steps
local UNIT, CLOCK = 16756991, 33513982 / 64 / 2728
-- Seconds into a step until it looks whether the sample of channel 0 is over, and for each further channel (measured
-- in melonDS; how long it takes depends on how much there is to do)
local LOOKS, EACH = 0.0001, 0.000011
local PULSE = 8006 -- the timer of pulses and noise at their own key
-- The 16 channels of the DS in the order it hands them out. Samples can use all of them, pulses only 8 to 13, noise 14
-- and 15.
local ORDER = { 4, 5, 6, 7, 2, 0, 3, 1, 8, 9, 10, 11, 14, 12, 15, 13 }
local CHANNELS = { sample = ORDER, pulse = { 8, 9, 10, 11, 12, 13 }, noise = { 14, 15 } }
local PRIORITY, RELEASED = 64, 1 -- of a track unless it says otherwise; of a note that fades away
local LOUDNESS = 0.8 -- of one voice at full volume, so that a few together do not clip
-- More than any tune has (the DS itself ends at a step of 32). Broken files would keep it busy for ever.
local FASTEST, HIGHEST = 32767, 1024 -- tempo, and samples of a wave for one that is heard

-- Loudness in tenths of a decibel, as the envelopes count it.
local LEVEL = { [0] = -723 }
for i = 1, 127 do
  LEVEL[i] = max(-723, floor(400 * log10(i / 127) + 0.5))
end
-- What the registers of a channel make of a loudness: 7 bits and a shift
local GAIN, WEIGHT = { [723] = 0 }, { [723] = 0 } -- WEIGHT: of two voices, which one is louder
for i = 0, 722 do
  local shift = i > 240 and 16 or i > 120 and 4 or i > 60 and 2 or 1
  local v = floor(128 * shift * 10 ^ (-i / 200) + 0.5)
  if v >= 127 then v = (i == 0 or shift == 16) and 127 or 126 end
  WEIGHT[i], GAIN[i] = v / shift, (v == 127 and 128 or v) / 128 / shift -- 127 sounds like 128
end
local WAVE = {} -- of a vibrato, 128 steps
for i = 0, 127 do
  local v = floor(127 * sin((i % 64) * math.pi / 64) + 0.5)
  WAVE[i] = i < 64 and v or -v
end
local QUICK = { [0] = 0, 1, 5, 14, 26, 38, 51, 63, 73, 84, 92, 100, 109, 116, 123, 127, 132, 137, 143 }
local STEP = {} -- the timer for a pitch below that of the sample, 768 to the octave
for i = 0, 767 do
  STEP[i] = floor(65536 * 2 ^ (i / 768) + 0.5)
end
local function attackRate(v) return v >= 109 and QUICK[127 - v] or 255 - v end
local function fallRate(v)
  if v == 127 then
    return 0xFFFF
  elseif v == 126 then
    return 0x3C00
  elseif v < 50 then
    return v * 2 + 1
  end
  return floor(0x1E00 / (126 - v))
end

local function track(pc)
  return {
    pc = pc,
    wait = 0,
    stack = {},
    loops = {},
    program = 0,
    volume = 127,
    expression = 127,
    pan = 0,
    bend = 0,
    range = 2,
    transpose = 0,
    noteWait = true,
    porta = false,
    portaKey = 60,
    portaTime = 0,
    sweep = 0,
    modType = 0,
    modDepth = 0,
    modSpeed = 16,
    modRange = 1,
    modDelay = 0,
    priority = PRIORITY,
  }
end

-- archive: of sdat.lua; song: from archive.tune or archive.effect
function S.new(archive, song)
  return setmetatable({
    archive = song.archive or archive, -- song.archive: a mod took it from another game
    code = song.code,
    base = song.base,
    bank = song.bank,
    important = song.channels or 0,
    -- unlike all the others, which count twice (melonDS: a tune of volume 95 loses 2.5 dB)
    level = song.volume > 0 and floor(200 * log10(song.volume / 127) + 0.5) or -723,
    master = 127,
    tempo = 120,
    count = 240,
    tracks = { track(song.start) },
    voices = {},
    channels = {},
    vars = {},
    left = 0,
    rate = S.RATE,
    report = { notes = 0, stolen = 0, refused = 0, unknown = {} },
  }, S) -- what tools/sound_report.lua counts
end

local function s8(v) return v >= 128 and v - 256 or v end
local function s16(v) return v >= 32768 and v - 65536 or v end

-- A channel for a new note: a free one, else that of the least important note, among equals the quietest. A note that
-- has just begun counts as loud, although its envelope still starts from silence. nil: all others are more important.
function S:channel(kind, priority)
  local best, least, quietest
  for _, c in ipairs(CHANNELS[kind]) do
    local v = self.channels[c]
    if not v or v.done then return c end
    local p = v.stage == "release" and RELEASED or v.priority
    if not best or p < least or p == least and v.loud < quietest then
      best, least, quietest = c, p, v.loud
    end
  end
  if priority < least then return nil end
  return best
end

-- What a note takes over from its track. One that fades away no longer does: a bend or a new volume leaves it alone.
local function follow(self, v)
  local t = v.track
  v.bend, v.pan = floor(t.bend * t.range / 2), t.pan
  v.volume = LEVEL[t.volume] + LEVEL[t.expression] + LEVEL[self.master]
  v.modType, v.modDepth, v.modRange, v.modSpeed, v.modDelay = t.modType, t.modDepth, t.modRange, t.modSpeed, t.modDelay
end
-- All notes of a track fade away now, whatever length they had
local function releaseAll(self, t)
  for _, v in ipairs(self.voices) do
    if v.track == t and v.stage ~= "release" then
      follow(self, v)
      v.length, v.stage = nil, "release"
    end
  end
end

function S:note(t, key, velocity, length)
  key = max(0, min(127, key + t.transpose))
  local v = t.tie and t.tied
  if v and not v.done then
    v.key = key
  else
    local d = self.archive.instrument(self.bank, t.program, key)
    local report = self.report
    report.notes, t.notes = report.notes + 1, (t.notes or 0) + 1
    if not d then
      local name = t.program .. ":" .. key
      report.unknown[name] = (report.unknown[name] or 0) + 1
      t.lost, t.portaKey = (t.lost or 0) + 1, key
      return nil
    end
    local priority = min(255, self.important + t.priority)
    local c = self:channel(d.kind, priority)
    if not c then
      report.refused, t.lost, t.portaKey = report.refused + 1, (t.lost or 0) + 1, key
      return nil
    end
    local old = self.channels[c]
    if old and not old.done then
      if old.stage ~= "release" then report.stolen = report.stolen + 1 end
      old.done = true
      for i, o in ipairs(self.voices) do
        if o == old then
          table.remove(self.voices, i)
          break
        end
      end
    end
    v = {
      track = t,
      def = d,
      wave = d.wave,
      channel = c,
      key = key,
      amp = -723 * 128,
      stage = "attack",
      priority = priority,
      loud = 127,
      pos = 0,
      lead = d.wave and d.wave.lead or 0,
      lfsr = 0x7FFF,
      noise = 1,
      lfo = 0,
      lfoWait = 0,
      attack = attackRate(d.attack),
      decay = fallRate(d.decay),
      sustain = LEVEL[min(127, d.sustain)] * 128,
      release = fallRate(d.release == 255 and 0 or d.release),
    }
    self.voices[#self.voices + 1], self.channels[c] = v, v
    follow(self, v)
  end
  if t.attack then v.attack = attackRate(t.attack) end
  if t.decay then v.decay = fallRate(t.decay) end
  if t.sustain then v.sustain = LEVEL[t.sustain] * 128 end
  if t.release then v.release = fallRate(t.release) end
  v.velocity = LEVEL[velocity]
  -- An instrument with the release 255, usually a drum, does not care when its note ends: the sample rings out.
  v.length = not t.tie and length > 0 and v.def.release ~= 255 and length or nil
  v.sweep, v.swept = t.sweep, 0
  if t.porta then v.sweep = v.sweep + (t.portaKey - key) * 64 end
  if t.portaTime == 0 then
    v.sweepLength, v.sweepBySong = length, true
  else
    v.sweepLength, v.sweepBySong = floor(t.portaTime * t.portaTime * math.abs(v.sweep) / 2048), false
  end
  t.portaKey, t.tied = key, v
  return v
end

-- What the command reads that is carried out now: its code, its track, and the argument a prefix gave. A song has
-- hundreds of commands a second, so they are read by functions of the file and not by new ones each time.
local code, reader, given
local function u8()
  local v = code:u8(reader.pc)
  reader.pc = reader.pc + 1
  return v or 0xFF
end
local function u16() return u8() + 256 * u8() end
local function varlen()
  local n = 0
  repeat
    local b = u8()
    n = n * 128 + band(b, 127)
  until b < 128
  return n
end
local function lead()
  if given then return reader.first end
  return u8()
end
local function byte()
  if given then return band(given, 0xFF) end
  return u8()
end
local function word()
  if given then return given end
  return s16(u16())
end
local function length() return given or varlen() end

-- One command. Prefixes give the last argument another way: 0xA0 at random, 0xA1 from a variable.
function S:command(t)
  code, reader, given = self.code, t, nil
  local c, skip = u8(), false
  if c == 0xA2 then
    skip = not self.yes
    c = u8()
  end
  if c == 0xA0 or c == 0xA1 then
    local how, first = c, nil
    c = u8()
    if c < 0x80 or (c >= 0xB0 and c <= 0xBD) then first = u8() end
    if how == 0xA0 then
      local a, b = s16(u16()), s16(u16())
      given = math.random(min(a, b), max(a, b))
    else
      given = self.vars[u8()] or 0
    end
    t.first = first
  end

  if c < 0x80 then
    local velocity, n = lead(), length()
    if skip then return end
    local v = self:note(t, c, min(127, velocity), max(0, n))
    if t.noteWait then
      t.wait = n
      if n == 0 then t.waitFor = v end
    end
  elseif c == 0x80 then
    local n = length()
    if not skip then t.wait = n end
  elseif c == 0x81 then
    local n = length()
    if not skip then t.program = band(n, 0x7FFF) end
  elseif c == 0x93 then
    local _, to = u8(), u8() + 256 * u8() + 65536 * u8()
    if not skip and #self.tracks < 16 then self.tracks[#self.tracks + 1] = track(self.base + to) end
  elseif c == 0x94 or c == 0x95 then
    local to = u8() + 256 * u8() + 65536 * u8()
    if skip then return end
    if c == 0x95 then t.stack[#t.stack + 1] = t.pc end
    t.pc = self.base + to
  elseif c >= 0xB0 and c <= 0xBD then
    local i, n = lead(), word()
    if skip then return end
    local v = self.vars[i] or -1
    if c == 0xB0 then
      v = n
    elseif c == 0xB1 then
      v = v + n
    elseif c == 0xB2 then
      v = v - n
    elseif c == 0xB3 then
      v = v * n
    elseif c == 0xB4 then
      if n ~= 0 then
        v = v / n
        v = v < 0 and math.ceil(v) or floor(v)
      end
    elseif c == 0xB5 then
      v = n >= 0 and v * 2 ^ n or floor(v / 2 ^ -n)
    elseif c == 0xB6 then
      v = n < 0 and -math.random(0, -n) or math.random(0, n)
    elseif c == 0xB8 then
      self.yes = v == n
    elseif c == 0xB9 then
      self.yes = v >= n
    elseif c == 0xBA then
      self.yes = v > n
    elseif c == 0xBB then
      self.yes = v <= n
    elseif c == 0xBC then
      self.yes = v < n
    elseif c == 0xBD then
      self.yes = v ~= n
    end
    self.vars[i] = v
  elseif c >= 0xC0 and c <= 0xD6 then
    local v = byte()
    if skip then return end
    if c == 0xC0 then
      t.pan = v - 64
    elseif c == 0xC1 then
      t.volume = min(127, v)
    elseif c == 0xC2 then
      self.master = min(127, v)
    elseif c == 0xC3 then
      t.transpose = s8(v)
    elseif c == 0xC4 then
      t.bend = s8(v)
    elseif c == 0xC5 then
      t.range = v
    elseif c == 0xC6 then
      t.priority = v
    elseif c == 0xC7 then
      t.noteWait = v ~= 0
    elseif c == 0xC8 then
      t.tie = v ~= 0
      releaseAll(self, t)
      t.tied = nil
    elseif c == 0xC9 then
      t.portaKey, t.porta = v + t.transpose, true
    elseif c == 0xCA then
      t.modDepth = v
    elseif c == 0xCB then
      t.modSpeed = v
    elseif c == 0xCC then
      t.modType = v
    elseif c == 0xCD then
      t.modRange = v
    elseif c == 0xCE then
      t.porta = v ~= 0
    elseif c == 0xCF then
      t.portaTime = v
    elseif c == 0xD0 then
      t.attack = min(127, v)
    elseif c == 0xD1 then
      t.decay = min(127, v)
    elseif c == 0xD2 then
      t.sustain = min(127, v)
    elseif c == 0xD3 then
      t.release = min(127, v)
    elseif c == 0xD4 then
      t.loops[#t.loops + 1] = { pc = t.pc, n = v }
    elseif c == 0xD5 then
      t.expression = min(127, v)
    end
  elseif c == 0xE0 or c == 0xE1 or c == 0xE3 then
    local v = word()
    if skip then return end
    if c == 0xE0 then
      t.modDelay = v
    elseif c == 0xE1 then
      self.tempo = min(FASTEST, v)
    else
      t.sweep = v
    end
  elseif c == 0xFE then
    u16() -- how many tracks there will be
  elseif skip then
    return
  elseif c == 0xFC then
    local l = t.loops[#t.loops]
    if l then
      if l.n ~= 0 then
        l.n = l.n - 1
        if l.n == 0 then
          table.remove(t.loops)
          return
        end
      end
      t.pc = l.pc
    end
  elseif c == 0xFD then
    t.pc = table.remove(t.stack) or t.pc
  else
    t.ended = true
  end
end

function S:tick()
  for _, v in ipairs(self.voices) do
    if v.length then v.length = v.length - 1 end
    if v.sweepBySong and v.swept < v.sweepLength then v.swept = v.swept + 1 end
  end
  local playing, i = false, 1
  while self.tracks[i] do -- the list can grow meanwhile
    local t = self.tracks[i]
    if t.waitFor and t.waitFor.done then t.waitFor = nil end
    if not t.ended and not t.waitFor then
      if t.wait > 0 then t.wait = t.wait - 1 end
      local steps = 0
      while t.wait <= 0 and not t.waitFor and not t.ended do
        self:command(t)
        steps = steps + 1
        if steps > 2000 then t.ended = true end
      end
      if t.ended then releaseAll(self, t) end
    end
    playing = playing or not t.ended
    i = i + 1
  end
  self.over, code, reader = not playing, nil, nil -- the bytes of a game that is left must not stay
end

-- Envelope, vibrato and pitch of a voice, 192 times a second. false: it is silent now.
function S:shape(v)
  if v.stage == "attack" then
    v.amp = -floor(-v.amp * v.attack / 256)
    if v.amp >= 0 then
      v.amp, v.stage = 0, "decay"
    end
  elseif v.stage == "decay" then
    v.amp = v.amp - v.decay
    if v.amp <= v.sustain then
      v.amp, v.stage = v.sustain, "sustain"
    end
  elseif v.stage == "release" then
    v.amp = v.amp - v.release
  end
  local pitch = (v.key - v.def.base) * 64 + v.bend
  if v.sweep ~= 0 and v.swept < v.sweepLength then
    local w = v.sweep * (v.sweepLength - v.swept) / v.sweepLength
    pitch = pitch + (w < 0 and ceil(w) or floor(w))
    if not v.sweepBySong then v.swept = v.swept + 1 end
  end
  local level = floor(v.amp / 128) + v.velocity + v.volume + self.level
  local pan = v.def.pan - 64 + v.pan
  -- The vibrato goes on where nobody hears it, so that one that comes in the middle of a note begins anywhere
  if v.lfoWait < v.modDelay then
    v.lfoWait = v.lfoWait + 1
  else
    if v.modDepth > 0 then
      local wave = WAVE[floor(v.lfo / 256)] * v.modDepth * v.modRange
      if v.modType == 0 then
        pitch = pitch + floor(wave / 256)
      elseif v.modType == 1 then
        level = level + floor(wave * 60 / 16384)
      else
        pan = pan + floor(wave / 256)
      end
    end
    v.lfo = (v.lfo + 64 * v.modSpeed) % 32768
  end
  if level <= -723 and v.stage == "release" then return false end
  level = max(0, min(723, -level))
  local g = GAIN[level] * LOUDNESS
  v.loud = WEIGHT[level]
  pan = max(0, min(127, pan + 64))
  pan = (pan == 127 and 128 or pan) / 128
  v.l, v.r = g * (1 - pan), g * pan
  -- the steps of an octave stand in a table of 16 bits
  local octave = floor(-pitch / 768)
  local timer = floor((v.wave and v.wave.timer or PULSE) * STEP[-pitch - 768 * octave] * 2 ^ (octave - 16))
  timer = max(16, min(0xFFFF, timer))
  if v.def.kind == "pulse" then timer = timer - timer % 4 end
  v.step = min(HIGHEST, UNIT / timer / self.rate)
  return true
end

-- In runs in which the wave neither ends nor starts over, so that the inner loop has nothing to ask: with the questions
-- in it LuaJIT compiled it again and again, and it took twice as long. k + part: the place in the wave
local function sample(v, L, R, from, to)
  local w, step, l, r = v.wave, v.step, v.l, v.r
  if v.ended then return end
  if v.lead > 0 then
    local n = min(to - from + 1, ceil(v.lead / step))
    v.lead, from = v.lead - n * step, from + n
    if v.lead < 0 then
      v.pos, v.lead = -v.lead, 0
    end
  end
  local n, loop = w.n, w.loop
  local k = floor(v.pos)
  local part, whole = v.pos - k, floor(step)
  local rest = step - whole
  local i = from
  while i <= to do
    if k >= n then
      if not loop or loop >= n then
        v.ended = true
        break
      end
      k = loop + (k - n) % (n - loop)
    end
    if k + 1 >= n then -- between the last one and the one after it
      local a = w[k + 1]
      local x = a + ((loop and w[loop + 1] or 0) - a) * part
      L[i], R[i] = L[i] + x * l, R[i] + x * r
      part, k, i = part + rest, k + whole, i + 1
      if part >= 1 then
        part, k = part - 1, k + 1
      end
    else
      local last = min(to, i + max(0, floor((n - 2 - k - part) / step)))
      for j = i, last do
        local a = w[k + 1]
        local x = a + (w[k + 2] - a) * part
        L[j], R[j] = L[j] + x * l, R[j] + x * r
        part, k = part + rest, k + whole
        if part >= 1 then
          part, k = part - 1, k + 1
        end
      end
      i = last + 1
    end
  end
  v.pos = k + part
end

local function pulse(v, L, R, from, to)
  local pos, step, l, r, high = v.pos, v.step / 8, v.l, v.r, 1 - (v.def.duty + 1) / 8
  if v.def.duty == 7 then high = 1 end
  for i = from, to do
    local x = pos >= high and 1 or -1
    L[i], R[i] = L[i] + x * l, R[i] + x * r
    pos = (pos + step) % 1
  end
  v.pos = pos
end

local function noise(v, L, R, from, to)
  local pos, step, l, r, x, y = v.pos, v.step, v.l, v.r, v.lfsr, v.noise
  for i = from, to do
    L[i], R[i] = L[i] + y * l, R[i] + y * r
    pos = pos + step
    while pos >= 1 do
      pos = pos - 1
      if band(x, 1) ~= 0 then
        x, y = bxor(rshift(x, 1), 0x6000), -1
      else
        x, y = rshift(x, 1), 1
      end
    end
  end
  v.pos, v.lfsr, v.noise = pos, x, y
end
local PLAY = { sample = sample, pulse = pulse, noise = noise }

function S:update()
  while self.count >= 240 and not self.over do
    self.count = self.count - 240
    self:tick()
  end
  self.count = self.count + self.tempo
  for _, v in ipairs(self.voices) do
    if v.stage ~= "release" then
      follow(self, v)
      if v.length and v.length <= 0 then
        v.length, v.stage = nil, "release"
      end
    end
  end
  for i = #self.voices, 1, -1 do
    local v = self.voices[i]
    -- The console notices only at the second step after it that a sample is over; until then no note gets its channel
    local over = v.closing
    local w = v.step and not v.ended and v.wave
    v.closing = v.ended
      or w
        and v.lead == 0
        and (w.loop or w.n) >= w.n
        and w.n - v.pos < (LOOKS + EACH * v.channel) * v.step * self.rate
    if over or not self:shape(v) then
      v.done = true
      table.remove(self.voices, i)
    end
  end
  if self.over then
    for _, v in ipairs(self.voices) do
      if not v.length and v.stage ~= "release" then v.stage = "release" end
    end
    self.done = #self.voices == 0
  end
end

function S:render(L, R, n)
  local at = 1
  while at <= n and not self.done do
    if self.left < 1 then
      self.left = self.left + self.rate / CLOCK
      self:update()
    end
    local m = min(n - at + 1, floor(self.left))
    for _, v in ipairs(self.voices) do
      if not v.done then PLAY[v.def.kind](v, L, R, at, at + m - 1) end
    end
    at, self.left = at + m, self.left - m
  end
end

return S
