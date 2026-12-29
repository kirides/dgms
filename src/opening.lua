-- The game the launcher has open, for the page of its saves and for "Play": it is read only once for both. Reading a game takes a PS Vita more
-- than a second, so there it is done a little in each frame, and begins before the player has chosen a page.
--   Opening.begin(game)   Opening.step(seconds)   Opening.ready(game) -> content or nil
--   Opening.take(game) -> its content, which then belongs to the caller; raises an error when it can't be opened
--   Opening.drop()   before the ROM in the library, or what is made of it, changes
local Log = require("src.log")
local Library = require("src.library")
local Slice = require("src.slice")
local O = { sliced = love ~= nil and love._os == "Vita" }
local job -- { game, co, content or why, over, files = open ones }

local function go(j, seconds)
  local compiles = O.sliced and jit and jit.status() -- as in src/library.lua: it would compile what runs only once
  if compiles then jit.off() end
  local ok, why = Slice.run(j.co, seconds)
  if compiles then jit.on() end
  if not ok then j.why = why end
  j.over = not ok or coroutine.status(j.co) == "dead"
  if j.over then
    j.co, j.files = nil, nil
  end
end

function O.drop()
  local j = job
  job = nil
  if not j then return end
  if j.content then
    if j.content.close then j.content.close() end
  elseif j.files then -- half done
    for _, f in ipairs(j.files) do
      pcall(f.close, f)
    end
  end
end

function O.begin(game)
  if job and job.game == game then return end
  O.drop()
  local j = { game = game, files = {} }
  j.co = coroutine.create(function() j.content = Library.open(game, j.files) end)
  job = j
end

function O.step(seconds)
  if not job or job.over then return end
  go(job, seconds)
  if job.why then Log.warn("library", "%s", tostring(job.why)) end
end

function O.ready(game) return job and job.game == game and job.content or nil end

-- Does it hold or read any game?
function O.busy() return job ~= nil end

-- Has it read all that it was told to?
function O.idle() return not job or job.over end

function O.take(game)
  if job and job.why then O.drop() end -- perhaps it goes now
  O.begin(game)
  while not job.over do
    go(job, math.huge)
  end
  local j = job
  job = nil
  if j.why then error(j.why, 0) end
  return j.content
end

return O
