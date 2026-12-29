-- Work with many px that is done in C++ where the module dgms.pictures is there (src/cpp.lua; tools/vita/pictures.cpp
-- lists what it can do). Elsewhere the Lua code beside each call does the same: whoever changes one has to change the
-- other, tests/test_native.lua compares them.
--   if Native.there then return Native.call("lz", s) end
-- In a task (Native.task) others go on while a call is worked on by another core.
local VERSION = 1
local engine = require("src.cpp").find("dgms.pictures")
local N = { engine = type(engine) == "table" and engine.version == VERSION and engine or nil }
N.there = N.engine ~= nil
-- The coroutines of N.task -> their tasks. Both weak: a task holds its coroutine, so with weak keys alone none would ever go
local tasks = setmetatable({}, { __mode = "kv" })

-- To hand over what was made takes a while, too
local function handed(...)
  N.pause()
  return ...
end

function N.call(name, ...)
  local co = coroutine.running()
  if not (co and tasks[co]) then return N.engine.run(name, ...) end
  local job = N.engine.start(name, ...)
  if not job:done() then coroutine.yield(job) end
  return handed(job:finish())
end

-- Whether the C++ has this one: an app gets a new game first and its new engine at the next start
local known = {}
function N.knows(name)
  if not N.there then return false end
  if known[name] == nil then
    local ok, why = pcall(N.engine.run, name)
    known[name] = ok or not tostring(why):find("not known", 1, true)
  end
  return known[name]
end

-- Whether this runs in a task, and may take many frames
function N.apart()
  local co = coroutine.running()
  return co ~= nil and tasks[co] ~= nil
end

local PAUSE = { short = true, done = function() return true end, close = function() end }

-- In a task that is .gentle: the rest is for the next time it is told to go on. Elsewhere nothing happens.
function N.pause()
  local co = coroutine.running()
  if not (co and tasks[co] and tasks[co].gentle) then return end
  coroutine.yield(PAUSE)
end

-- Whether an error in a task says that there was not enough memory: src/fill.lua tries that one again, so nobody should
-- take it for a broken file
function N.short(why)
  local co = coroutine.running()
  return co and tasks[co] and N.memory(why) or false
end
function N.memory(why) return type(why) == "string" and why:find("not enough memory", 1, true) ~= nil end

-- f as a task: :go() goes on with it as far as it can -> true when it is over, also by an error (.why). :close() gives it
-- up. .gentle = true: it goes on by one piece at a time, for tasks beside a game that is being played
local Task = {}
Task.__index = Task
function N.task(f)
  local co = coroutine.create(f)
  local task = setmetatable({ co = co, f = f }, Task)
  tasks[co] = task
  return task
end

function Task:go()
  while not self.job or self.job:done() do
    local fine, job = coroutine.resume(self.co)
    if not fine then
      self.why = job
      return true
    end
    if coroutine.status(self.co) == "dead" then return true end
    self.job = job
    if self.gentle then return false end
  end
  return false
end

-- Whether it could go on at once: it has only paused
function Task:able() return self.job ~= nil and self.job.short == true end

function Task:close()
  if self.job then self.job:close() end
end

-- The threads begin when they are needed first, which takes a while (20 ms): better in a moment that is one of waiting anyway
local awake = false
function N.wake()
  if awake or not N.there then return end
  awake = true
  N.engine.wait(0)
end

-- Waits until one of the tasks can go on, at most so many seconds
function N.wait(seconds) N.engine.wait(math.floor(seconds * 1000)) end

-- Bytes that the calls of all tasks need now
function N.held() return N.engine and N.engine.held() or 0 end

return N
