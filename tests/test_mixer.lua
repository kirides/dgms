-- The synthesizer in C++ (tools/vita/synth.cpp, mixer.cpp) against src/synth.lua, on made up tunes with all commands:
--   luajit tests/test_mixer.lua [library] [how many tunes]
-- Without a library it builds one, as tests/test_native.lua does. tools/synth_compare.lua does the same with the tunes
-- of a ROM.
package.path = "./?.lua;" .. package.path
local ffi = require("ffi")
local path = arg[1]
if not path then
  path = os.tmpname()
  local built = os.execute("sh tests/native.sh " .. path .. " 2>" .. path .. ".log")
  if built ~= 0 and built ~= true then
    print("skipped, no library: see " .. path .. ".log")
    return
  end
end
package.preload["dgms.synth"] = assert(package.loadlib(path, "luaopen_dgms_synth"))
local Mixer = require("src.mixer")
assert(Mixer.there, "src/mixer.lua finds it")
local Bytes, Sdat, Synth = require("src.rom.bytes"), require("src.rom.sdat"), require("src.synth")
local char, floor, BLOCK = string.char, math.floor, Mixer.BLOCK

local state = 4711
local function dice(a, b)
  state = (state * 16807) % 2147483647
  return a + state % (b - a + 1)
end
local function u16(v) return char(v % 256, floor(v / 256) % 256) end
local function u32(v) return u16(v % 65536) .. u16(floor(v / 65536)) end
local function junk(n)
  local out = {}
  for i = 1, n do
    out[i] = char(dice(0, 255))
  end
  return table.concat(out)
end

-- Samples: 8 bit, 16 bit and compressed, with and without a loop
local function samples()
  local all, at, places = {}, 0x3C + 4 * 6, {}
  for i = 0, 5 do
    local words, first = dice(20, 900), i < 3 and dice(1, 9) or 0
    local start = i % 3 == 2 and u16(dice(0, 65535)) .. u16(dice(0, 88)) or junk(4)
    all[i + 1] = char(i % 3, i < 3 and 1 or 0)
      .. u16(dice(4000, 32000))
      .. u16(0)
      .. u16(first)
      .. u32(words)
      .. start
      .. junk(4 * (words + first - 1))
    places[i + 1], at = u32(at), at + #all[i + 1]
  end
  return ("\0"):rep(0x38) .. u32(6) .. table.concat(places) .. table.concat(all)
end

-- One instrument for each program: samples, pulses, noise
local function instruments()
  local heads, defs, at = {}, {}, 0x3C + 4 * 10
  for i = 0, 9 do
    local kind = i < 6 and 1 or i < 9 and 2 or 3
    heads[i + 1] = char(kind) .. u16(at) .. "\0"
    defs[i + 1] = u16(i < 6 and i or i - 4)
      .. u16(0)
      .. char(dice(40, 80), dice(60, 127), dice(60, 127), dice(60, 127), dice(3, 11) * 25 % 256, dice(0, 127))
    at = at + #defs[i + 1]
  end
  return ("\0"):rep(0x38) .. u32(10) .. table.concat(heads) .. table.concat(defs)
end

