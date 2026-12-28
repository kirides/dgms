-- Appends to files of the save folder on a thread, so that no picture waits for the disk or a memory card, about 5 ms
-- on a PC. All in the order of the calls. Where there are no threads, as in a browser, it is written at once.
--   Writer.append({ path, bytes, path, bytes, ... }, done)   the next of a call only when the one before went well
--     done(fine, why): called on the main thread, by one of the following
--   Writer.update()   once for each frame
--   Writer.wait()     until all is written
--   Writer.stop()     the same, and the thread ends
-- A thread that does not answer for PATIENCE seconds is given up, and all else is written at once: the game must not stand still for ever.
-- On the Vita it is off (Writer.on): suspected of the freeze at "Play" on the console, see docs/vita.md.
-- While something may still be written to a file, it must not be opened, changed or removed elsewhere: wait first.
local Writer = { on = love == nil or love._os ~= "Vita" }
local PATIENCE = 5
local WORK = [[
require("love.filesystem")
local todo, over = ...
while true do
  local list = todo:demand()
  if not list then return end
  local fine, why = true, nil
  for i = 1, #list, 2 do
    local ok, a, b = pcall(love.filesystem.append, list[i], list[i + 1])
    if not (ok and a) then
      fine, why = false, tostring(ok and b or a)
      break
    end
  end
  over:push({ fine, why })
end
]]
local thread, todo, over -- thread: false where it cannot be had
local calls, first, last = {}, 1, 0 -- done of what is not over yet, or false

local function begin()
  if not Writer.on then return false end
  if thread ~= nil then return thread end
  thread = false
  if love.thread and love._os ~= "Web" then
    local ok, made = pcall(function()
      local t = love.thread.newThread(WORK)
      todo, over = love.thread.newChannel(), love.thread.newChannel()
      return t:start(todo, over) ~= false and t
    end)
    thread = ok and made or false
  end
  return thread
end

local function finish(fine, why)
  local done = calls[first]
  calls[first], first = nil, first + 1 -- before done: that may wait for the others
  if done then done(fine, why) end
end

function Writer.append(list, done)
  if begin() then
    last = last + 1
    calls[last] = done or false
    todo:push(list)
    return
  end
  for i = 1, #list, 2 do
    local ok, a, b = pcall(love.filesystem.append, list[i], list[i + 1])
    if not (ok and a) then
      if done then done(false, tostring(ok and b or a)) end
      return
    end
  end
  if done then done(true) end
end

function Writer.update()
  while first <= last do
    local r = over:pop()
    if not r then return end
    finish(r[1], r[2])
  end
end

function Writer.wait()
  local since = love.timer and love.timer.getTime()
  while first <= last do
    local r = over:demand(0.1)
    if r then
      finish(r[1], r[2])
      since = love.timer and love.timer.getTime()
    elseif first <= last and since and love.timer.getTime() - since > PATIENCE then
      thread = false
      while first <= last do
        finish(false, "the thread does not answer")
      end
      Writer.stuck = true
    elseif first <= last and not thread:isRunning() and over:getCount() == 0 then
      thread = false -- from now on without it
      while first <= last do
        finish(false, "the thread has ended")
      end
    end
  end
end

-- For the end of the game: LÖVE should not have to end a thread that waits. A later append begins a new one.
function Writer.stop()
  Writer.wait()
  if thread then
    todo:push(false)
    thread:wait()
    thread = nil
  end
end

return Writer
