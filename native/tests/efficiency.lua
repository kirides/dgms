-- Put behind main.lua (native/tests/speed.py does that, or by hand for a phone): what a long session costs. The same player fights and walks at
-- normal speed and at 20 times as fast. Says for each kind of scene the ms of a frame, what is drawn, garbage, saves, and memory; in efficiency.txt.
-- The environment, or efficiency.opt in the save folder, can say EFFICIENCY="frames=1500,jit=off": how long it plays, and without the compiler, as on Android.
-- "opt=maxtrace=4000;maxmcode=4096" (last) are options for the compiler. "walk=1" only walks around at 20x where the game begins, without battles; "walk=px" asks for each px of a wall as before, to compare.
-- "pictures=30" are half as many of twice the length, as with the setting "fastPictures". "only=20" plays one session at that speed. "vsync=1" shows 60 pictures a second instead of as many as there can be: what a phone does while
-- somebody plays; it lowers its clocks when there is less to do, so count the cycles of the processor from outside then (simpleperf stat).
-- With "long=100000" it goes on for so many more frames at 20x and says now and then what the memory does.
-- "play=1" measures nothing, "restart=1" tries whether the program can begin anew.
-- With "traces=1" it counts what the compiler of LuaJIT does.
-- With "profile=1" also which functions take most of the time, by themselves and with all they call.
local clock, cpu = SPEED_CLOCK, os.clock
local Scenes, App, Input, Speed = require("src.core.scenes"), require("src.app"), require("src.core.input"), require("src.speed")
local options = os.getenv("EFFICIENCY") or love.filesystem.read("efficiency.opt") or ""
if options:match("play=1") then return end -- the game as it is
if options:match("restart=1") then -- begins anew once and says so
  function love.run()
    local again = love.filesystem.getInfo("began")
    love.filesystem.write(again and "efficiency.txt" or "began", again and "began anew\n" or "")
    if again then love.filesystem.remove("began") end
    return function() return again and 0 or "restart" end
  end
  return
