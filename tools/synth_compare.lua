-- Compares the synthesizer of the PS Vita (tools/vita/synth.cpp) with src/synth.lua, on every tune and effect of a ROM:
--   clang++ -O2 -std=c++14 -shared -DSYNTH_LIBRARY -o <library> tools/vita/synth.cpp
--   lovec tools synth_compare <ROM> <library> [--seconds=20] [--part=1/4]
-- One line for each that differs by more than --most=2 of 32767, then a summary with the time both took.
local ffi = require("ffi")
require("love.sound")
local Synth = require("src.synth")
local M = {}
local BLOCK = 1024

ffi.cdef([[
  void *synth_new(const uint8_t *const *files, const int *sizes, int start, int base, int volume, int important);
  void synth_render(void *song, int16_t *out, int n);
  int synth_done(void *song);
  void synth_free(void *song);
]])

-- Notes at random have to be the same in both.
local seed
local function random(a, b)
  seed = (seed * 1103515245ULL + 12345ULL) % 4294967296ULL
  return a + math.floor(tonumber(seed / 65536ULL % 32768ULL) / 32768 * (b - a + 1))
end

function M.main(args)
  local rom, library, o = args[1], args[2], { seconds = 20, part = "1/1", most = 2 }
  for i = 3, #args do
    local k, v = args[i]:match("^%-%-(%w+)=(.*)$")
    o[k] = tonumber(v) or v
  end
  local lib = ffi.load(library)
  local content = require("src.games").load(require("src.rom.romfile").file(assert(io.open(rom, "rb"))))
  local archive, clock = content.sound(), love.timer.getTime
  local mine, of = o.part:match("(%d+)/(%d+)")
  mine, of = tonumber(mine), tonumber(of)
  local all, sum = {}, { songs = 0, samples = 0, off = 0, worst = 0, lua = 0, cpp = 0, bad = 0, ends = 0 }
  for n = 0, archive.tunes - 1 do
    all[#all + 1] = { "tune", n }
  end
  for n = 0, archive.effects - 1 do
    all[#all + 1] = { "effect", n }
  end
  local L, R, out = {}, {}, ffi.new("int16_t[?]", 2 * BLOCK)
  local want = love.sound.newSoundData(BLOCK, Synth.RATE, 16, 2)
  local Sound = require("src.sound")
  local real = math.random
  for i, what in ipairs(all) do
    local def = i % of == mine % of and archive[what[1]](what[2])
    local bank, waves
    if def then
      bank, waves = archive.files(def.bank)
    end
    if bank then
      if i % 20 < of then archive.tidy(0) end
      local files, sizes = ffi.new("const uint8_t *[6]"), ffi.new("int[6]")
      for k, s in ipairs({ def.code.s, bank, unpack(waves) }) do
        files[k - 1], sizes[k - 1] = s and ffi.cast("const uint8_t *", s) or nil, s and #s or 0
      end
      local c = lib.synth_new(files, sizes, def.start, def.base, def.volume, def.channels or 0)
      local s, worst, first = Synth.new(archive, def), 0, nil
      seed = 1ULL
      math.random = random
      for b = 0, math.ceil(o.seconds * Synth.RATE / BLOCK) - 1 do
        for k = 1, BLOCK do
          L[k], R[k] = 0, 0
        end
        local t = clock()
        s:render(L, R, BLOCK)
        local t2 = clock()
        lib.synth_render(c, out, BLOCK)
        sum.lua, sum.cpp = sum.lua + t2 - t, sum.cpp + clock() - t2
        Sound.write(want, 0, L, R, BLOCK)
        local p = ffi.cast("int16_t *", want:getFFIPointer())
        for k = 0, 2 * BLOCK - 1 do
          local d = math.abs(p[k] - out[k])
          if d > 0 then sum.off = sum.off + 1 end
          if d > worst then worst = d end
          if d > o.most and not first then first = b * BLOCK + math.floor(k / 2) end
        end
        sum.samples = sum.samples + 2 * BLOCK
        if (s.done or false) ~= (lib.synth_done(c) ~= 0) then first = first or b * BLOCK end
        if s.done then
          sum.ends = sum.ends + 1
          break
        end
      end
      math.random = real
      lib.synth_free(c)
      sum.songs, sum.worst = sum.songs + 1, math.max(sum.worst, worst)
      if first then
        sum.bad = sum.bad + 1
        print(("%s %d: off by up to %d, first after %.3f s"):format(what[1], what[2], worst, first / Synth.RATE))
      end
    end
  end
  print(
    ("%s %s: %d songs (%d to their end), %d of them differ; %.4f%% of all samples, by at most %d; Lua %.1f s, C++ %.2f s"):format(
      content.game.id,
      o.part,
      sum.songs,
      sum.ends,
      sum.bad,
      100 * sum.off / sum.samples,
      sum.worst,
      sum.lua,
      sum.cpp
    )
  )
end

return M
