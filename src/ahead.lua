-- What the player may need next, made while they walk about and before they get there: the Digimon of the team and the
-- main page of the menu, what the first battle needs (src/ui/battle/early.lua), the pictures of the battles here, then
-- the places the exits lead to, the nearest first, with their people and battles, and the other pages of the menu. The
-- conversions run on other cores (Native.task); what only the main thread can do is spread over many frames. Only where
-- the C++ of the game is there: else a place would cost one long frame all the same.
--   Ahead.place(field)   the player has come to a place   Ahead.step()   once for each frame there   Ahead.stop()
--   Ahead.first(task)   what somebody waits for now, such as the farm view
-- Nobody has to wait for it: who needs a thing that is not there yet makes it as before.
local App = require("src.app")
local Disk = require("src.diskcache")
local Log = require("src.log")
local Memory = require("src.memory")
local Native = require("src.native")
local Places = require("src.places")
local A = {}
local BUDGET = 0.004 -- seconds of a frame after which no further piece is begun
local REST = 20 -- frames after an arrival in which there is enough to do
local KINDS = 24 -- so many species at most: content.sprite keeps 40
local list, at, task, rest = {}, 0, nil, 0
local early -- the content that is ready for its first battle
local menu, pages -- those that are ready for the menu, and for its other pages

function A.stop()
  if task then task:close() end
  Places.drop()
  list, at, task = {}, 0, nil
end

-- The pictures of the battles in a place
local function battles(content, add, info, groups, seen)
  local function behind(n)
    if n and content.battlefield and not seen["behind" .. n] then
      seen["behind" .. n] = true
      add(content.battlefield, n)
    end
  end
  local function fighter(id)
    if type(id) ~= "number" or not content.sprite or not content.species[id] then return end
    if seen[id] or seen.kinds >= KINDS then return end
    seen[id], seen.kinds = true, seen.kinds + 1
    add(content.sprite, id)
    local walker = content.species[id].walker -- how the team is shown, and small enemies
    if walker and content.fieldSprite then add(content.fieldSprite, walker) end
  end
  behind(info.background)
  if not info.background then
    for _, id in pairs(groups or {}) do
      behind(content.groups and content.groups[id] and content.groups[id].background)
    end
  end
  for _, id in pairs(groups or {}) do
    local g = content.groups and content.groups[id]
    if g then
      for _, s in ipairs(g.slots or {}) do
        fighter(s.species)
        for _, m in ipairs(s.members or {}) do
          fighter(m)
        end
      end
      for _, p in ipairs(g.pick or {}) do
        fighter(p.species)
      end
    end
  end
end

-- Where the exits lead, the nearest first: { index, ... }, each picture once
local function exits(content, field)
  local maps, flags, out, seen = content.maps, App.state.flags, {}, {}
  local info = field.map.info
  if info.picture then seen[info.picture] = true end
  for k, e in pairs(info.exits or {}) do
    local index, t = e.map, info.triggers[k]
    if maps.instead then index = maps.instead(index, e.trigger, flags) end
    local d = index and maps.info(index)
    if d and d.picture and not (field.world and not field.world.region.land and field.world.at[index]) then
      local far = math.huge
      if t and t.x1 then
        far = math.abs((t.x1 + t.x2) * 4 - field.p.x) + math.abs((t.y1 + t.y2) * 4 - field.p.y)
      end
      out[#out + 1] = { index = index, info = d, far = far }
    end
  end
  table.sort(out, function(a, b)
    if a.far ~= b.far then return a.far < b.far end
    return a.index < b.index
  end)
  local short = {}
  for _, e in ipairs(out) do
    if not seen[e.info.picture] then
      seen[e.info.picture] = true
      short[#short + 1] = e
    end
  end
  return short
end

function A.place(field)
  A.stop()
  local content = App.content
  local maps = content.maps
  if not (Native.there and maps and maps.picture and maps.info and field.map.info) then return end
  Native.wake()
  local function add(f, ...)
    local a = { ... }
    list[#list + 1] = function() return f(unpack(a)) end
  end
  local flags, seen, walkers, full = App.state.flags, { kinds = 0 }, {}, false
  -- Who is seen first in the menu and in each battle. In the menu there are also those who wait.
  for _, team in ipairs(content.sprite and { App.state.party or {}, App.state.reserve or {} } or {}) do
    for _, m in ipairs(team) do
      if not seen[m.id] and content.species[m.id] then
        seen[m.id] = true
        add(content.sprite, m.id)
        local walker = content.species[m.id].walker
        if walker and content.fieldSprite then add(content.fieldSprite, walker) end
      end
    end
  end
  if menu ~= content then
    local Menu = require("src.scenes.menu") -- at once, while the place is loading anyway
    add(function()
      Menu.prepare()
      menu = content
    end)
  end
  if early ~= content then
    local Early = require("src.ui.battle.early")
    Early.begin()
    for _, f in ipairs(Early.tasks()) do
      add(f)
    end
    add(function() early = content end)
  end
  -- where the script of a place says who lives there (World DS), it has not run yet
  local groups = field.groups
  if not next(groups or {}) and maps.groups then groups = maps.groups(field.index, flags) end
  battles(content, add, field.map.info, groups, seen)
  local near = exits(content, field)
  for _, e in ipairs(near) do
    add(function()
      if not full then full = not Places.ahead(content, e.index) end
      if full and Disk.on() then Places.fill(content, e.index) end
    end)
  end
  for _, e in ipairs(near) do
    -- those of Lost Evolution (maps.stage) stand in the picture of the place that was read last
    local people = content.fieldSprite and maps.objects and not maps.stage
    for _, o in ipairs(people and maps.objects(e.index, flags) or {}) do
      if type(o.sprite) == "number" and not walkers[o.sprite] then
        walkers[o.sprite] = true
        add(content.fieldSprite, o.sprite)
      end
    end
    battles(content, add, e.info, maps.groups and maps.groups(e.index, flags), seen)
  end
  if pages ~= content then
    add(function()
      require("src.scenes.menu").prepareRest()
      pages = content
    end)
  end
  rest = REST
end

-- Goes on with a task as far as fits into a frame -> true when it is over
local function work(t, budget)
  local start, over = love.timer.getTime(), false
  repeat
    over = t:go()
  until over or not t:able() or love.timer.getTime() - start > budget
  -- what is broken shows when it is needed
  if over and t.why then Log.info("ahead", "%s", tostring(t.why)) end
  return over
end

-- t: a gentle task that goes first in the next step, before all of the list. Who needs it says so again for each step,
-- and looks at t.over.
local HURRY = 0.008 -- seconds of a frame for it: somebody is looking at the place where it is missing
local urgent
function A.first(t) urgent = t end

-- budget: seconds, where a frame has more or less room than in a place
A.steps = 0 -- how often it was called: not every scene does
function A.step(budget)
  A.steps = A.steps + 1
  budget = budget or BUDGET
  local now = urgent
  urgent = nil
  if not now and not task and not list[at + 1] then return end
  if rest > 0 then
    rest = rest - 1
    return
  end
  if not Memory.spare() then return end
  if now then
    now.over = work(now, math.max(budget, HURRY))
    return
  end
  if not task then
    at = at + 1
    task = Native.task(list[at])
    task.gentle = true
  end
  if not work(task, budget) then return end
  task = nil
  if not list[at + 1] then list, at = {}, 0 end
end

-- How many tasks are left
function A.left() return #list - at + (task and 1 or 0) end

return A
