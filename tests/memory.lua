-- Does the memory grow? Does the same thing many times and notes what is in use now and then, for tests/memory.py:
-- the same place, fight, menu page and game again and again, which must not grow; then every place and every fighter
-- once, which shows how much the caches keep; then every page of the menu and fights in every theme. Runs inside the game, begun by tests/fuzz.lua (option tour=1).
local Scenes = require("src.core.scenes")
local App = require("src.app")
local M = {}

local function resident() -- MB of the whole program; only Linux tells
  local ok, pages = pcall(function()
    local h = assert(io.open("/proc/self/statm"))
    local line = h:read("*l")
    h:close()
    return tonumber(line:match("^%d+ (%d+)"))
  end)
  return ok and pages * 4096 / 2 ^ 20 or 0
end

-- Every texture with the line that made it: which part of the game holds how many MB. Letters are not in it.
local made = setmetatable({}, { __mode = "k" })
local function watch()
  for _, name in ipairs({ "newImage", "newCanvas" }) do
    local make = love.graphics[name]
    love.graphics[name] = function(...)
      local image, by = make(...), debug.getinfo(2, "Sl")
      made[image] = by.short_src:match("[%w_]+/[%w_]+%.lua") .. ":" .. by.currentline
      return image
    end
  end
end
local BYTES = { r8 = 1, rgb5a1 = 2, DXT1 = 0.5 } -- for a px, 4 otherwise
local function holders()
  local sums, list = {}, {}
  for image, by in pairs(made) do
    local ok, w, h = pcall(image.getDimensions, image) -- not one that was released
    if ok then sums[by] = (sums[by] or 0) + w * h * (BYTES[image:getFormat()] or 4) / 2 ^ 20 end
  end
  for by, n in pairs(sums) do
    if n >= 0.5 then list[#list + 1] = { by, n } end
  end
  table.sort(list, function(a, b) return a[2] > b[2] end)
  for i, l in ipairs(list) do
    list[i] = ("%s %.1f"):format(l[1], l[2])
  end
  return table.concat(list, ", ")
end

-- part: 1 the same again and again, 2 everything once and the game itself, 3 the UI in every theme. note(...): writes a line; idle(): the scene of the map when nothing covers it
function M.run(part, note, finish)
  local peak, dt = 0, 1 / 20
  local function frames(n)
    for i = 1, n do
      love.update(dt)
      if i % 2 == 0 then
        love.graphics.origin()
        love.graphics.clear()
        love.draw()
        love.graphics.present()
        peak = math.max(peak, love.graphics.getStats().texturememory / 2 ^ 20)
      end
    end
  end
  local function tell(what, n)
    local before = collectgarbage("count") / 1024
    collectgarbage()
    collectgarbage()
    local s = love.graphics.getStats()
    note(
      ("memory %-9s %4d  lua %5.1f (%5.1f)  textures %5.1f (%5.1f)  images %4d  canvases %3d  all %4.0f"):format(
        what,
        n,
        collectgarbage("count") / 1024,
        before,
        s.texturememory / 2 ^ 20,
        peak,
        s.images,
        s.canvases,
        resident()
      )
    )
    if part == 3 then note("memory   " .. holders()) end
    peak = 0
  end
  local function field() return Scenes.top().events and Scenes.top() end
  local function go(place)
    App.opts.map = place
    Scenes.switch(require("src.scenes.field").new())
  end
  local function many(what, n, each, act)
    for i = 1, n do
      act(i)
      if i % each == 0 or i == n then tell(what, i) end
    end
  end

  if part == 3 then watch() end
  frames(60)
  M.game = App.content.game -- its data file
  tell("begin", 0)
  -- in a function of its own: what stands in its variables would keep the game that is left later on
  local function play()
    local maps, places = App.content.maps, {}
    for i = 0, maps.count - 1 do
      local d = maps.info(i)
      local k = d and next(d.triggers or {})
      if k then places[#places + 1] = { i, k } end
    end
    local home = places[math.ceil(#places / 2)]
    local ids = {}
    for id, sp in pairs(App.content.species) do
      if type(id) == "number" and sp.base then ids[#ids + 1] = id end
    end
    table.sort(ids)
    local function fight(list)
      Scenes.push(require("src.scenes.battle").new({ slots = { { rate = 1, members = list } } }))
      frames(24)
      while Scenes.top() and not field() do
        Scenes.pop()
      end
    end

    if part == 3 then
      local Settings = require("src.settings")
      for _, theme in ipairs({ "cyber", "stranger", "classic" }) do
        Settings.theme = theme
        go(home)
        many(theme, 96, 48, function(i)
          field():pressed("menu")
          local menu = Scenes.top()
          if menu.tab then menu.tab = i % 8 end
          frames(4)
          for k = 1, 6 do -- further in, as a player does
            if field() then break end
            Scenes.top():pressed(({ "down", "a", "right", "down", "a", "down" })[(i + k) % 6 + 1])
            frames(4)
          end
          for _ = 1, 20 do
            if field() then break end
            Scenes.pop()
          end
          if i % 8 == 0 then
            go(places[i % #places + 1])
            frames(8)
            fight({ ids[i % #ids + 1], ids[(i + 1) % #ids + 1], ids[(i + 2) % #ids + 1] })
          end
        end)
      end
      return
    end
    if part == 1 then
      many("place", 60, 15, function()
        go(home)
        frames(12)
      end)
      many("fight", 60, 15, function() fight({ ids[5], ids[6], ids[7] }) end)
      many("menu", 60, 15, function(i)
        field():pressed("menu")
        if Scenes.top().tab then Scenes.top().tab = i % 8 end
        frames(8)
        while not field() do
          Scenes.pop()
        end
      end)
      many("still", 1200, 300, function() frames(1) end)
      return
    end
    many("places", #places, 40, function(i)
      go(places[i])
      frames(8)
    end)
    many("again", #places, 80, function(i)
      go(places[i])
      frames(8)
    end)
    go(home)
    many("fighters", #ids, 60, function(i)
      if i % 3 == 0 then fight({ ids[i - 2], ids[i - 1], ids[i] }) end
    end)
    tell("home", 0)
  end
  play()
  if part ~= 2 then
    note("done 0 MB")
    return function() return finish() end
  end
  -- the game itself: played and left again, in a loop of its own, so that no variable of the above keeps it
  App.opts.map = nil
  local all, step, times = setmetatable({}, { __mode = "k" }), 0, 0
  return function()
    step = step + 1
    if step == 1 then
      all[App.content] = true
      Scenes.switch(require("src.scenes.title").new({}))
    elseif step == 6 then
      times = times + 1
      tell("launcher", times)
      if next(all) then error("the game that was left is still in memory") end
      if times == 5 then
        note("done 0 MB")
        return finish()
      end
      Scenes.top():play(M.game)
    elseif step == 45 then
      step = 0
    end
    frames(1)
  end
end

return M
