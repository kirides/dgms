-- A player that plays the story: works out from the scripts of the game what brings it on (tests/storyplan.lua), walks
-- there step by step, talks, chooses and fights. Its team is far too strong, and whom a favour asks for is put on the
-- farm, so this says whether a story can be played to its end, not how hard it is.
--   --story=seed=1,fast=8,steps=500     fast: updates for one picture; ends after so many things done, or the credits
--   wild=0      random encounters: 0 none, 3 at most three in each place, -1 as many as in the game
--   favour=12   World DS: only this favour, from the farm to its reward, with a save that is there (without --fresh). What
--               it asks for of story, rank and points is given. 59, the last one, comes from the story: it is only played.
--   with=71     this Digimon (its number) is in the team during the favour, for those who ask to see one
--   film=60,frames=600     so many pictures of the game from second 60 on, one per update, with the way as dots
-- Clock and random numbers are fixed, so the same options give the same run. It gets about by walking only: every step
-- goes through the collision of the game, and the end says how far that was and whether the player ever moved without
-- having walked there ("jumps", those of the scripts are told apart).
-- What it does is printed, and pictures are written as story-<n>.png into the save folder, or printed with say=1.
local Input = require("src.core.input")
local Scenes = require("src.core.scenes")
local Walk = require("src.walk")
local App = require("src.app")
local Plan = require("tests.storyplan")
local U = require("data.ui.field")
local M = {}

local FRAME = 1 / 20 -- seconds of the game per update
local PRESS = 4 -- updates from one press to the next
local PATIENCE = 30000 -- updates without anything new until it gives up; the last bosses take thousands of them
local STRONG = { hp = 9000, sp = 2000, atk = 900, def = 900, spirit = 900, spd = 900 }

local function parse(text)
  local o = { seed = 1, fast = 8, steps = 1000, say = 0, wild = 0, film = 0, frames = 0 }
  for key, value in text:gmatch("(%w+)=([^,]+)") do
    o[key] = tonumber(value) or value
  end
  return o
end

local function sceneName()
  local top = Scenes.top()
  for name, module in pairs(package.loaded) do
    if type(name) == "string" and name:match("^src%.scenes%.") and getmetatable(top or {}) == module then
      return name:match("[^.]+$")
    end
  end
  return "?"
end

-- The way in single steps -----------------------------------------------------------------------------------------

local WAYS = { { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 }, { 1, 1 }, { 1, -1 }, { -1, 1 }, { -1, -1 } }
local STRIDE = 3 -- steps in one direction before the next choice

local function faces(vx, vy)
  if math.abs(vx) > math.abs(vy) then return vx < 0 and "left" or "right" end
  return vy < 0 and "up" or "down"
end

local VEC = { up = { 0, -1 }, down = { 0, 1 }, left = { -1, 0 }, right = { 1, 0 } }

-- Whom the player would speak to at x, y looking there, as Field:facing
local function facing(field, x, y, face)
  local v = VEC[face]
  for s = 4, 47 do
    local o = field.slots[s]
    if o and not o.hidden then
      local dx, dy = o.x - x, o.y - y
      if math.abs(dx) <= 2 * o.w + U.reach.x and math.abs(dy) <= o.h + U.reach.y and dx * v[1] + dy * v[2] > 0 then
        return s
      end
    end
  end
end

