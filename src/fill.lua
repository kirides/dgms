-- Puts the pictures of a game on the disk before they are needed (src/diskcache.lua): every place with its water, the
-- Digimon in battle and on the map, what lies behind battles, and the pictures of menus and portraits. Whatever
-- else there is gets there when it is first seen. In small steps, as src/library.lua imports a game:
--   local job = Fill.new(game, content)   job:step(seconds) -> true when it is over
--   job.label, job.progress (0 to 1), job.error; job.stop = true ends it early. What is there already is kept.
local T = require("src.lang").text
local Cache = require("src.cache")
local Disk = require("src.diskcache")
local Native = require("src.native")
local Water = require("src.ui.water")
local Fill = {}
local BEHIND = 200 -- pictures behind battles are tried up to this number
local MENU = 1700 -- and those of menus, where the game does not say how many there are (content.menuSprites)
local GAP = 8 -- so many in a row that are not there: the list is over. A single one may just be broken
local MANY = 8 -- so many of them at a time where other cores help (src/native.lua),
local HELD = 12 * 1024 * 1024 -- and no further one while those need so many bytes
local ROOM = 16 * 1024 -- KB of Lua memory after which it is cleaned up: this is for devices that have little

-- All there is to do, as functions
local function tasks(game, content)
  local out, maps = Disk.moves(game.id), content.maps
  local function add(f, ...)
    local a = { ... }
    out[#out + 1] = function() return f(unpack(a)) end
  end
  local water = maps.water or content.game.maps and content.game.maps.water or {}
  local seen = {}
  local function place(n)
    if not n or seen[n] then return end
    seen[n] = true
    add(function()
      local map = maps.picture(n)
      if map then
        map.fill = true
        Water.prepare(map, water[n])
      end
    end)
  end
  for i = 0, maps.count - 1 do
    local d = maps.info(i)
    place(d and d.picture)
  end
  for _, t in pairs(content.farm and content.farm.types or {}) do
    for _, n in ipairs(type(t.picture) == "table" and t.picture or {}) do
      place(n)
    end
  end
  for id, s in pairs(content.species) do
    if type(id) == "number" and content.sprite then
      add(function()
        content.sprite(id) -- with all its pictures
      end)
      if s.walker and content.fieldSprite then add(content.fieldSprite, s.walker) end
    end
  end
  for n = 0, content.battlefield and BEHIND or -1 do
    add(content.battlefield, n)
  end
  local none = {} -- [number] = true; others may still be at work
  local function over(n)
    for k = n - GAP, n - 1 do
      if not none[k] then return false end
    end
    return not content.menuSprites
  end
  for n = 0, content.menuSprite and (content.menuSprites or MENU) - 1 or -1 do
    add(function() none[n] = over(n) or not content.menuSprite(n) end)
  end
  return out
end

function Fill.new(game, content)
  -- longer steps than usual: what a step leaves of a frame is lost with waiting for the display
  local job = { game = game, budget = 0.1, label = T("fill.working"), progress = 0 }
  local list, at, used = nil, 0, collectgarbage("count")
  local crew = {} -- the tasks that have begun
  local again = {} -- those that had not enough memory: each once more, alone, after all others
  local function ended(task)
    if Native.memory(task.why) and not task.alone then again[#again + 1] = task.f end
    return true
  end
  local function begin()
    local n = #crew
    while list[at + 1] and n < MANY and (n == 0 or Native.held() < HELD) do
      at = at + 1
      local task = Native.task(list[at]) -- what cannot be read is not shown in the game either
      if task:go() then return ended(task) end
      n = n + 1
      crew[n] = task
    end
    if n > 0 or list[at + 1] or not again[1] then return end
    collectgarbage()
    local task = Native.task(table.remove(again))
    task.alone = true
    if task:go() then return true end
    crew[1] = task
  end
  local function advance()
    for i, task in ipairs(crew) do
      if task:go() then return ended(table.remove(crew, i)) end
    end
  end
  local function drop()
    for _, task in ipairs(crew) do
      task:close()
    end
    crew = {}
  end
  local function step(budget)
    local start = love.timer.getTime()
    list = list or tasks(game, content)
    repeat
      if job.stop or not (list[at + 1] or crew[1] or again[1]) then
        drop()
        Disk.flush()
        job.done = not job.stop
        return true
      end
      if not advance() and not begin() then Native.wait(0.01) end
      Cache.age()
      if collectgarbage("count") - used > ROOM then
        collectgarbage()
        used = collectgarbage("count")
      end
      if not Disk.on() then
        drop()
        job.error = T("fill.noroom")
        return true
      end
      job.progress = (at - math.max(#crew, #again > 0 and 1 or 0)) / #list
    until love.timer.getTime() - start > budget
    return false
  end
  function job.step(_, budget)
    Disk.patient = true
    local over = step(budget)
    Disk.patient = false
    return over
  end
  return job
end

return Fill
