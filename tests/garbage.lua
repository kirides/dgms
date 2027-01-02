-- Which lines make garbage for Lua? Shows some screens for a while, and notes for each how much memory a picture takes
-- anew and which lines take it, for tests/garbage.py. Runs inside the game, begun by tests/fuzz.lua (option garbage=1).
-- Without the JIT compiler, which would leave out some of it: like this it is as on a phone, on the Vita and in the browser.
local Scenes = require("src.core.scenes")
local App = require("src.app")
local M = { WARM = 40, FRAMES = 60, LINES = 30 }
local DT = 1 / 60

local function frame()
  love.update(DT)
  love.graphics.origin()
  love.graphics.clear()
  love.draw()
  love.graphics.present()
end

-- Bytes by line, during n frames. What a C function takes (string.format, ipairs) counts for the line that calls it.
local function lines(n)
  local taken, count, getinfo, names = {}, collectgarbage, debug.getinfo, {}
  local last, before = nil, 0
  local function hook(event)
    local now = count("count")
    if last and now > before then taken[last] = (taken[last] or 0) + now - before end
    local info = getinfo(event == "return" and 3 or 2, "Sl")
    if info and info.currentline > 0 then
      local file = names[info.short_src]
      if not file then
        file = {}
        names[info.short_src] = file
      end
      local line = file[info.currentline]
      if not line then
        line = info.short_src:match("[%w_]+/[%w_]+%.lua$") or info.short_src
        line = line .. ":" .. info.currentline
        file[info.currentline] = line
      end
      last = line
    end
    before = count("count")
  end
  debug.sethook(hook, "lr")
  for _ = 1, n do
    frame()
  end
  debug.sethook()
  local list = {}
  for line, kb in pairs(taken) do
    if not line:match("garbage%.lua") then list[#list + 1] = { line, kb * 1024 / n } end
  end
  table.sort(list, function(a, b) return a[2] > b[2] end)
  return list
end

-- Calls of LÖVE and other C code during a picture, by name and by the line that calls. The library of Lua itself does not
-- count: that costs little.
local own = {}
for _, name in ipairs({ "string", "table", "math", "debug", "os", "io", "coroutine", "package", "bit", "ffi", "utf8" }) do
  for _, f in pairs(package.loaded[name] or _G[name] or {}) do
    own[f] = true
  end
end
for _, f in pairs(_G) do
  own[f] = true
end

local function calls()
  local names, places, all, getinfo = {}, {}, 0, debug.getinfo
  debug.sethook(function()
    local f = getinfo(2, "Sf")
    if f.what ~= "C" or own[f.func] then return end
    local name, from = getinfo(2, "n").name or "?", getinfo(3, "Sl")
    if name == "(for generator)" then return end -- next, by another way
    local place = ("%s %s:%d"):format(name, from and from.short_src or "?", from and from.currentline or 0)
    all, names[name], places[place] = all + 1, (names[name] or 0) + 1, (places[place] or 0) + 1
  end, "c")
  love.update(DT)
  love.graphics.origin()
  love.graphics.clear()
  love.draw()
  debug.sethook()
  local stats = love.graphics.getStats()
  love.graphics.present()
  return all, names, places, stats
end

local function sorted(counts)
  local list = {}
  for name, n in pairs(counts) do
    list[#list + 1] = { name, n }
  end
  table.sort(list, function(a, b) return a[2] > b[2] or a[2] == b[2] and a[1] < b[1] end)
  return list
end

-- Goes through the screens and calls measure(name) in each, also for tests/speed.lua. frame() shows one picture.
function M.tour(frame, measure)
  local function press(...)
    for _, a in ipairs({ ... }) do
      Scenes.top():pressed(a)
      frame()
    end
  end
  local function field() return Scenes.top().events and Scenes.top() end
  local function home()
    while not field() do
      Scenes.pop()
    end
  end

  for _ = 1, 60 do
    frame()
  end
  if not App.content or not field() then
    measure("launcher")
    return
  end
  measure("map, standing")
  local Input, map = require("src.core.input"), field()
  local move, steps = Input.move, 0
  function Input.move() -- there and back, never into a fight
    steps = steps + 1
    return steps % 40 < 20 and 1 or -1, 0
  end
  map.encounter = function() end
  measure("map, walking")
  Input.move, map.encounter = move, nil
  field():menu()
  frame()
  for tab = 0, 7 do
    Scenes.top():show(tab)
    measure("menu, page " .. tab)
  end
  home()
  local ids = {}
  for id, sp in pairs(App.content.species) do
    if type(id) == "number" and sp.base then ids[#ids + 1] = id end
  end
  table.sort(ids)
  local members = { ids[1], ids[2], ids[3] }
  Scenes.push(
    require("src.scenes.battle").new({ slots = { { rate = 1, members = members } } }, nil, nil, map:battlefield())
  )
  measure("battle, begins")
  for _ = 1, 200 do
    frame()
  end
  measure("battle, choosing")
  press("primary", "primary", "primary")
  measure("battle, further")
  local fight = Scenes.top()
  for _ = 1, 400 do
    if fight.phase == "target" or fight.phase == "command" then break end
    frame()
  end
  if fight.phase == "command" then
    fight.targets = {}
    press("primary") -- its first skill
    if fight.phase ~= "target" then press("primary") end
  end
  measure("battle, " .. tostring(fight.phase))
end

-- note(line): writes a line
function M.run(note, finish)
  if jit then jit.off() end
  if jit then jit.flush() end
  local function measure(name)
    for _ = 1, M.WARM do
      frame()
    end
    collectgarbage()
    collectgarbage()
    collectgarbage("stop")
    local before = collectgarbage("count")
    local start = os.clock()
    for _ = 1, M.FRAMES do
      frame()
    end
    local ms = (os.clock() - start) * 1000 / M.FRAMES
    local all = (collectgarbage("count") - before) / M.FRAMES
    collectgarbage()
    local lua = collectgarbage("count") / 1024
    local n, names, places, stats = calls()
    note(
      ("garbage %-20s %6.1f KB, %5d calls, %3d draw calls, %2d canvases, %2d shaders, %5.1f MB textures, %5.1f MB Lua, %5.2f ms"):format(
        name,
        all,
        n,
        stats.drawcalls,
        stats.canvasswitches,
        stats.shaderswitches,
        stats.texturememory / 2 ^ 20,
        lua,
        ms
      )
    )
    for kind, counts in pairs({ calls = names, from = places }) do
      for i, c in ipairs(sorted(counts)) do
        if i > M.LINES then break end
        note(("garbage   %s %5d  %s"):format(kind, c[2], c[1]))
      end
    end
    for i, l in ipairs(lines(M.FRAMES)) do
      if i > M.LINES then break end
      note(("garbage   %7d  %s"):format(l[2], l[1]))
    end
    collectgarbage("restart")
  end
  M.tour(frame, measure)
  note("done 0 MB")
  return finish
end

return M