-- A list of directions, one for each step of the field, that ends where goal(x, y, vx, vy, trigger, inside) is true.
-- loose: other rectangles may be entered on the way
local function route(field, goal, loose, stride)
  local solid = {}
  for _, o in ipairs(field.objects) do
    if o.block and not o.hidden and not o.behind then solid[#solid + 1] = o end
  end
  local world = field.world -- several places as one, see src/seamless.lua
  local wall, px, py = (world or field.map).blocked, field.p.x, field.p.y
  local free = Walk.solid(wall, solid, px, py, U.body, U.speed)
  local function blocked(x, y)
    if wall(x, y) then return true end
    for i = 1, #free do
      local o = free[i]
      if math.abs(o.x - x) < 80 and math.abs(o.y - y) < 80 and o.block(x, y) then return true end
    end
    return false
  end
  -- Most steps touch nothing: walls to the upper left of each px, and the cells of 8 px with a rectangle
  local X, Y, W, H = field:bounds()
  local sum, body = {}, U.body
  for x = 0, W do
    sum[x] = 0
  end
  for y = 1, H do
    local row, here = 0, y * (W + 1)
    sum[here] = 0
    for x = 1, W do
      if blocked(X + x - 1, Y + y - 1) then row = row + 1 end
      sum[here + x] = sum[here - W - 1 + x] + row
    end
  end
  local function step(p, vx, vy)
    local x, y = p.x + vx, p.y + vy
    local x1, y2 = math.floor(x) - X - body.w, math.floor(y) - Y
    local x2, y1 = x1 + 2 * body.w, y2 - 2 * body.h
    if x1 >= 0 and y1 >= 0 and x2 <= W and y2 <= H then
      local low, high = y2 * (W + 1), y1 * (W + 1)
      if sum[low + x2] - sum[high + x2] - sum[low + x1] + sum[high + x1] == 0 then
        p.x, p.y = x, y
        return true
      end
    end
    return Walk.step(blocked, p, vx, vy, body)
  end
  local cells = {}
  for _, t in pairs(field.triggers) do
    for y = t.y1, t.y2 do
      for x = t.x1, t.x2 do
        cells[y * 4096 + x] = true
      end
    end
  end
  -- The rectangle that is entered. At a join it is none until the other place has ground there, and the ground alone leads
  -- over, too (Field:step); second answer: is this a join?
  local function entered(p, k)
    if not world then return k end
    local to = k and world:join(k)
    if to then return world:free(k, p.x, p.y) and k or nil, true end
    if k then return k end
    to, k = world:other(p.x, p.y)
    return k, to ~= nil
  end
  local queue, seen, at = { { x = px, y = py, inside = field.inside } }, {}, 1
  while queue[at] do
    local n = queue[at]
    queue[at], at = false, at + 1
    for _, d in ipairs(WAYS) do
      local vx, vy = Walk.velocity(d[1], d[2], U.speed)
      local p, inside, steps, fine = { x = n.x, y = n.y }, n.inside, 0, true
      for _ = 1, stride or STRIDE do
        local moved = step(p, vx, vy)
        steps = steps + 1
        local k
        if cells[math.floor(p.y / 8) * 4096 + math.floor(p.x / 8)] then
          k, inside = Walk.fire(field.triggers, p.x, p.y, vx, vy, inside)
        else
          inside = nil
        end
        local join
        k, join = entered(p, k)
        if goal(p.x, p.y, vx, vy, k, inside) then
          local list = {}
          for _ = 1, steps do
            list[#list + 1] = d
          end
          local b = n
          while b.d do
            for _ = 1, b.steps do
              table.insert(list, b.d)
            end
            b = b.from
          end
          for i = 1, math.floor(#list / 2) do
            list[i], list[#list + 1 - i] = list[#list + 1 - i], list[i]
          end
          local dots = { { p.x, p.y } }
          b = n
          while b do
            dots[#dots + 1], b = { b.x, b.y }, b.from
          end
          return list, dots
        end
        if k and (join or not loose) then fine = false end -- beyond a join everything counts from another place
        if not moved or not fine then break end
      end
      if fine and (p.x ~= n.x or p.y ~= n.y) then
        local id = math.floor((p.y - Y) / 2) * 8192 + math.floor((p.x - X) / 2) + (inside and 0 or 0.5)
        if not seen[id] then
          seen[id] = true
          queue[#queue + 1] = { x = p.x, y = p.y, inside = inside, d = d, from = n, steps = steps }
        end
      end
    end
  end
end

M.route = route

-- The player --------------------------------------------------------------------------------------------------------

function M.install(text)
  if love.filesystem.getIdentity() == "dwds-engine" or not love.filesystem.getInfo("throwaway") then
    print("story: this is not a throwaway save folder: " .. love.filesystem.getSaveDirectory())
    os.exit(1)
  end
  local o = parse(text or "")
  local now, tick, shots, over = 0, 0, 0, nil
  love.timer.getTime = function() return now end
  love.timer.getDelta = function() return FRAME end
  love.window.setFullscreen = function() return false end
  love.math.setRandomSeed(o.seed)
  math.randomseed(o.seed)

  io.stdout:setvbuf("line")
  local function tell(...) print(("STORY %d "):format(math.floor(now)) .. table.concat({ ... }, " ")) end
  local waiting -- a picture that is to be taken once this one is drawn
  local taken = {}
  local function picture(name) -- one of each place and screen
    if not taken[name] and not waiting then
      waiting, taken[name] = name, true
    end
  end
  local function shoot()
    local name = waiting
    waiting, shots = nil, shots + 1
    local n = shots
    love.graphics.captureScreenshot(function(data)
      local png = data:encode("png", o.say == 0 and ("story-%03d.png"):format(n) or nil)
      if o.say == 1 then
        print(
          ("SHOT %03d %s %s"):format(n, name:gsub("%W+", "-"), love.data.encode("string", "base64", png:getString()))
        )
      end
    end)
  end

  local ever, tried, skip = {}, {}, {} -- flags that were ever set; combinations of them; favours that did not work
  local plan, steps, answers, at -- the plan for the next thing, the answers in it, what is being done
  local rounds = 0 -- how often all favours were tried again
  local news, spoiled = 0, {} -- how often something new happened; { [name of a step] = { wait, till } }
  local walked, dots = { steps = 0, px = 0, jumps = 0 }, nil
  local filmed = 0
  local happened -- the event that was fired last
  local before = {} -- the last plan and how often it was made
  local ways, quiet, done, fails, named, fought, credits = nil, 0, 0, 0, nil, {}, false

  local function note()
    local new, save = {}, App.content.game.save
    for f, on in pairs(App.state.flags) do
      if on and not ever[f] then
        ever[f] = true
        -- those of the species one has met are not the story
        if not (save and save.met) or f < save.met or f >= save.met + App.content.count then
          new[#new + 1] = ("%X"):format(f)
        end
      end
    end
    table.sort(new)
    return new
  end

  -- What did not work is tried again after something new, each time later
  local function spoil(name)
    local old = spoiled[name]
    local wait = old and old.wait * 2 or 1
    spoiled[name] = { wait = wait, till = news + wait }
    plan.bad[name] = true
  end

  local function strong()
    for _, l in ipairs({ App.state.party, App.state.reserve }) do
      for _, m in ipairs(l) do
        if not m.boosted then
          m.boosted, m.extra = true, m.extra or {}
          for k, v in pairs(STRONG) do
            m.extra[k] = v
          end
          if App.content.game.union and App.content.game.union.rules then
            m.extra.atk, m.extra.def, m.level = 5000, 5000, 99
          end -- Lost Evolution
          require("src.state").refresh(App.content, m)
        end
        m.hp, m.sp = m.stats.hp, m.stats.sp
      end
    end
  end

  -- Only one favour: all that has to be before it is given
  local function begin()
    local content, st, id = App.content, App.state, o.favour
    local Quests, cfg, q = require("src.quests"), App.content.game.quests, App.content.quests[id]
    for i = 0, cfg.count - 1 do
      if i ~= id then skip[i] = true end
      for _, kind in ipairs({ "accepted", "known", "done" }) do
        st.flags[cfg.flags[kind] + i] = nil
      end
    end
    for i = 0, cfg.count - 1 do
      if i ~= id and Quests.count(st, content) < q.needs.done then st.flags[cfg.flags.done + i] = true end
    end
    for f, wanted in pairs(q.needs.flags) do
      st.flags[f] = wanted or nil
    end
    if o.with then table.insert(st.party, require("src.state").newMon(content, o.with, 50)) end
    st.rank, st.points = math.max(st.rank or 0, q.needs.rank), math.max(st.points or 0, q.needs.points)
    if q.ready then
      st.flags[q.ready] = nil
    else -- nobody on the farm asks for it, the story does, when the others are done
      Plan.helper(content, st, q)
      for i = 0, cfg.count - 1 do
        st.flags[cfg.flags.done + i] = i ~= id or nil
      end
      st.flags[cfg.flags.accepted + id] = true
    end
    note()
  end

  local entry, entered -- how things were when the player came into this place, and the field of it
  local function came(field)
    if entered == field.map then return end
    local function copy(t)
      local out = {}
      for k, v in pairs(t) do
        out[k] = type(v) == "table" and copy(v) or v
      end
      return out
    end
    entered, entry =
      field.map, { flags = copy(App.state.flags), vars = copy(App.state.vars), items = copy(App.state.items) }
  end

  local function think(field)
    local st = App.state
    local x, y = field.p.x, field.p.y
    if field.world then -- on ground that this place alone does not have: as a save would have it
      field:remember()
      x, y = st.pos[1], st.pos[2]
    end
    local here = { map = field.index, trigger = -1, x = x, y = y, state = st, entry = entry }
    local function better(run, before, new) return #new > 0 or (run.state.rank or 0) > (before.rank or 0) end
    if o.favour and App.content.quests[o.favour].ready then
      local did, on = plan:favour(st, App.content, skip)
      if did then
        tell(did)
        note()
        if did:find("done$") then over = "favour done" end
        return
      end
      if not on then
        over = "favour not to be had"
        return
      end
    end
    local list, looked = plan:search(here, better)
    if not list and not o.favour then
      local unions = App.content.union and not App.content.game.union.rules
      local did, on = plan:favour(st, App.content, skip, unions)
      if did and unions then -- to the counter
        list, looked = plan:search(here, function(run) return run.mode and run.mode.union end)
      elseif did then
        tell(did, "rank", st.rank or 0, "points", st.points or 0)
        note()
        if not did:find("^quest") then plan.bad = {} end -- a way may be open now
        return
      end
      if not list then
        list, looked = plan:search(here, function(run) return not tried[Plan.key(run.state.flags)] end)
      end
      if not list and on then
        local dropped = Plan.drop(st, App.content, skip)
        if dropped then return tell(dropped) end
      end
      if not list and next(plan.bad) then -- what did not work may work now
        plan.bad, fails = {}, fails + 1
        if fails < 4 then return end
      end
      if not list and next(skip) and rounds < 4 then
        skip, rounds = {}, rounds + 1
        return tell("once more with what was given up")
      end
    end
    if not list then
      over = "stuck, " .. looked .. " places looked at"
      return
    end
    steps = list
    local last, way = list[#list], {}
    for i, step in ipairs(list) do
      way[i] = step.name .. "/" .. table.concat(step.choices, ",")
    end
    way = table.concat(way, " ")
    before = { way = way, times = before.way == way and before.times + 1 or 1 }
    if before.times > 3 then -- the copies see something that does not come true
      tell("gives up: no effect of", way)
      spoil(last.name)
      steps = nil
      return
    end
    tell(
      ("plan: %d steps to %d %s, event %d%s"):format(
        #list,
        last.map,
        App.content.maps.info(last.map).name or "?",
        last.event,
        #last.choices > 0 and " answers " .. table.concat(last.choices, ",") or ""
      ),
      before.times > 1 and "again: " .. way or ""
    )
  end

  local function fail(field, why)
    at.failed = (at.failed or 0) + 1
    ways = nil
    if at.failed >= 6 then
      tell("gives up:", why, "place", field.index, "event", at.event)
      spoil(at.name)
      steps, at = nil, nil
    end
  end

  -- What the player did last, and not only that something plays: rectangles on the way have scripts, too
  local Events = require("src.events")
  local fire = Events.fire
  function Events:fire(event)
    local fine = fire(self, event)
    if fine then happened = event end
    return fine
  end

  -- Can a rectangle with a button be used here? Whoever stands in front of the player comes first.
  local function usable(field, x, y, face)
    return Walk.trigger(field.triggers, x, y) == at.event and not facing(field, x, y, face)
  end

  -- Two rectangles of the same way out, and not of two ways to the same place
  local function beside(a, b)
    return a and math.abs(a.x1 + a.x2 - b.x1 - b.x2) + math.abs(a.y1 + a.y2 - b.y1 - b.y2) < 16
  end

  -- Nobody speaks and nothing happens: on to the next thing
  local function idle(field)
    strong()
    came(field)
    tried[Plan.key(App.state.flags)] = true
    local new = note()
    if #new > 0 then
      news = news + 1
      quiet, fails = 0, 0
      for name in pairs(plan.bad) do
        if spoiled[name].till <= news then plan.bad[name] = nil end
      end
      tell("flags", table.concat(new, " "))
      if o.favour and require("src.quests").has(App.state, App.content, "done", o.favour) then over = "favour done" end
    end
    local name = field.map.info.name
    if name and name ~= named then
      named = name
      tell("place", field.index, name)
      picture(name)
    end
    if at and at.join and field.index == at.join then -- over a join, without a break, by whichever of its rectangles
      at.fired, happened = true, at.event
    end
    if at and at.fired then -- it is over
      done, at, answers = done + 1, nil, nil
      if done >= o.steps then over = "enough" end
    end
    if at and at.map ~= field.index then -- something on the way led elsewhere
      at, steps = nil, nil
    elseif at and happened and happened ~= at.event then
      at.others = (at.others or 0) + 1
      if at.others >= 3 then
        at.failed = 6
        fail(field, "sent back by event " .. happened)
      end
      ways = nil -- from wherever the player is now
    end
    happened = nil
    if not at then
      if not steps or not steps[1] then
        steps = nil
        think(field)
      end
      if not steps then return end
      at = table.remove(steps, 1)
      at.join, ways = at.rect and field.world and field.world:join(at.event), nil
      if at.map ~= field.index then -- something else happened
        at, steps = nil, nil
        return
      end
    end
    if ways and #ways > 0 then return end
    -- there?
    if at.choices.look and field.dir ~= at.choices.look and not ways then -- not from this side
    elseif at.slot then
      if facing(field, field.p.x, field.p.y, field.face) == at.slot then
        at.fired, answers = true, at.choices
        return Input.emit("primary")
      elseif ways then
        return fail(field, "does not look at " .. at.slot)
      end
    elseif at.rect.button and usable(field, field.p.x, field.p.y, field.face) then
      at.fired, answers = true, at.choices
      return Input.emit("primary")
    elseif ways then
      return fail(field, "nothing happens")
    end
    local look = at.choices.look
    local function goal(x, y, vx, vy, k)
      if look and field.direction(vx, vy, true) ~= look then return false end
      if at.slot then return facing(field, x, y, faces(vx, vy)) == at.slot end
      if at.rect.button then return usable(field, x, y, faces(vx, vy)) end
      return k == at.event or at.join and k and field.world:join(k) == at.join and beside(field.triggers[k], at.rect)
    end
    ways, dots = route(field, goal)
    if not ways then
      ways, dots = route(field, goal, true)
    end
    if not ways then -- narrow ways that the strides miss
      ways, dots = route(field, goal, false, 1)
    end
    if not ways then
      if not at.failed then
        local near = {}
        for slot, x in pairs(field.slots) do
          near[#near + 1] = ("%d:%d,%d%s"):format(slot, x.x, x.y, x.block and "" or "-")
        end
        local r = at.rect
        tell(
          ("no way from %d,%d in %d to event %d %s, people"):format(
            field.p.x,
            field.p.y,
            field.index,
            at.event,
            r
                and ("%d,%d-%d,%d%s"):format(
                  r.x1 * 8,
                  r.y1 * 8,
                  r.x2 * 8 + 7,
                  r.y2 * 8 + 7,
                  r.button and " (button)" or ""
                )
              or ""
          ),
          table.concat(near, " ")
        )
      end
      return fail(field, "no way")
    end
    if at.left and #ways < at.left then at.others = 0 end -- what happened did not hold the player up
    at.left = #ways
    if not at.slot and not at.rect.button then answers = at.choices end
  end

  -- One step of the way each time the field asks
  local move = Input.move
  Input.move = function()
    local field = Scenes.top()
    if not ways or #ways == 0 or not field.events or field.events.busy then return move() end
    local d = table.remove(ways, 1)
    return d[1], d[2]
  end

  local Field = require("src.scenes.field")
  local encounter, step = Field.encounter, Field.step
  function Field:encounter()
    if o.wild >= 0 and (fought[self.index] or 0) >= o.wild then return false end
    return encounter(self)
  end

  -- How far the player walks, and whether it ever gets somewhere without
  function Field:step()
    local own, x, y, index = self == Scenes.top() and not self.events.busy, self.p.x, self.p.y, self.index
    local over = step(self)
    if self.index ~= index and self.world and self.world.at[index] then -- from which place it counts now
      local dx, dy = self.world:shift(index, self.index)
      x, y, ways = x + dx, y + dy, nil
    end
    if own then
      local far = math.max(math.abs(self.p.x - x), math.abs(self.p.y - y))
      if far > 0 and not self.events.busy then
        walked.steps, walked.px = walked.steps + 1, walked.px + far
        if far > U.speed + 8 then -- walls push by up to 8
          walked.jumps = walked.jumps + 1
          tell("JUMP", self.index, x, y, "to", self.p.x, self.p.y)
        end
      end
    end
    return over
  end

  local function talk(field)
    local d = field.events.dialog
    if at and not at.fired and happened == at.event then at.fired = true end
    ways = nil
    if not d then return end
    if not d.options and not d.areas then return Input.emit("primary") end
    local want = answers and answers[(at and at.answered or 0) + 1] or 0
    if d.areas and d.question then return Input.emit(d.question.cursor == 2 and "left" or "primary") end
    if d.cursor and d.cursor - 1 == want then
      if at then at.answered = (at.answered or 0) + 1 end
      return Input.emit("primary")
    end
    if d.put then -- the world map of Dawn and Dusk
      d:put(want + 1)
    else
      Input.emit(d.areas and "tab_next" or "down")
    end
  end

  local last, count
  local function act()
    local name, top = sceneName(), Scenes.top()
    if name ~= last then
      if name == "battle" then
        local who = {}
        for _, e in ipairs(top.enemies or {}) do
          who[#who + 1] = App.content.species[e.id].name
        end
        tell(top.fixed and "battle:" or "wild battle:", table.concat(who, ", "))
        count = 0
        local below = Scenes.stack[1]
        if not top.fixed and below.index then fought[below.index] = (fought[below.index] or 0) + 1 end
        ways = nil
      elseif name ~= "field" then
        tell("screen", name)
        picture(name)
      end
      last, quiet = name, 0
    end
    if name == "field" and top.events then
      if not plan then
        plan = Plan.new(App.content, ever)
        if o.favour then begin() end
      end
      if credits then
        over = "credits"
      elseif top.events.busy then
        talk(top)
      else
        idle(top)
      end
    elseif name == "naming" then
      if top.question then
        Input.emit(top.question.cursor == 1 and "primary" or "left") -- the name is right
      elseif (top.text or "") == "" or not top.typing then
        if Input.onTyped then Input.onTyped("S") end
      else
        Input.emit("finish")
      end
    elseif name == "battle" then
      count = count + 1
      if count == 12 and top.fixed then picture("battle " .. (App.content.species[top.enemies[1].id].name or "")) end
      -- somebody stands in front again: the page for changing is left, or it would go on changing for good
      local stands = false
      for _, m in ipairs(top.phase == "relief" and not top.relief.picked and top.party or {}) do
        stands = stands or m.hp > 0
      end
      Input.emit(stands and "secondary" or "primary")
    elseif name == "title" and done > 0 then
      over = "back at the title, the story is over"
    elseif name == "newgame" or name == "learn" or name == "title" or name == "laying" or name == "packs" then
      Input.emit("primary")
    elseif name == "union" then
      local did = plan:favour(App.state, App.content, skip)
      if did then tell(did, "rank", App.state.rank or 0, "points", App.state.points or 0) end
      Input.emit("secondary")
    elseif name == "credits" then
      credits = credits or tick
      if tick - credits > 5400 then over = "credits" end
      if tick % 400 == 0 then picture("credits " .. tick) end
      if tick % 1200 == 0 then Input.emit("primary") end
    else
      Input.emit("secondary")
    end
  end

  local function failed(message)
    print("STORY ERROR " .. debug.traceback(tostring(message), 2))
    return function() return 1 end
  end

  function love.run()
    love.errorhandler = failed
    love.load(love.arg.parseGameArguments(arg))
    return function()
      love.event.pump()
      for name, a, b, c, d, e, f in love.event.poll() do
        if name == "quit" then return a or 0 end
        if love.handlers[name] then love.handlers[name](a, b, c, d, e, f) end
      end
      local film = o.frames > filmed and now >= o.film
      local count, active, drawn = film and 1 or o.fast, love.graphics.isActive, false
      for i = 1, count do
        if over or waiting then break end
        drawn = i == count
        love.graphics.isActive = drawn and active or function() return false end -- draws only the last one
        now, tick, quiet = now + FRAME, tick + 1, quiet + 1
        love.update(FRAME)
        if tick > 20 and tick % PRESS == 0 then act() end
        if quiet > PATIENCE then over = "nothing new for a long time in " .. sceneName() end
      end
      love.graphics.isActive = active
      if not drawn then love.update(0) end
      love.graphics.origin()
      love.graphics.clear(love.graphics.getBackgroundColor())
      love.draw()
      if film then
        filmed = filmed + 1
        local field = Scenes.top()
        if ways and dots and sceneName() == "field" then
          local cx, cy, zoom = field:camera()
          love.graphics.setColor(1, 0.2, 0.2)
          for i = 1, #dots do
            love.graphics.circle("fill", (dots[i][1] - cx) * zoom, (dots[i][2] - cy) * zoom, 1.5)
          end
          love.graphics.setColor(1, 1, 1)
        end
        waiting = waiting or "film"
      end
      if over and not waiting then
        waiting, M.last = "end", true
      end
      if waiting then shoot() end
      love.graphics.present()
      if M.last then
        if M.gone then
          local flags = 0
          for _ in pairs(ever) do
            flags = flags + 1
          end
          tell("WALKED steps", walked.steps, "px", math.floor(walked.px), "jumps", walked.jumps)
          tell("END", over, "things done", done, "flags", flags, "pictures", shots)
          return 0
        end
        M.gone = true
      end
    end
  end
end

return M
