-- How long the processor works on a picture, in the screens of tests/garbage.lua and at new places, for tests/speed.py. Begun by a line at
-- the end of main.lua: require("tests.speed")(path of the file it writes, options). options: frames, places, full, cores
-- Time is that of the thread, not of the clock, where the system tells it: waiting for the display does not count. Windows only
-- tells it in steps of 16 ms, so there it is the clock, without the time of present().
local ffi = require("ffi")
local OS = ffi.os
local clock = love.timer.getTime
local cpu = clock
if OS ~= "Windows" then
  ffi.cdef("typedef struct { long s, ns; } speed_time; int clock_gettime(int, speed_time *);")
  local t = ffi.new("speed_time[1]")
  cpu = function()
    ffi.C.clock_gettime(3, t) -- CLOCK_THREAD_CPUTIME_ID
    return tonumber(t[0].s) + tonumber(t[0].ns) / 1e9
  end
end
local CORE = "/sys/devices/system/cpu/cpu%d/cpufreq/"

local function number(path)
  local f = io.open(path)
  local n = f and f:read("*n")
  if f then f:close() end
  return n
end

-- Android: keeps this thread on the slowest or the fastest cores. Returns how many.
local function pin(which)
  require("src.cores").on = false -- the game would choose again
  local speeds, best = {}, nil
  for i = 0, 31 do
    local v = number(CORE:format(i) .. "cpuinfo_max_freq")
    speeds[i] = v
    if v and (not best or which == "slow" and v < best or which == "fast" and v > best) then best = v end
  end
  local mask, n = 0, 0
  for i, v in pairs(speeds) do
    if v == best then
      mask, n = mask + 2 ^ i, n + 1
    end
  end
  ffi.cdef("int sched_setaffinity(int, size_t, const uint64_t *);")
  local done = n > 0 and ffi.C.sched_setaffinity(0, 8, ffi.new("uint64_t[1]", mask)) == 0
  assert(done, "the system does not let us choose the cores")
  return n
end

