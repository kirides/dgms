-- The synthesizer in C++ and on a core of its own (tools/vita/mixer.cpp), where it is there (src/cpp.lua). It makes the
-- same sound as src/synth.lua, but a whole block of BLOCK samples at a time, and before somebody asks for it.
local Cpp = require("src.cpp")
local native = Cpp.find("dgms.synth") or Cpp.find("vita.synth") -- the second in older apps of the Vita
local M = { BLOCK = 1024, there = type(native) == "function" }
M.__index = M

-- A song of an archive (src/rom/sdat.lua). ahead: how many blocks are kept ready; most: how many there will be at
-- most, nil: until it ends. nil: this one is for src/synth.lua
function M.new(archive, song, ahead, most)
  archive = song.archive or archive
  if not M.there or not archive.files then return nil end
  local bank, waves = archive.files(song.bank)
  if not bank then return nil end
  local w = waves
  local ok, job = pcall(
    native,
    song.code.s,
    song.start,
    song.base,
    song.volume,
    bank,
    w[1],
    w[2],
    w[3],
    w[4],
    ahead,
    most,
    song.channels
  )
  if not ok then return nil end -- no thread for it
  return setmetatable({ job = job, blocks = true, done = false }, M)
end

-- The next block goes to `data` (SoundData). false: none is ready. done: that was the last
function M:take(data)
  local taken = self.job:take(data:getPointer())
  local n, over = self.job:ready()
  self.done = over and n == 0
  return taken
end

-- How many blocks are ready; waits up to ms for `count` of them
function M:ready(count, ms) return (self.job:ready(count, ms)) end
function M:count() return (select(3, self.job:ready())) end
function M:close() self.job:close() end

return M
