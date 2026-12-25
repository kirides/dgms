-- Work with many px that the engine does in C++ if it has the module dgms.pictures, as that of the PS Vita has
-- (tools/vita/pictures.cpp, which lists it). Elsewhere, and with an older engine, the Lua code beside each call does the
-- same: whoever changes one has to change the other, tests/test_native.lua compares them.
--   if Native.there then return Native.call("lz", s) end
-- In a task (Native.task) others go on while a call is worked on by another core.
local VERSION = 1
local ok, engine = pcall(require, "dgms.pictures")
local N = { engine = ok and type(engine) == "table" and engine.version == VERSION and engine or nil }
N.there = N.engine ~= nil
local tasks = setmetatable({}, { __mode = "k" }) -- the coroutines of N.task

function N.call(name, ...)
  local co = coroutine.running()
  if not (co and tasks[co]) then return N.engine.run(name, ...) end
  local job = N.engine.start(name, ...)
  if not job:done() then coroutine.yield(job) end
  return job:finish()
end

-- Whether an error in a task says that there was not enough memory: src/fill.lua tries that one again, so nobody should
-- take it for a broken file
function N.short(why)
  local co = coroutine.running()
  return co and tasks[co] and N.memory(why) or false
end
function N.memory(why) return type(why) == "string" and why:find("not enough memory", 1, true) ~= nil end

-- f as a task: :go() goes on with it as far as it can -> true when it is over, also by an error (.why). :close() gives it
-- up.
local Task = {}
Task.__index = Task
function N.task(f)
  local co = coroutine.create(f)
  tasks[co] = true
  return setmetatable({ co = co, f = f }, Task)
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
  end
  return false
end

function Task:close()
  if self.job then self.job:close() end
end

-- Waits until one of the tasks can go on, at most so many seconds
function N.wait(seconds) N.engine.wait(math.floor(seconds * 1000)) end

-- Bytes that the calls of all tasks need now
function N.held() return N.engine and N.engine.held() or 0 end

return N
