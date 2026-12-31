-- Put behind main.lua by native/tests/screens.py: opens the screens one after the other with a full team and full farms, and says how long
-- a frame of each takes, how often it reads the state, and which lines do that
local clock = SPEED_CLOCK
local Scenes, App, Input = require("src.core.scenes"), require("src.app"), require("src.core.input")
local FRAME, WARM, TIMED = 1 / 60, 200, 400
local out, now = {}, 0
local function say(...) out[#out + 1] = (...):format(select(2, ...)) end

love.timer.getTime = function() return now end
love.timer.getDelta = function() return FRAME end

local function frame()
  love.event.pump()
  now = now + FRAME
  local a = clock()
  love.update(FRAME)
  local b = clock()
  love.graphics.origin()
  love.graphics.clear(love.graphics.getBackgroundColor())
  love.draw()
  local c = clock()
  love.graphics.present()
  return b - a, c - b, clock() - c
end

local function fill()
  local St, Farm = require("src.state"), require("src.farm")
  local st, content = App.state, App.content
  local ids = {}
  for id in pairs(content.species) do
    if type(id) == "number" then ids[#ids + 1] = id end
  end
  table.sort(ids)
  local at = 0
  if #st.farms == 0 then Farm.add(st, content, next(content.farm.types)) end -- Dawn and Dusk begin without an island
  for i = 1, #st.farms do
    local digimon, goods = Farm.room(st, content, i)
    for _ = 1, digimon do
      at = at % #ids + 1
      local m = St.newMon(content, ids[at], 10)
      m.farm = i
      st.farm[#st.farm + 1] = m
    end
    local kinds = {}
    for kind in pairs(content.farm.goods or {}) do
      if type(kind) == "number" then kinds[#kinds + 1] = kind end
    end
    table.sort(kinds)
    for k = 1, math.min(goods, #kinds) do
      local g = Farm.gain(st, content, kinds[k])
      if g then Farm.put(st, content, g, i) end
    end
  end
  say("farm %d digimon, %d goods, %d farms", #st.farm, #(st.goods or {}), #st.farms)
end

-- Which lines read the state, a frame. Only where it is in C++
local function lines(n)
  if not engine or engine.stats().views == 0 then return {} end
  local meta = debug.getmetatable(App.state)
  local kept, by = {}, {}
  for _, name in ipairs({ "__index", "__len", "__ipairs", "__pairs" }) do
    local f = meta[name]
    if f then
      kept[name] = f
      meta[name] = function(...)
        local i = debug.getinfo(2, "Sl")
        if i then
          local k = i.short_src .. ":" .. i.currentline .. " " .. name
          by[k] = (by[k] or 0) + 1
        end
        return f(...)
      end
    end
  end
  for _ = 1, n do
    frame()
  end
  for name, f in pairs(kept) do
    meta[name] = f
  end
  local list = {}
  for k, c in pairs(by) do
    list[#list + 1] = { k, c / n }
  end
  table.sort(list, function(a, b) return a[2] > b[2] end)
  return list
end

local function measure(name)
  jit.flush() -- each screen as if it was the only one
  for _ = 1, WARM do
    frame()
  end
  collectgarbage()
  collectgarbage()
  local all, reads = {}, engine and engine.stats().reads or 0
  local memory = collectgarbage("count")
  collectgarbage("stop")
  for i = 1, TIMED do
    all[i] = { frame() }
  end
  memory = (collectgarbage("count") - memory) / TIMED
  collectgarbage("restart")
  reads = ((engine and engine.stats().reads or 0) - reads) / TIMED
  local middle = {}
  for k = 1, 3 do
    table.sort(all, function(a, b) return a[k] < b[k] end)
    middle[k] = all[math.ceil(TIMED / 2)][k] * 1000
  end
  say("screen %s %.3f %.3f %.3f %d %.1f", name, middle[1], middle[2], middle[3], reads, memory)
  for i, l in ipairs(lines(30)) do
    if i > 14 then break end
    say("line %s %.0f %s", name, l[2], l[1])
  end
end

function love.run()
  love.load(love.arg.parseGameArguments(arg))
  love.window.setVSync(0)
  return function()
    for _ = 1, 400 do
      frame()
    end
    local ok, why = xpcall(function()
      fill()
      measure("field")
      Scenes.push(require("src.scenes.farm").new(1))
      measure("farm")
      love.graphics.captureScreenshot("farm.png")
      frame()
      Scenes.pop()
      for tab = 0, 7 do
        Scenes.push(require("src.scenes.menu").new("Here", Scenes.top()))
        local menu = Scenes.top()
        menu.tab = tab
        if tab > 0 and menu.refresh then menu:refresh() end
        measure("menu" .. tab)
        while #Scenes.stack > 1 do
          Scenes.pop()
        end
      end
    end, debug.traceback)
    if not ok then say("error %s", (tostring(why):gsub("\n", " | "))) end
    love.filesystem.write("screens.txt", table.concat(out, "\n"))
    return 0
  end
end