-- How long each core has run at which speed
local function speeds()
  local all = {}
  for i = 0, 31 do
    local f = io.open(CORE:format(i) .. "stats/time_in_state")
    if f then
      local list = {}
      for khz, time in f:read("*a"):gmatch("(%d+) (%d+)") do
        list[#list + 1] = { tonumber(khz), tonumber(time) }
      end
      f:close()
      all[i] = list
    end
  end
  return all
end

-- The mean speed of the core this thread is on. 0: not told
local function mhz(before, after)
  if OS ~= "Linux" then return 0 end
  pcall(ffi.cdef, "int sched_getcpu(void);")
  local ok, core = pcall(function() return ffi.C.sched_getcpu() end)
  local a, b = ok and before[core], ok and after[core]
  if not (a and b) then return 0 end
  local sum, time = 0, 0
  for i, v in ipairs(b) do
    local d = v[2] - (a[i] and a[i][2] or 0)
    sum, time = sum + d * v[1], time + d
  end
  return time > 0 and sum / time / 1000 or 0
end

return function(path, o)
  local DT = 1 / 60
  local function note(...)
    local f = assert(io.open(path, "a"))
    f:write(table.concat({ ... }, "\t"), "\n")
    f:close()
  end

  local rows -- of the pictures: { ms of work, ms all in all, KB of garbage, draw calls }
  local function frame()
    love.event.pump()
    for name in love.event.poll() do
      if name == "quit" then error("somebody has ended it") end
    end
    love.timer.step()
    local t, c, kb = clock(), cpu(), collectgarbage("count")
    love.update(DT)
    if love.graphics.isActive() then
      love.graphics.origin()
      love.graphics.clear(love.graphics.getBackgroundColor())
      love.draw()
    end
    local worked = cpu() - c
    local calls = rows and love.graphics.getStats().drawcalls
    c = cpu()
    love.graphics.present()
    if OS ~= "Windows" then worked = worked + cpu() - c end
    if rows then
      local waste = math.max(0, collectgarbage("count") - kb)
      rows[#rows + 1] = { worked * 1000, (clock() - t) * 1000, waste, calls }
    end
  end

  local function column(i)
    local list = {}
    for k, r in ipairs(rows) do
      list[k] = r[i]
    end
    table.sort(list)
    return list
  end
  local function tell(name, before, time)
    local work, whole, sum, n = column(1), column(2), 0, #rows
    for _, r in ipairs(rows) do
      sum = sum + r[3]
    end
    local middle = math.floor(n / 2) + 1
    note(
      "scene",
      name,
      work[middle],
      work[math.ceil(n * 0.95)],
      work[n],
      whole[n],
      n / time,
      sum / n,
      column(4)[middle],
      mhz(before, speeds())
    )
    rows = nil
  end

  local function measure(name)
    for _ = 1, 60 do
      frame()
    end
    collectgarbage()
    collectgarbage()
    local before, start = speeds(), clock()
    rows = {}
    for _ = 1, o.frames do
      frame()
    end
    tell(name, before, clock() - start)
  end

  -- New places, one after the other: what counts is the slowest picture of each
  local function places()
    local App, Scenes = require("src.app"), require("src.core.scenes")
    local Field, maps, map = require("src.scenes.field"), App.content.maps, Scenes.top()
    local all, seen = {}, {}
    for i = 0, maps.count - 1 do
      local d = maps.info(i)
      if d and d.picture and not seen[d.picture] and i ~= App.state.map then
        local first
        for k in pairs(d.triggers or {}) do
          if (not first or k < first) and maps.arrival(i, k) then first = k end
        end
        if first then
          seen[d.picture] = true
          all[#all + 1] = { i, first }
        end
      end
    end
    local step, wish = Field.step, nil
    function Field.step(self)
      if not wish then return step(self) end
      local to = wish
      wish = nil
      self:arrive(to[1], to[2])
      return true
    end
    local worst, before, start, count = {}, speeds(), clock(), math.min(o.places, #all)
    for k = 0, count - 1 do
      Scenes.stack = { map }
      map.events.busy = false
      wish = all[math.floor(k * #all / count) + 1]
      rows = {}
      for _ = 1, 45 do
        frame()
      end
      table.sort(rows, function(a, b) return a[1] > b[1] end)
      worst[#worst + 1] = rows[1]
    end
    rows = worst
    Field.step = step
    if count > 0 then tell("new places, slowest", before, (clock() - start) / 45) end
  end

  local function run()
    local Settings = require("src.settings")
    love.load(love.arg.parseGameArguments(arg))
    love.audio.setVolume(0)
    if OS == "Windows" or o.full then
      love.window.setVSync(0)
      Settings.fps = 0
    end
    if o.cores then note("about", ("on the %d %s cores"):format(pin(o.cores), o.cores)) end
    local _, _, _, chip = love.graphics.getRendererInfo()
    note("about", ("%s, %dx%d, %s"):format(jit.arch, love.graphics.getWidth(), love.graphics.getHeight(), chip))
    local function there(name) return require(name).there and "yes" or "no" end
    note("about", ("C++ for pictures: %s, for drawing: %s"):format(there("src.native"), there("src.core.cdraw")))
    for _ = 1, 60 do
      frame()
    end
    local App, Scenes = require("src.app"), require("src.core.scenes")
    local maps = App.content and App.content.maps
    if o.places > 0 and maps and maps.info and Scenes.top().events then places() end
    if o.frames > 0 then require("tests.garbage").tour(frame, measure) end
  end

  function love.run()
    love.audio.setVolume(0)
    if love.system.getOS() ~= "Android" then -- there the game does it, see src/compiler.lua
      jit.off()
      jit.flush()
    end
    return function()
      local ok, why = xpcall(run, debug.traceback)
      if not ok then note("error", (tostring(why):gsub("%s*\n%s*", " | "))) end
      note("done")
      return 0
    end
  end
end
