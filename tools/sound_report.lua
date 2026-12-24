-- Plays the tunes and effects of a ROM without a loudspeaker and tells what gets lost on the way:
--   lovec tools sound_report <ROM> [--seconds=60] [--tune=<n>] [--effect=<n>] [--track=<n>] [--wav=<folder>]
-- One line per tune: tracks that play of those that were opened, notes, notes without an instrument (program:key),
-- notes that found no channel, notes cut off by others, loudest value (above 1 it is pressed together, see
-- src/sound.lua). With --tune or --effect one line per track, too; --track lets only that one sound. The WAV files hold
-- music of the game: keep them out of the repo.
local Synth = require("src.synth")
local M = {}

local BLOCK = 1024

local function wav(path, parts)
  local data = table.concat(parts)
  local function u16(v) return string.char(v % 256, math.floor(v / 256) % 256) end
  local function u32(v) return u16(v % 65536) .. u16(math.floor(v / 65536)) end
  local f = assert(io.open(path, "wb"))
  f:write(
    "RIFF",
    u32(36 + #data),
    "WAVEfmt ",
    u32(16),
    u16(1),
    u16(2),
    u32(Synth.RATE),
    u32(Synth.RATE * 4),
    u16(4),
    u16(16),
    "data",
    u32(#data),
    data
  )
  f:close()
end

-- song: from archive.tune or archive.effect. o: seconds, track (from 0), wav = file
function M.play(archive, song, o)
  local s, peak, parts, L, R = Synth.new(archive, song), 0, {}, {}, {}
  if o.track then
    local note = s.note
    function s:note(t, ...)
      local v = note(self, t, ...)
      if v and self.tracks[o.track + 1] ~= t then v.velocity = -2000 end
      return v
    end
  end
  local blocks = math.ceil(o.seconds * Synth.RATE / BLOCK)
  for i = 1, blocks do
    if s.done then break end
    for k = 1, BLOCK do
      L[k], R[k] = 0, 0
    end
    s:render(L, R, BLOCK)
    local out = {}
    for k = 1, BLOCK do
      peak = math.max(peak, math.abs(L[k]), math.abs(R[k]))
      if o.wav then
        for c, x in ipairs({ L[k], R[k] }) do
          x = math.floor(math.max(-1, math.min(1, x)) * 32767) % 65536
          out[c + 2 * (k - 1)] = string.char(x % 256, math.floor(x / 256))
        end
      end
    end
    parts[i] = table.concat(out)
  end
  if o.wav then wav(o.wav, parts) end
  return s, peak
end

function M.line(name, s, peak)
  local playing, unknown = 0, {}
  for _, t in ipairs(s.tracks) do
    if (t.notes or 0) > (t.lost or 0) then playing = playing + 1 end
  end
  for k, n in pairs(s.report.unknown) do
    unknown[#unknown + 1] = k .. "x" .. n
  end
  table.sort(unknown)
  return ("%-11s bank %3d  tracks %2d/%2d  notes %5d  refused %4d  cut %4d  peak %.2f  %s  %s"):format(
    name,
    s.bank,
    playing,
    #s.tracks,
    s.report.notes,
    s.report.refused,
    s.report.stolen,
    peak,
    s.done and "ends" or "goes on",
    #unknown > 0 and "NO INSTRUMENT " .. table.concat(unknown, " ") or ""
  )
end

function M.main(args)
  local o, rom = {}, nil
  for _, a in ipairs(args) do
    local k, v = a:match("^%-%-(%w+)=(.*)$")
    if k then
      o[k] = tonumber(v) or v
    else
      rom = a
    end
  end
  assert(
    rom,
    "lovec tools sound_report <ROM> [--seconds=60] [--tune=<n>] [--effect=<n>] [--track=<n>] [--wav=<folder>]"
  )
  local content = require("src.games").load(require("src.rom.romfile").file(assert(io.open(rom, "rb"))))
  local archive = content.sound()
  local names =
    { [0] = "tunes", "effect archives", "banks", "sample archives", "players", "groups", "stream players", "streams" }
  for i = 0, 7 do
    print(("%-16s %d"):format(names[i], archive.count(i)))
  end
  local function run(kind, n)
    local song = archive[kind](n)
    if not song then
      print(("%s %d: empty"):format(kind, n))
      return
    end
    local name = kind .. " " .. n
    local s, peak = M.play(archive, song, {
      seconds = o.seconds or 60,
      track = o.track,
      wav = o.wav
        and ("%s/%s_%s_%d%s.wav"):format(o.wav, content.game.id, kind, n, o.track and "_track" .. o.track or ""),
    })
    print(M.line(name, s, peak))
    if o.tune or o.effect then
      for i, t in ipairs(s.tracks) do
        print(
          ("  track %2d  notes %5d  lost %4d  program %3d  volume %3d  expression %3d  priority %3d%s"):format(
            i - 1,
            t.notes or 0,
            t.lost or 0,
            t.program,
            t.volume,
            t.expression,
            t.priority,
            t.ended and "  ended" or ""
          )
        )
      end
    end
    io.stdout:flush()
  end
  if o.tune or o.effect then
    if o.tune then run("tune", o.tune) end
    if o.effect then run("effect", o.effect) end
    return
  end
  for n = 0, archive.tunes - 1 do
    run("tune", n)
  end
  for n = 0, archive.effects - 1 do
    run("effect", n)
  end
end

return M
