-- Finds out what brings a story on, for tests/story.lua: runs copies of the scripts of the places without showing
-- anything, as if the player went there and spoke to everybody, and looks which of it sets a flag that was never set.
-- Needs no LÖVE.
local Walk = require("src.walk")
local M = {}
M.__index = M

local CELL, BODY = 4, { w = 6, h = 5 } -- px of a map from one point to stand on to the next; as in data/ui/field.lua
local REACH = { x = 8, y = 5 }
local LONG, DEEP, TRIES = 6000, 7, 40 -- requests of one event; choices that are tried in it; ways through it

local function copy(t)
  local c = {}
  for k, v in pairs(t or {}) do
    c[k] = v
  end
  return c
end

-- maps: content.maps. ever: { [flag] = true } of all flags that were set at any time
function M.new(content, ever)
  return setmetatable({ content = content, maps = content.maps, ever = ever, grounds = {}, shadows = {}, bad = {} }, M)
end

-- Where one can stand -----------------------------------------------------------------------------------------------

-- The parts of a place that hang together: at(x, y) -> number of the part or nil, w and h in cells
function M:ground(index)
  if self.grounds[index] then return self.grounds[index] end
  local map = self.maps.load(index)
  if not map then return nil end
  local W, H, wall = map.w, map.h, map.blocked
  local sum = {} -- walls to the upper left of each px
  for x = 0, W do
    sum[x] = 0
  end
  for y = 1, H do
    local row, at = 0, y * (W + 1)
    sum[at] = 0
    for x = 1, W do
      if wall(x - 1, y - 1) then row = row + 1 end
      sum[at + x] = sum[at - W - 1 + x] + row
    end
  end
  local cw, ch, part, n = math.floor(W / CELL), math.floor(H / CELL), {}, 0
  local function free(cx, cy)
    local x1, x2 = cx * CELL - BODY.w, cx * CELL + BODY.w
    local y1, y2 = cy * CELL - 2 * BODY.h, cy * CELL
    if x1 < 0 or y1 < 0 or x2 > W or y2 > H then return false end
    return sum[y2 * (W + 1) + x2] - sum[y1 * (W + 1) + x2] - sum[y2 * (W + 1) + x1] + sum[y1 * (W + 1) + x1] == 0
  end
  for cy = 0, ch - 1 do
    for cx = 0, cw - 1 do
      part[cy * cw + cx] = free(cx, cy) and 0 or false
    end
  end
  for i = 0, cw * ch - 1 do
    if part[i] == 0 then
      n = n + 1
      part[i] = n
      local list, k = { i }, 1
      while list[k] do
        local c = list[k]
        k = k + 1
        local x = c % cw
        for _, d in ipairs({ x > 0 and -1 or 0, x < cw - 1 and 1 or 0, -cw, cw }) do
          if part[c + d] == 0 then
            part[c + d] = n
            list[#list + 1] = c + d
          end
        end
      end
    end
  end
  local g = { w = cw, h = ch, part = part, cell = CELL, W = W, H = H, wall = wall }
  M.bridges(g, n)
  self.grounds[index] = g
  return g
end

-- On narrow slanting ways nobody fits on a cell, but walls push the player along. Parts one can walk between like that
-- become one.
local DIRS = { { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 }, { 1, 1 }, { 1, -1 }, { -1, 1 }, { -1, -1 } }
function M.bridges(g, n)
  local same, part = {}, g.part
  local function root(i)
    while same[i] do
      i = same[i]
    end
    return i
  end
  local function near(cx, cy, own) -- another part close by
    for y = math.max(0, cy - 6), math.min(g.h - 1, cy + 6), 2 do
      for x = math.max(0, cx - 6), math.min(g.w - 1, cx + 6), 2 do
        for i = 0, 1 do
          local p = part[y * g.w + math.min(g.w - 1, x + i)]
          if p and root(p) ~= own then return true end
        end
      end
    end
    return false
  end
  for i = 0, n > 1 and g.w * g.h - 1 or -1 do
    local own = part[i] and root(part[i])
    local cx, cy = i % g.w, math.floor(i / g.w)
    if own and not (part[i - 1] and part[i + 1] and part[i - g.w] and part[i + g.w]) and near(cx, cy, own) then
      for _, d in ipairs(DIRS) do
        local p = { x = cx * CELL, y = cy * CELL }
        local vx, vy = Walk.velocity(d[1], d[2], 2)
        for _ = 1, 16 do
          if not Walk.step(g.wall, p, vx, vy, BODY) then break end
          local to = part[math.floor(p.y / CELL + 0.5) * g.w + math.floor(p.x / CELL + 0.5)]
          if to and root(to) ~= root(own) then same[root(to)] = root(own) end
        end
      end
    end
  end
  for i = 0, g.w * g.h - 1 do
    if part[i] then part[i] = root(part[i]) end
  end
end

-- The part somebody at x, y is on: that of the nearest cell to stand on
function M.on(g, x, y)
  local cx, cy = math.floor(x / CELL + 0.5), math.floor(y / CELL + 0.5)
  for r = 0, 6 do
    for dy = -r, r do
      for dx = -r, r do
        if math.max(math.abs(dx), math.abs(dy)) == r and cx + dx >= 0 and cx + dx < g.w and cy + dy >= 0 then
          local p = g.part[(cy + dy) * g.w + cx + dx]
          if p then return p, cx + dx, cy + dy end
        end
      end
    end
  end
end

-- The cells nobody can stand on because of an object, as { dx, dy } from the cell it stands in. What blocks is the same as
-- in Field:put.
function M:shadow(o)
  local fx, fy = o.x % CELL, o.y % CELL
  local key = o.sprite * 100 + fx * 10 + fy
  if self.shadows[key] then return self.shadows[key] end
  local list = {}
  self.shadows[key] = list
  local sp = self.content.fieldSprite and self.content.fieldSprite(o.sprite)
  local f = sp and require("src.rom.fieldsprites").at(sp, 7, 0)
  if not f then return list end
  local w, h = sp.body and sp.body.w / 2 or math.floor(f.bw / 2), sp.body and sp.body.h or f.bh
  local far = sp.outline and 24 or math.ceil((math.max(w, h) + 12) / CELL)
  local function hit(x, y)
    if sp.outline then return sp.outline(x + f.ax, y + f.ay) end
    return h > 0 and x >= -w and x < w and y >= -h and y < 0
  end
  for dy = -far, far do
    for dx = -far, far do
      local x, y, on = dx * CELL - fx, dy * CELL - fy, false
      for py = y - 2 * BODY.h, y - 1, 3 do
        for px = x - BODY.w, x + BODY.w - 1, 3 do
          on = on or hit(px, py)
        end
      end
      if on then list[#list + 1] = { dx, dy } end
    end
  end
  return list
end

-- What the player can get to from the cell cx, cy when these people and things stand there: { [cell] = true } and the
-- lowest of these cells; nil when nothing of it is in the way
function M:reach(g, cx, cy, slots)
  local part, shut, any = g.part[cy * g.w + cx], {}, false
  for s, o in pairs(slots) do
    if s >= 4 and not o.hidden and not o.open and o.sprite then
      local ox, oy = math.floor(o.x / CELL), math.floor(o.y / CELL)
      local list, own = self:shadow(o), false
      for _, d in ipairs(list) do
        own = own or ox + d[1] == cx and oy + d[2] == cy
      end
      for _, d in ipairs(not own and list or {}) do
        local x, y = ox + d[1], oy + d[2]
        if x >= 0 and x < g.w and y >= 0 and y < g.h then
          shut[y * g.w + x] = true
          any = any or g.part[y * g.w + x] == part
        end
      end
    end
  end
  if not any then return nil end
  local start = cy * g.w + cx
  local seen, list, k, low = { [start] = true }, { start }, 1, start
  while list[k] do
    local c = list[k]
    k = k + 1
    low = math.min(low, c)
    local x = c % g.w
    for _, d in ipairs(DIRS) do -- over the gaps of slanting ways, too
      for i = 1, 3 do
        local n = c + d[2] * i * g.w + d[1] * i
        if x + d[1] * i < 0 or x + d[1] * i >= g.w or shut[n] then break end
        if g.part[n] == part then
          if not seen[n] then
            seen[n] = true
            list[#list + 1] = n
          end
          break
        end
      end
    end
  end
  return seen, low
end

-- Is there a cell of this part, or of what can be reached in it, inside of a box of px?
local function touches(g, part, x1, y1, x2, y2, reach)
  for cy = math.max(0, math.ceil(y1 / CELL)), math.min(g.h - 1, math.floor(y2 / CELL)) do
    for cx = math.max(0, math.ceil(x1 / CELL)), math.min(g.w - 1, math.floor(x2 / CELL)) do
      local c = cy * g.w + cx
      if g.part[c] == part and (not reach or reach[c]) then return true end
    end
  end
  return false
end

function M:box(o) -- from where somebody can be spoken to; the size as in Field:put
  local w, h = o.w, o.h
  if not w then
    local sp = o.sprite and self.content.fieldSprite and self.content.fieldSprite(o.sprite)
    local f = sp and require("src.rom.fieldsprites").at(sp, 7, 0)
    if sp and sp.body then
      w, h = sp.body.w / 2, sp.body.h
    else
      w, h = f and math.floor(f.bw / 2) or 8, f and f.bh or 10
    end
  end
  return o.x - 2 * w - REACH.x, o.y - h - REACH.y, o.x + 2 * w + REACH.x, o.y + h + REACH.y
end

-- A copy of the game that nobody sees -------------------------------------------------------------------------------

local function silent() end
local Host = {}
Host.__index = function(_, name) return Host[name] or silent end
function Host:hero() return true end
function Host:trigger(k, rect) self.triggers[k] = rect end
function Host:place(slot, o) self.slots[slot] = o and { x = o.x, y = o.y, sprite = o.sprite, open = o.open } or nil end
function Host:remove(slot) self.slots[slot] = nil end
function Host:clear() self.slots = {} end
function Host:show(slot, on)
  if self.slots[slot] then self.slots[slot].hidden = not on end
end
function Host:move(slot, x, y)
  local o = self.slots[slot]
  if o then
    o.x, o.y = x, y
  end
end
function Host:enter(slot, k)
  local t = self.triggers[k]
  if t then self:move(slot, (t.x1 + t.x2 + 1) * 4, (t.y1 + t.y2 + 1) * 4) end
end
function Host:follow(slot, to)
  local o = self.slots[to]
  if o then self:move(slot, o.x, o.y) end
end
function Host:shift(slot, dx, dy)
  local o = self.slots[slot]
  if o then
    o.x, o.y = o.x + dx, o.y + dy
  end
end
function Host:at(slot)
  local o = self.slots[slot]
  if o then return o.x, o.y end
  return 0, 0
end
function Host:item(id, _, n)
  local it = self.content.items and self.content.items[id]
  self.state.items[id] = (self.state.items[id] or 0) + (n or 1)
  if it and it.flag then self.state.flags[it.flag] = true end
end
function Host:lose(id) require("src.items").lose(self.state, self.content, id) end
function Host:carries(id) return self.state.items[id] or 0 end
function Host:room() return true end
function Host:promote()
  self.state.rank = math.min(5, (self.state.rank or 0) + 1)
  return self.state.rank
end
function Host:join(id) self.joined = id end
function Host:farm(kind) self.state.given = kind end
function Host:points(n) self.state.points = math.max(0, (self.state.points or 0) + n) end
function Host:goods() return "" end
function Host:looks(slot) -- some things are only for who comes from one side: other ways are tried then
  if slot ~= 0 then return 7 end
  self.looked = true
  return self.toward or 7
end
function Host:soundLeft() return 0 end
function Host:blending() return 0 end
function Host:effectOver() return true end
function Host:arrived() return true end
function Host:count(what, of)
  return require("src.state").count(setmetatable(self.state, { __index = self.real }), self.content, what, of)
end
-- Digimon Story: Lost Evolution asks more. New Digimon belong to the real game: only that one joins is noted.
local JOINS = { fresh = true, join = true, settle = true, friendship = true, called = true }
function Host:own(what, ...)
  if JOINS[what] then return nil end
  return require(self.content.game.special)[what](self.state, self.content, ...)
end
function Host:quest(n)
  local rules = self.content.union and require("src.union").of(self.content)
  if not rules then return end
  if n then
    rules.begin(self.state, self.content, n)
  else
    rules.finish(self.state, self.content)
  end
end

local function world(state)
  return setmetatable({
    flags = copy(state.flags),
    vars = copy(state.vars),
    items = copy(state.items),
    rank = state.rank,
    points = state.points,
  }, { __index = state })
end

-- Lets a place begin: { map, trigger, state } -> the running script and its host
function M:open(state, map, trigger, before)
  state.vars[4] = trigger
  local host = setmetatable({ triggers = copy(self.maps.info(map).triggers), slots = {}, state = state }, Host)
  local x, y = self.maps.arrival(map, trigger, state.flags)
  host.slots[0] = { x = x or 0, y = y or 0 } -- the player
  host.real, host.content = getmetatable(state).__index, self.content
  local script = self.maps.script(map, state, host)
  if not script then return nil end
  for _, area in ipairs(script.env and script.env.areas or {}) do -- to have chosen an area is nothing new
    if area.seen then self.ever[area.seen] = true end
  end
  if before then script:follow(before) end
  return script, host
end

-- Goes on until the player could walk again. run: { state, map, trigger, script, host, choices (answers to come),
-- asked = { number of options, ... } }. Answers false when it ends nowhere.
function M:go(run, answer)
  for _ = 1, LONG do
    local ok, q = pcall(run.script.resume, run.script, answer)
    if not ok then
      run.failed = q
      return false
    end
    answer = nil
    if q.type == "idle" then
      return true
    elseif q.type == "stop" then
      run.over = true
      return false
    elseif q.type == "say" then
      if run.said then run.said[#run.said + 1] = q.text end
    elseif q.type == "choice" then
      if run.said then run.said[#run.said + 1] = "[" .. table.concat(q.options, " | ") .. "]" end
      local n = #run.asked + 1
      run.asked[n] = #q.options
      if n > 3 * DEEP then break end -- a list of questions that comes again and again
      answer = run.choices[n] or #q.options > 1 and 0 or 0
    elseif q.type == "battle" then
      run.battles = (run.battles or 0) + 1
      answer = "win"
    elseif q.type == "mode" then
      run.mode = q
      self.counter = self.counter or q.union ~= nil
    elseif q.type == "map" then
      local to, trigger = q.map, q.trigger
      if self.maps.instead then
        to, trigger = self.maps.instead(to, trigger, run.state.flags)
      end
      run.map, run.trigger, run.moved = to, trigger, true
      run.before = world(run.state) -- to come here once more in the same way
      run.script, run.host = self:open(run.state, to, trigger, run.script)
      if not run.script then return false end
    end
  end
  run.failed = "endless"
  return false
end

-- The player in a place, able to walk -> state, run; or nil. When something would happen there on coming again, it is
-- as it was when the player came (place.entry: flags, vars and items of then).
function M:stand(place)
  for _, entry in ipairs({ false, place.entry }) do
    local state = world(place.state)
    if entry then
      state.flags, state.vars, state.items = copy(entry.flags), copy(entry.vars), copy(entry.items)
    end
    local run = { state = state, map = place.map, trigger = place.trigger, choices = {}, asked = {} }
    run.said = self.listen and {} or nil
    run.script, run.host = self:open(state, place.map, place.trigger)
    if not run.script then return nil end
    if self:go(run) and not run.moved then
      if entry then
        local now = world(place.state)
        for _, kind in ipairs({ "flags", "vars", "items" }) do
          for k in pairs(state[kind]) do
            state[kind][k] = nil
          end
          for k, v in pairs(now[kind]) do
            state[kind][k] = v
          end
        end
      end
      return state, run
    end
  end
end

-- What happens when the player fires `event` in a place he came to like this
function M:try(place, event, choices)
  local state, run = self:stand(place)
  if not run then return nil end
  run.choices, run.asked = choices, {}
  local before, hero = world(state), run.host.slots[0]
  if place.x then
    hero.x, hero.y = place.x, place.y
  end
  run.host.toward, run.host.looked = choices.look, false
  local asker = run.host
  local x, y = hero.x, hero.y
  run.before = nil
  local fine = self:go(run, event)
  run.looked = asker.looked and not choices.look
  if fine and not run.moved and run.host.slots[0] then -- climbed or carried to another part of it
    local at = run.host.slots[0]
    if math.abs(at.x - x) + math.abs(at.y - y) > 16 then
      run.moved, run.x, run.y, run.before, run.trigger = true, at.x, at.y, world(run.state), -1
    end
  end
  return run, before, fine
end

-- All flags of a that are not in b
local function news(a, b)
  local list = {}
  for f, on in pairs(a) do
    if on and not b[f] then list[#list + 1] = f end
  end
  table.sort(list)
  return list
end

local function key(flags)
  local list = {}
  for f, on in pairs(flags) do
    if on then list[#list + 1] = f end
  end
  table.sort(list)
  return table.concat(list, ",")
end
M.key = key

-- What the player could do in a place: { event, rect or slot }
function M:events(host, script, part, ground, reach)
  local list = {}
  local function near(o)
    local x1, y1, x2, y2 = self:box(o)
    return touches(ground, part, x1, y1, x2, y2, reach)
  end
  for k, t in pairs(host.triggers) do
    if touches(ground, part, t.x1 * 8, t.y1 * 8, t.x2 * 8 + 7, t.y2 * 8 + 7, reach) then
      list[#list + 1] = { event = k, rect = t }
    end
  end
  for s, o in pairs(host.slots) do
    if s >= 4 and s <= 47 and not o.hidden and near(o) then
      list[#list + 1] = { event = (script.TALK or 100) + s, slot = s }
    end
  end
  table.sort(list, function(a, b) return a.event < b.event end)
  return list
end

-- The next thing to do. here: { map, trigger, x, y, state }. want(run, before, new flags) says whether it is worth it.
-- Answers a list of steps { map, event, rect or slot, choices }, and how many places were looked at.
function M:search(here, want, most)
  local first = {
    map = here.map,
    trigger = here.trigger or -1,
    x = here.x,
    y = here.y,
    state = world(here.state),
    entry = here.entry,
  }
  local queue, seen, at = { first }, {}, 1
  self.counter = false -- is there an open counter of the unions on the way?
  local ground = self:ground(first.map)
  first.part = M.on(ground, first.x, first.y)
  while queue[at] and at <= (most or 1500) do
    local place = queue[at]
    at = at + 1
    ground = self:ground(place.map)
    local _, probe = self:stand(place)
    if probe then
      local x, y = place.x, place.y
      if not x then
        x, y = probe.host.slots[0].x, probe.host.slots[0].y
      end
      local _, cx, cy = M.on(ground, x, y)
      local reach, low
      if cx then
        reach, low = self:reach(ground, cx, cy, probe.host.slots)
      end
      local id = place.map .. ":" .. place.part .. ":" .. (low or "")
      local again = seen[id]
      seen[id] = true
      for _, e in ipairs(again and {} or self:events(probe.host, probe.script, place.part, ground, reach)) do
        local name = id .. ":" .. e.event
        local todo, k = { {} }, 1
        while todo[k] and k <= TRIES and not self.bad[name] do
          local choices = todo[k]
          k = k + 1
          local run, before, fine = self:try(place, e.event, choices)
          if not run then break end
          for look = 0, run.looked and 7 or -1 do
            table.insert(todo, k, { look = look })
          end
          for n = #choices + 1, math.min(DEEP, #run.asked) do -- the other answers
            for other = 1, run.asked[n] - 1 do
              local c = copy(choices)
              for i = #choices + 1, n - 1 do
                c[i] = 0
              end
              c[n] = other
              todo[#todo + 1] = c
            end
          end
          local step =
            { map = place.map, event = e.event, rect = e.rect, slot = e.slot, choices = choices, from = place }
          step.name, step.asked = name, run.asked
          if (fine or run.over) and want(run, before, news(run.state.flags, self.ever), step) then
            local steps = { step }
            local p = place
            while p.step do
              table.insert(steps, 1, p.step)
              p = p.from
            end
            return steps, at, run
          end
          if fine and run.moved then
            local g = self:ground(run.map)
            local x, y = run.x, run.y
            if not x then
              x, y = self.maps.arrival(run.map, run.trigger, run.state.flags)
            end
            local part = x and g and M.on(g, x, y)
            -- who comes from elsewhere may be on another side of somebody who stands in the way
            local id = ("%d:%s at %s,%s"):format(run.map, tostring(part), tostring(x), tostring(y))
            if part and not seen[id] then
              seen[id] = true
              queue[#queue + 1] = {
                map = run.map,
                trigger = run.trigger,
                x = x,
                y = y,
                part = part,
                state = run.before,
                step = step,
                from = place,
              }
            end
          end
        end
      end
    end
  end
  return nil, at
end

-- Favours of World DS -----------------------------------------------------------------------------------------------
-- The player does not raise anybody: whoever a favour asks for is put on the farm, with everything else it wants but
-- the story, the rank and the points. The talk itself is that of the game.

local function helper(content, state, q)
  local St, Quests, Farm = require("src.state"), require("src.quests"), require("src.farm")
  local n = q.needs
  local function find(of)
    for id = 0, content.count - 1 do
      local sp = content.species[id]
      if
        sp.base
        and sp.name ~= ""
        and sp.walker
        and Quests.is(content, { id = id, personality = of and of.personality }, of)
      then
        return id
      end
    end
  end
  local function add(of)
    local id = find(of)
    if not id then return nil end
    local m = St.newMon(content, id, math.max(20, n.level or 0))
    if of and of.personality then m.personality = of.personality end
    state.farm[#state.farm + 1] = m
    return m
  end
  if n.allies and n.allies.none then -- nobody of this kind may be there
    for _, l in ipairs({ state.party, state.reserve, state.farm }) do
      for i = #l, 1, -1 do
        if Quests.is(content, l[i], n.allies.of, true) then table.remove(l, i) end
      end
    end
  end
  local m = add(n.who)
  if not m then return nil end
  for p = 0, 7 do
    if math.floor(n.personalities / 2 ^ p) % 2 == 1 and not (n.who and n.who.personality) then m.personality = p end
  end
  for t = 0, 7 do
    if math.floor(n.farmTypes / 2 ^ t) % 2 == 1 and not m.farm then
      for i, f in ipairs(state.farms) do
        if f.type == t then m.farm = i end
      end
    end
  end
  if not m.farm then
    for t = 0, 7 do
      if math.floor(n.farmTypes / 2 ^ t) % 2 == 1 and not m.farm then
        Farm.add(state, content, t)
        m.farm = #state.farms
      end
    end
  end
  if n.goods then
    state.goods = state.goods or {}
    table.insert(state.goods, { kind = n.goods, farm = m.farm })
  end
  for _ = 1, n.allies and n.allies.count or 0 do
    add(n.allies.of)
  end
  if n.seen ~= 0 then
    for id = 0, content.count - 1 do
      Quests.meet(state, content, id)
    end
  end
  Quests.best(state).owned = math.max(Quests.best(state).owned, n.most or 0)
  state.time = math.max(state.time or 0, n.hours * 3600)
  return m
end

local function talk(state, content, m)
  local Quests = require("src.quests")
  local s = Quests.talk(state, content, m, {})
  if not s then return nil end
  for _ = 1, 200 do
    local q = s:resume(0)
    if q.type == "stop" then return Quests.finish(state, content, m) end
  end
end

-- The same for the unions of Dawn and Dusk, for a player at their counter: those of the story first. look: only says
-- whether there is something to do
local function union(content, state, skip, look)
  local rules = require("src.union").of(content)
  local q = rules.active(state, content)
  if q and rules.ready(state, content) then
    if look then return "done" end
    rules.report(state, content)
    return ("quest %d %s: done"):format(q.id, q.title or "")
  elseif q then
    return nil, q
  end
  for _, main in ipairs({ true, false }) do
    for id = 0, content.game.union.count - 1 do
      q = content.union[id]
      local kinds = content.game.union.kinds
      if q.kind >= kinds[1] and q.kind <= kinds[2] and rules.isMain(content, q) == main and not skip[id] then
        local ok, why = rules.offered(state, content, q)
        if why == "client" then
          local m = require("src.state").newMon(content, q.species, 20)
          for p = 0, 7 do
            if math.floor(q.personalities / 2 ^ p) % 2 == 1 then m.personality = p end
          end
          state.farm[#state.farm + 1] = m
          ok = rules.offered(state, content, q)
        end
        if ok and look then return "accepted" end
        if ok then
          rules.begin(state, content, id)
          return ("quest %d %s: accepted"):format(id, q.title or "")
        end
      end
    end
  end
end

-- Digimon Story: Lost Evolution: cleans one of the Bug Plates the player has, as the bag does
local function clean(content, state)
  for id, it in pairs(content.items) do
    if it.plate and require("src.items").count(state, id) > 0 then
      local law = require(content.game.special)
      law.take(state, id)
      return ("plate %d repaired: %s, %s"):format(
        id,
        content.items[it.plate].name,
        law.repaired(state, content, id, 100)
      )
    end
  end
end

-- Some ways there need a Digimon that can smash, cut, melt, dig or dive: brings one of each
local function able(content, state)
  local rules, places = require(content.game.special), {}
  for i = 1, 3 do
    places[i] = { state.reserve, i }
    if i > 1 then places[i + 2] = { state.party, i } end
  end
  for n = 1, 5 do
    if rules.able(state, content, n) == -1 then
      for _, at in ipairs(places) do
        local here = at[1][at[2]]
        if not here or not here.brought and at[1] then
          for id = 0, content.count - 1 do
            local base = content.species[id].base
            if base and base.ability == n then
              here = require("src.state").newMon(content, id, 20)
              here.brought = true
              at[1][math.min(at[2], #at[1] + 1)] = here
              return ("%s joins, ability %d"):format(content.species[id].name, n)
            end
          end
        end
      end
    end
  end
end

-- And its quests: whoever asks for one is put on the farm; what is to be done for it is left to the player
local function asked(content, state, skip)
  local rules = require(content.game.union.rules)
  local q = rules.active(state, content)
  if q then
    local m = q.script and rules.state(state, q) ~= "work" and rules.client(state, q)
    local s = m and rules.talk(state, content, m)
    if not s then return nil, q end
    local before = rules.state(state, q)
    for _ = 1, 400 do
      if s:resume(1).type == "stop" then break end
    end
    if rules.active(state, content) == q and rules.state(state, q) == before then return nil, q end
    return ("quest %d %s: %s"):format(q.id, q.title or "", rules.done(state, content, q) and "done" or "heard")
  end
  for id = 0, #content.union do
    q = content.union[id]
    if not skip[id] then
      local ok, why = rules.offered(state, content, q)
      if why == "client" then
        local m = require("src.state").newMon(content, q.client, 20)
        m.personality = q.personality
        state.farm[#state.farm + 1] = m
        ok = true
      end
      if ok and rules.begin(state, content, id) then return ("quest %d %s: accepted"):format(id, q.title or "") end
    end
  end
end

-- Goes on with the favours: ends the one that is ready, or accepts the next one. skip: { [number] = true }. Answers what
-- it did, or nil.
function M:favour(state, content, skip, look)
  if content.game.union and content.game.union.rules then
    local did = clean(content, state) or able(content, state)
    if did then return did end
    return asked(content, state, skip)
  end
  if content.union then
    if self.counter then return union(content, state, skip, look) end
    return nil, require("src.union").of(content).active(state, content)
  end
  local Quests = require("src.quests")
  local cfg = content.game.quests
  if not (cfg and content.quests and #(state.farms or {}) > 0) then return nil end
  local on = Quests.active(state, content)
  if on then
    local p, who = cfg.progress[on.id], nil
    for _, m in ipairs(state.farm) do
      if m.favor then who = m end
    end
    if p and p.scan then
      state.scan[p.species] = 100 * math.ceil(p.scan / 100)
      Quests.refresh(state, content)
    elseif p and p.species then
      state.farm[#state.farm + 1] = require("src.state").newMon(content, p.species, 20)
      state.farm[#state.farm].farm = who and who.farm or 1
      Quests.refresh(state, content)
    elseif p and p.trained and who then
      Quests.trained(state, content, who)
    end
    if who and Quests.ready(state, on) then
      return ("favour %d %s: %s"):format(on.id, on.title, tostring(talk(state, content, who)))
    end
    return nil, on
  end
  for id = 0, cfg.count - 1 do
    local q = content.quests[id]
    if q.ready and not skip[id] and not Quests.has(state, content, "done", id) then
      local n, open = q.needs, true
      for f, wanted in pairs(n.flags) do
        open = open and (state.flags[f] == true) == wanted
      end
      if
        open
        and (state.rank or 0) >= n.rank
        and (state.points or 0) >= n.points
        and Quests.count(state, content) >= n.done
      then
        local m = helper(content, state, q)
        local said = m and talk(state, content, m)
        if said == "accepted" then
          local got = Quests.active(state, content)
          if got and got.id ~= id then -- it asked for something that was given up before
            for _, kind in ipairs({ "accepted", "known" }) do
              state.flags[cfg.flags[kind] + got.id], state.flags[cfg.flags[kind] + id] = nil, true
            end
            m.favorQuest = id
          end
          return ("favour %d %s: accepted"):format(id, q.title)
        end
        skip[id] = true
      end
    end
  end
end

-- Gives up the one that is on
function M.drop(state, content, skip)
  if content.union then
    local rules = require("src.union").of(content)
    local q = rules.active(state, content)
    skip[q.id] = true
    if not rules.cancel(state, content) then return nil end
    return ("quest %d %s: given up"):format(q.id, q.title or "")
  end
  local on = require("src.quests").active(state, content)
  skip[on.id] = true
  state.flags[content.game.quests.flags.accepted + on.id] = nil
  for _, m in ipairs(state.farm) do
    m.favor, m.favorQuest = nil, nil
  end
  return ("favour %d %s: given up"):format(on.id, on.title)
end

return M