local function length(n) return n < 128 and char(n) or char(128 + floor(n / 128), n % 128) end
-- Notes, rests and settings. No numbers at random: each side has its own.
local BYTES = { 0xC0, 0xC1, 0xC2, 0xC4, 0xC5, 0xC6, 0xCA, 0xCB, 0xCD, 0xCE, 0xCF, 0xD0, 0xD1, 0xD2, 0xD3, 0xD5 }
local function phrase(n)
  local out = {}
  for i = 1, n do
    local k = dice(1, 20)
    if k <= 9 then
      out[i] = char(dice(30, 95), dice(30, 127)) .. length(dice(1, 200))
    elseif k == 10 then
      out[i] = "\128" .. length(dice(1, 60))
    elseif k == 11 then
      out[i] = "\129" .. length(dice(0, 10)) -- 10: there is none
    elseif k == 12 then
      out[i] = char(0xC7, dice(0, 1)) .. "\128" .. length(dice(5, 40))
    elseif k == 13 then
      out[i] = char(0xC8, dice(0, 1), 0xC9, dice(40, 80))
    elseif k == 14 then
      out[i] = char(0xCC, dice(0, 2), 0xE0) .. u16(dice(0, 30))
    elseif k == 15 then
      out[i] = char(0xE3) .. u16(dice(-600, 600))
    elseif k == 16 then
      out[i] = char(0xC3, dice(-5, 5) % 256)
    elseif k == 17 then
      out[i] = char(dice(0xB0, 0xB5), dice(0, 3))
        .. u16(dice(-9, 9)) -- a variable,
        .. char(dice(0xB8, 0xBD), dice(0, 3))
        .. u16(dice(-9, 9)) -- a question about one,
        .. char(0xA2, dice(40, 80), 100, 20) -- and a note only if it is so
        .. char(0xA1, 0xC1, dice(0, 3))
    else
      out[i] = char(BYTES[dice(1, #BYTES)], dice(20, 127))
    end
  end
  return table.concat(out)
end

local function tune()
  local tracks, bodies = dice(1, 16), {}
  local at, head = 7 + 5 * (tracks - 1), "\254" .. u16(0xFFFF) .. "\225" .. u16(dice(60, 240)) .. "\128\0"
  head = head:sub(1, 6) .. "\128" -- a rest of 0 ticks, its length is the byte that follows
  head, at = head .. "\0", at + 1
  for i = 1, tracks do
    -- a part played a few times
    bodies[i] = phrase(dice(2, 12)) .. char(0xD4, dice(2, 4)) .. "\128\6" .. phrase(dice(1, 8)) .. "\252" .. "\255"
  end
  local starts = {}
  for i = 1, tracks do
    starts[i], at = at, at + #bodies[i]
  end
  for i = 2, tracks do
    head = head .. char(0x93, i - 1) .. u16(starts[i]) .. "\0"
  end
  return head .. table.concat(bodies)
end

local MOST = 12 -- of 32767: C++ adds up in float
local KNEE = 0.75 -- as in src/sound.lua
local function soft(x)
  local a = math.abs(x)
  if a <= KNEE then return x end
  a = (a - KNEE) / (1 - KNEE)
  a = KNEE + (1 - KNEE) * a / (1 + a)
  return x < 0 and -a or a
end

local songs, seconds, worst, ended, loud, voices = tonumber(arg[2]) or 60, 8, 0, 0, 0, 0
local out = ffi.new("int16_t[?]", 2 * BLOCK)
local data = { getPointer = function() return out end }
do
  local job = Mixer.new({ files = function() return instruments(), { samples(), false, false, false } end }, {
    code = Bytes.new("\255"),
    base = 0,
    start = 0,
    bank = 0,
    volume = 127,
  }, 2)
  assert(job:ready(1, 1000) == 1)
  assert(job:take(data) and job.done and not job:take(data), "a tune of nothing is over at once")
  job:close()
  job:close()
  assert(job:ready() == 0 and not job:take(data), "closed")
end
for n = 1, songs do
  local waves, bank, code = samples(), instruments(), tune()
  local swar, sbnk = Bytes.new(waves), Bytes.new(bank)
  local known = {}
  local archive = {
    files = function() return bank, { waves, false, false, false } end,
    instrument = function(_, program, key)
      local id = program * 256 + key
      if known[id] == nil then
        local d = Sdat.instrument(sbnk, program, key) or false
        if d and d.kind == "sample" then d.wave = Sdat.wave(swar, swar:u32(0x3C + 4 * d.number)) end
        known[id] = d
      end
      return known[id] or nil
    end,
  }
  local song = { code = Bytes.new(code), base = 0, start = 0, bank = 0, volume = dice(60, 127) }
  local lua, cpp = Synth.new(archive, song), assert(Mixer.new(archive, song, 6))
  for b = 1, seconds * Synth.RATE / BLOCK do
    local l, r = {}, {}
    for i = 1, BLOCK do
      l[i], r[i] = 0, 0
    end
    lua:render(l, r, BLOCK)
    voices = math.max(voices, #lua.voices)
    assert(cpp:ready(1, 5000) >= 1, "it makes the next one in time")
    assert(cpp:take(data))
    for i = 1, BLOCK do
      local a, c = soft(l[i]) * 32767, soft(r[i]) * 32767
      local d = math.max(math.abs(a - out[2 * i - 2]), math.abs(c - out[2 * i - 1]))
      if a ~= 0 then loud = loud + 1 end
      worst = math.max(worst, d)
      if d > MOST then
        error(("tune %d differs by %.1f of 32767 after %.3f s"):format(n, d, (b - 1 + i / BLOCK) / 32))
      end
    end
    assert(cpp.done == (lua.done or false), "both end at the same time")
    if lua.done then
      ended = ended + 1
      break
    end
  end
  cpp:close()
end
assert(loud > 1e5 and voices > 8, "there was something to hear")
-- Many at a time, closed while they are made
for _ = 1, 20 do
  local jobs = {}
  for i = 1, 8 do
    local waves, bank = samples(), instruments()
    local archive = { files = function() return bank, { waves, false, false, false } end }
    jobs[i] = Mixer.new(archive, { code = Bytes.new(tune()), base = 0, start = 0, bank = 0, volume = 127 }, 40)
  end
  jobs[3]:ready(3, 1000)
  for i = 1, 6 do
    jobs[i]:close()
  end
  jobs = nil
  collectgarbage()
end
print(
  ("ok  %d tunes the same, %d of them to their end, up to %d voices; off by at most %.1f of 32767"):format(
    songs,
    ended,
    voices,
    worst
  )
)