end
local FRAME = 1 / (options:match("pictures=30") and 30 or 60)
local sleep, due = love.timer.sleep, 0
local FRAMES = tonumber(options:match("frames=(%d+)")) or 1500
local out, now = {}, 0
local function say(...) out[#out + 1] = (...):format(select(2, ...)) end

love.timer.getTime = function() return now end
love.timer.getDelta = function() return FRAME end

local seed = 7
local function roll()
  seed = seed * 16807 % 2147483647
  return seed / 2147483647
end
local KEYS = { "primary", "primary", "primary", "primary", "down", "up", "left", "right", "secondary" }
local WAYS, way = { "up", "down", "left", "right" }, nil
local function play(i) -- presses buttons, and walks somewhere else now and then
  if i % 8 == 0 then Input.emit(KEYS[math.floor(roll() * #KEYS) + 1]) end
  if i % 24 == 0 then
    if way then Input.keyreleased(way) end
    way = WAYS[math.floor(roll() * 4) + 1]
    Input.keypressed(way)
  end
end

local written, files, spent = 0, 0, 0 -- of the session
local write = love.filesystem.write
function love.filesystem.write(name, data, ...)
  local a = clock()
  local r = { write(name, data, ...) }
  spent, files, written = spent + clock() - a, files + 1, written + (type(data) == "string" and #data or data:getSize())
  return unpack(r)
end

local function scene()
  local top = Scenes.top()
  for name, module in pairs(package.loaded) do
    if type(name) == "string" and name:match("^src%.scenes%.") and getmetatable(top or {}) == module then return name:sub(12) end
  end
  return "?"
end

local function frame()
  love.event.pump()
  for name, x, y in love.event.poll() do -- Android makes the window larger at first
    if name == "resize" and love.resize then love.resize(x, y) end
  end
  now = now + FRAME
  local a = clock()
  love.update(FRAME)
  local b = clock()
  love.graphics.origin()
  love.graphics.clear(love.graphics.getBackgroundColor())
  love.draw()
  local c = clock()
  local s = love.graphics.getStats()
  love.graphics.present()
  if FRAME > 1 / 50 and options:match("vsync=1") then -- as src/pace.lua does it
    if due - clock() > 0 then sleep(due - clock()) end
    due = math.max(due, clock() - FRAME) + FRAME
  end
  return b - a, c - b, clock() - c, s
end

local function profile()
  local P = require("jit.profile")
  local own, deep, n = {}, {}, 0
  P.start("fi1", function(thread, samples)
    n = n + samples
    local seen = {}
    for i, line in ipairs({ unpack((function()
      local l = {}
      for s in P.dumpstack(thread, "pF|", 40):gmatch("[^|]+") do l[#l + 1] = s end
      return l
    end)()) }) do
      if i == 1 then own[line] = (own[line] or 0) + samples end
      if not seen[line] then deep[line] = (deep[line] or 0) + samples end
      seen[line] = true
    end
  end)
  return function()
    P.stop()
    for name, by in pairs({ own = own, ["with calls"] = deep }) do
      local list = {}
      for k, v in pairs(by) do list[#list + 1] = { k, v } end
      table.sort(list, function(a, b) return a[2] > b[2] end)
      say("  %s, %d samples", name, n)
      for i = 1, math.min(name == "own" and 25 or 50, #list) do say("    %5.1f %% %s", list[i][2] * 100 / n, list[i][1]) end
    end
  end
end

-- What the compiler of LuaJIT does: how many pieces it starts, finishes, gives up and throws away, and why
local function watch()
  local n, why = {}, {}
  local ok, util = pcall(require, "jit.vmdef")
  local function note(what, _, func, pc, code, reason)
    n[what] = (n[what] or 0) + 1
    if what == "abort" then
      local text = ok and util.traceerr[code] or tostring(code)
      if type(reason) ~= "table" and reason then text = text .. " " .. tostring(reason) end
      why[text] = (why[text] or 0) + 1
    end
  end
  jit.attach(note, "trace")
  return function()
    jit.attach(note)
    say("  compiler: %d started, %d finished, %d given up, %d times all thrown away", n.start or 0, n.stop or 0, n.abort or 0, n.flush or 0)
    local list = {}
    for k, v in pairs(why) do list[#list + 1] = { v, k } end
    table.sort(list, function(x, y) return x[1] > y[1] end)
    for i = 1, math.min(8, #list) do say("    %d %s", list[i][1], list[i][2]) end
  end
end

local function session(speed)
  local seen = options:match("traces=1") and watch()
  local stop = options:match("profile=1") and profile()
  love.math.setRandomSeed(speed) -- the same fights everywhere
  math.randomseed(speed)
  seed = speed + 6
  Speed.now = speed
  local by, count = {}, 0
  local began, used = clock(), cpu()
  local saves, bytes, time = files, written, spent
  local worst, slow = {}, {}
  for i = 1, FRAMES do
    play(i)
    local name = scene()
    local u, d, p, s = frame()
    local t = by[name] or { n = 0, u = 0, d = 0, p = 0, draws = 0, passes = 0, programs = 0, all = {} }
    by[name] = t
    t.n, t.u, t.d, t.p = t.n + 1, t.u + u, t.d + d, t.p + p
    t.draws, t.passes, t.programs = t.draws + s.drawcalls, t.passes + (s.canvasswitches or 0), t.programs + (s.shaderswitches or 0)
    t.all[#t.all + 1] = u + d + p
    worst[#worst + 1] = u + d + p
    slow[#slow + 1] = { u + d + p, ("%s %d: %.1f + %.1f"):format(name, i, u * 1000, d * 1000) }
    count = count + 1
  end
  if stop then stop() end
  if seen then seen() end
  say("session %dx: %.3f ms wall, %.3f ms processor a frame; %d writes, %.0f KB, %.1f ms in them", speed, (clock() - began) * 1000 / count, (cpu() - used) * 1000 / count, files - saves, (written - bytes) / 1024, (spent - time) * 1000)
  table.sort(worst)
  say("  middle %.3f, 99 of 100 %.2f, longest %.1f ms", worst[math.ceil(count / 2)] * 1000, worst[math.floor(count * 0.99)] * 1000, worst[count] * 1000)
  table.sort(slow, function(a, b) return a[1] > b[1] end)
  say("  slowest: %s | %s | %s | %s", slow[1][2], slow[2][2], slow[3][2], slow[4][2])
  for name, t in pairs(by) do
    if t.n >= 20 then
      table.sort(t.all)
      say("  %-8s %5d frames  %.3f / %.3f / %.3f  middle %.3f  %.0f draws, %.1f passes, %.0f programs", name, t.n, t.u * 1000 / t.n, t.d * 1000 / t.n, t.p * 1000 / t.n, t.all[math.ceil(t.n / 2)] * 1000, t.draws / t.n, t.passes / t.n, t.programs / t.n)
    end
  end
end

-- ms for the rules of a frame while somebody walks around at 20x
local function walk()
  Speed.now = 20
  local calm = 0
  for i = 1, 1500 do -- what is said at first
    local e = Scenes.top().events
    calm = e and not e.busy and calm + 1 or 0
    if calm > 30 then break end
    if i % 4 == 0 then Input.emit("primary") end
    App.state.dayTime = 0
    frame()
  end
  local all, moved, busy = {}, 0, 0
  for i = 1, FRAMES do
    if i % 2 == 1 then
      if way then Input.keyreleased(way) end
      way = WAYS[math.floor(roll() * 4) + 1]
      Input.keypressed(way)
    end
    local f = Scenes.top()
    f.counter, App.state.dayTime = 0, 0 -- no battle, no report of a day
    if f.events and f.events.busy then
      busy = busy + 1
      if i % 4 == 0 then Input.emit("secondary") end
    end
    local p = f.p
    local x, y = p and p.x, p and p.y
    all[i] = frame() * 1000
    if p and (p.x ~= x or p.y ~= y) then moved = moved + 1 end
  end
  local sum = 0
  for _, t in ipairs(all) do sum = sum + t end
  table.sort(all)
  say("walk: %.3f ms for the rules of a frame, middle %.3f, 99 of 100 %.2f, longest %.1f; moved in %d of %d, %d busy, in %s, at the end at %s, %s", sum / FRAMES, all[math.ceil(FRAMES / 2)], all[math.floor(FRAMES * 0.99)], all[FRAMES], moved, FRAMES, busy, scene(), tostring(Scenes.top().p and Scenes.top().p.x), tostring(Scenes.top().p and Scenes.top().p.y))
end

function love.run()
  if options:match("walk=px") then require("src.walk").whole = setmetatable({}, { __newindex = function() end }) end
  local a = clock()
  love.load(love.arg.parseGameArguments(arg))
  love.window.setVSync(options:match("vsync=1") and 1 or 0)
  if options:match("jit=off") then jit.off() end
  if options:match("opt=(%S+)") then require("jit.opt").start(unpack((function(l) for o in options:match("opt=(%S+)"):gmatch("[^;]+") do l[#l + 1] = o end return l end)({}))) end
  local loaded = clock() - a
  return function()
    local ok, why = xpcall(function()
      for _ = 1, 60 do frame() end
      say("start %.2f s to the first pictures, %.2f of them loading", clock() - a, loaded)
      if options:match("walk=") then return walk() end
      if options:match("only=(%d+)") then return session(tonumber(options:match("only=(%d+)"))) end
      session(1)
      session(20)
      session(1)
      local long = tonumber(options:match("long=(%d+)"))
      for i = 1, long or 0 do
        if i == 1 then Speed.now = 20 end
        play(i)
        frame()
        if i % math.floor(long / 10) == 0 then
          collectgarbage()
          collectgarbage()
          local s, e = love.graphics.getStats(), engine and engine.stats() or {}
          local rss = ""
          for line in (io.open("/proc/self/status", "r") or { lines = function() return function() end end }):lines() do rss = line:match("^VmRSS:%s*(%d+)") or rss end
          say("after %d frames in %s: Lua %.2f MB, C++ %.2f MB, %d objects, %d views, pictures %.1f MB (%d), %d writes, %.0f KB, %.0f s, program %s KB", i, scene(), collectgarbage("count") / 1024, (e.bytes or 0) / 1048576, e.objects or 0, e.views or 0, s.texturememory / 1048576, s.images or s.textures or 0, files, written / 1024, clock() - a, rss)
        end
      end
      collectgarbage()
      collectgarbage()
      local s = love.graphics.getStats()
      say("memory: Lua %.1f MB, state in C++ %.1f MB, pictures %.1f MB (%d), sounds and others not counted", collectgarbage("count") / 1024, engine and engine.stats().bytes / 1048576 or 0, s.texturememory / 1048576, s.images or s.textures or 0)
      for line in (io.open("/proc/self/status", "r") or { lines = function() return function() end end }):lines() do
        if line:match("^VmHWM") or line:match("^VmRSS") then say("  %s", line) end
      end
    end, debug.traceback)
    if not ok then say("error %s", tostring(why)) end
    write("efficiency.txt", table.concat(out, "\n") .. "\n")
    return 0
  end
end
