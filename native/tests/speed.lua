-- Put behind main.lua by native/tests/speed.py: how long each frame of the same game takes in LÖVE and in the native engine
local clock = SPEED_CLOCK -- the real one; tests/steady.lua sets its own in its place
local Scenes = require("src.core.scenes")
local times, now = {}, {}
local function scene()
  local top = Scenes.top()
  for name, module in pairs(package.loaded) do
    if type(name) == "string" and name:match("^src%.scenes%.") and getmetatable(top or {}) == module then return name:sub(12) end
  end
  return "?"
end
local function timed(t, key, name)
  local f = t[key]
  t[key] = function(...)
    local a = clock()
    f(...)
    now[name] = (now[name] or 0) + clock() - a
  end
end
local load = love.load
function love.load(...)
  load(...)
  love.window.setVSync(0)
  timed(love, "update", "update")
  timed(love, "draw", "draw")
  timed(love.graphics, "present", "present")
  local present, frame = love.graphics.present, 0
  function love.graphics.present()
    present()
    frame = frame + 1
    if frame > 60 then
      local s = scene()
      times[s] = times[s] or {}
      table.insert(times[s], { now.update or 0, now.draw or 0, now.present or 0 })
    end
    now = {}
  end
end
local function memory()
  if love.system.getOS() ~= "Windows" then return 0, 0 end
  local ffi = require("ffi")
  ffi.cdef([[typedef struct { uint32_t cb, faults; size_t peak, now, a, b, c, d, pages, peakPages, private; } SpeedMemory;
    int K32GetProcessMemoryInfo(void *process, SpeedMemory *m, uint32_t size); void *GetCurrentProcess();]])
  local m = ffi.new("SpeedMemory")
  ffi.C.K32GetProcessMemoryInfo(ffi.C.GetCurrentProcess(), m, ffi.sizeof(m))
  return tonumber(m.now) / 1048576, tonumber(m.private) / 1048576
end
local write = love.filesystem.write
function love.filesystem.write(name, ...)
  if name == "steady.txt" then
    collectgarbage()
    collectgarbage()
    local working, private = memory()
    local out = { ("memory %.1f %.1f %.1f %.1f"):format(collectgarbage("count") / 1024, engine and engine.stats().bytes / 1048576 or 0, working, private) }
    for s, all in pairs(times) do
      for i, t in ipairs(all) do
        out[#out + 1] = ("%s %.3f %.3f %.3f"):format(s, t[1] * 1000, t[2] * 1000, t[3] * 1000)
      end
    end
    write("speed.txt", table.concat(out, "\n"))
  end
  return write(name, ...)
end
