-- Mod "roaming": the wild Digimon of a place walk about on the map, and touching one begins the battle. Numbers:
-- data/mods/roaming/mod.lua. Who fights is drawn when one appears, by the rules of the game and with what other mods do to
-- it, so the one that is seen is really there. They look ahead in a cone: who comes into it is followed for a while.
-- Whoever is touched from behind is taken by surprise, and the other side begins (`first`, src/scenes/battle.lua).
-- What there is of a place is in field.roaming: { index, map, world, list, cells, ground, ... }; nothing is saved.
local Frames = require("data.games.frames")
local Sprites = require("src.rom.fieldsprites")
local U = require("data.ui.field")
local Walk = require("src.walk")
local Land = require("src.land")
local LandView = require("src.ui.landview")
local floor, abs, sqrt = math.floor, math.abs, math.sqrt
local CELL = 8
local SEARCH = 300 -- cells looked at in a step, to find out where one can go
local FAR = 420 -- px from the player: beyond that nothing moves

local function random(a, b) return (love and love.math and love.math.random or math.random)(a, b) end
local function between(t) return random(t[1], t[2]) end

-- { x, y } of length 1 for the eight directions of the sprites, slanting ones as they are walked
local LOOK = {}
for name, dir in pairs(Sprites.DIRS) do
  local x = name:find("left") and -1 or name:find("right") and 1 or 0
  local y = name:find("up") and -1 or name:find("down") and 1 or 0
  if x ~= 0 then y = y / 2 end
  local n = sqrt(x * x + y * y)
  LOOK[dir] = { x / n, y / n }
end

-- A step of (dx, dy) that is not longer than one of the player at `speed`, who goes that far across, down, or across and
-- half of it down; even: with the camera behind him, as far in every direction of space
local function pace(dx, dy, speed, even)
  local ax, ay = abs(dx), abs(dy)
  local far = math.max(ax, ax / 2 + ay, sqrt(ax * ax + ay * ay)) -- the last one for a camera that turns
  if even then far = sqrt(dx * dx + 4 * dy * dy) / Land.PACE end
  if far <= speed then return dx, dy end
  return dx * speed / far, dy * speed / far
end

-- How much (x, y) is in the direction `look`: 1 straight ahead, -1 behind
local function ahead(look, x, y)
  local n = sqrt(x * x + y * y)
  return n < 0.5 and 1 or (look[1] * x + look[2] * y) / n
end

return function(add)
  local mod, content = add.mod, add.content
  local shown = add.option("shown")
  local VIEW, BEHIND = math.cos(math.rad(mod.angle)), math.cos(math.rad(mod.behind))

  local function figure(id)
    local sp = content.species[id]
    return sp and sp.walker
  end

  -- Can the wild ones of a group be seen on the map at all? Else they come by chance as ever
  local can = setmetatable({}, { __mode = "k" })
  local function visible(g)
    if can[g] == nil then
      can[g] = false
      for _, s in ipairs(g.pick or g.slots) do
        for _, id in ipairs(s.members or { s.species }) do
          can[g] = can[g] or figure(id) ~= nil
        end
      end
    end
    return can[g]
  end

  -- Who of them walks about
  local function leader(enemies)
    local list = {}
    for i, m in ipairs(enemies) do
      if figure(m.id) then list[#list + 1] = { m = m, i = i } end
    end
    if #list == 0 then return nil end
    if shown == "random" then return list[random(1, #list)].m end
    table.sort(list, function(a, b)
      if a.m.level ~= b.m.level then return a.m.level > b.m.level end
      if a.m.stats.hp ~= b.m.stats.hp then return a.m.stats.hp > b.m.stats.hp end
      return a.i < b.i
    end)
    return list[shown == "weakest" and #list or 1].m
  end

  local function wall(field) return (field.world or field.map).blocked end

  -- Nothing in the way from one point to another, at the height of the feet
  local function clear(field, x1, y1, x2, y2)
    local blocked = wall(field)
    local n = math.max(1, math.ceil(math.max(abs(x2 - x1), abs(y2 - y1)) / 5))
    for i = 0, n do
      if blocked(floor(x1 + (x2 - x1) * i / n), floor(y1 + (y2 - y1) * i / n) - U.body.h) then return false end
    end
    return true
  end

  -- Where one can go -------------------------------------------------------------------------------------------------

  local function cell(field, x, y) return floor((y - 1) / CELL) * floor(field.map.w / CELL) + floor(x / CELL) end

  -- Is there room for somebody in this cell? Which of FITS it is, or false. Ways can be hardly wider than the player.
  local FITS = { { 4, 8 }, { 0, 8 }, { 4, 4 }, { 0, 4 } }
  local function free(blocked, cx, cy)
    local w, h = U.body.w - 1, 2 * U.body.h
    for i, at in ipairs(FITS) do
      local x, y = cx * CELL + at[1], cy * CELL + at[2]
      if
        not (
          blocked(x, y - U.body.h)
          or blocked(x - w, y - h)
          or blocked(x + w, y - h)
          or blocked(x - w, y - 1)
          or blocked(x + w, y - 1)
        )
      then
        return i
      end
    end
    return false
  end

  -- Goes on looking from the player on: only what he can reach counts. A part of it in each step
  local function search(field, s)
    local at, ground = cell(field, field.p.x, field.p.y), s.ground
    if not s.cells[at] then -- he has just come, a scene has led him somewhere else, or a way has opened
      s.cells[at], ground[#ground + 1] = 1, at
    end
    if s.at > #ground then return end
    local blocked = wall(field)
    local W, H = floor(field.map.w / CELL), floor(field.map.h / CELL)
    for _ = 1, SEARCH do
      local c = ground[s.at]
      if not c then return end
      s.at = s.at + 1
      local cx, cy = c % W, floor(c / W)
      for nx = math.max(0, cx - 1), math.min(W - 1, cx + 1) do
        for ny = math.max(0, cy - 1), math.min(H - 1, cy + 1) do
          local n = ny * W + nx
          if s.cells[n] == nil then
            s.cells[n] = free(blocked, nx, ny)
            if s.cells[n] then ground[#ground + 1] = n end
          end
        end
      end
    end
  end

  -- Could one stand there, and not in an exit?
  local function good(field, s, x, y)
    return x >= 0 and x < field.map.w and s.cells[cell(field, x, y)] and not Walk.trigger(field.triggers, x, y)
  end

  -- Coming and going -------------------------------------------------------------------------------------------------

  local function remove(field, s, i)
    local r = table.remove(s.list, i)
    field.events.emotes[r.o] = nil
    for k, o in ipairs(field.objects) do
      if o == r.o then return table.remove(field.objects, k) end
    end
  end

  -- Is this spot in the picture, or almost?
  local function inView(field, x, y)
    if LandView.behind(field) then -- before him, or right around him and the camera
      local ax, ay = Land.along(LandView.turn, 0, -1)
      local dx, dy = x - field.p.x, 2 * (y - field.p.y)
      local far = sqrt(dx * dx + dy * dy)
      return far < 170 or far < 400 and (dx * ax + dy * 2 * ay) / Land.PACE > far / 2
    end
    local w, h, zoom = field:frame()
    local cx, cy = field:camera()
    return x > cx - 32 and x < cx + w / zoom + 32 and y > cy - 16 and y < cy + h / zoom + 48
  end

  local function spot(field, s, hidden, away)
    local W, p = floor(field.map.w / CELL), field.p
    for _ = 1, 12 do
      local c = s.ground[random(1, #s.ground)]
      local fit = FITS[s.cells[c]]
      local x, y = c % W * CELL + fit[1], floor(c / W) * CELL + fit[2]
      local ok = sqrt((x - p.x) ^ 2 + (y - p.y) ^ 2) >= away
        and good(field, s, x, y)
        and not (hidden and inView(field, x, y))
      for _, r in ipairs(ok and s.list or {}) do
        ok = ok and sqrt((x - r.o.x) ^ 2 + (y - r.o.y) ^ 2) >= mod.apart
      end
      local g = ok and field:group(x, y)
      if g and g.step and visible(g) and Walk.corners(field:walls({ x = x, y = y }), x, y, U.body) == 0 then
        return x, y, g
      end
    end
  end

  local function appear(field, s, hidden, away)
    local x, y, g = spot(field, s, hidden, away or mod.away)
    if not x then return false end
    local enemies = require("src.scenes.battle").enemies(g)
    local m = leader(enemies)
    if not m then return false end
    local n, dir = #field.objects, random(0, 7)
    field:put(nil, { sprite = figure(m.id), x = x, y = y, dir = dir, open = true })
    local o = field.objects[n + 1]
    if not o then return false end
    o.block = nil
    s.list[#s.list + 1] =
      { o = o, look = LOOK[dir], group = g, enemies = enemies, state = "rest", t = between(mod.rest) }
    return true
  end

  local function most(s) return #s.ground < 12 and 0 or math.min(mod.most, math.ceil(#s.ground / mod.room)) end

  -- The place the player is in now. In a world of several places those of the one before are still there.
  local function here(field)
    local s = field.roaming
    if s and s.map == field.map and s.objects == field.objects then return s end
    local list = {}
    if s and s.world and s.world == field.world then
      local dx, dy = field.world:shift(s.index, field.index)
      for _, r in ipairs(s.list) do
        r.o.x, r.o.y, r.x = r.o.x + dx, r.o.y + dy, nil
        if abs(r.o.x - field.p.x) < FAR and abs(r.o.y - field.p.y) < FAR then
          list[#list + 1], field.objects[#field.objects + 1] = r, r.o
        end
      end
    end
    s = {
      index = field.index,
      map = field.map,
      world = field.world,
      objects = field.objects, -- a new list each time a place is loaded
      list = list,
      cells = {}, -- which of FITS one can stand on; false: none
      ground = {}, -- those with room, in the order in which they are looked at
      at = 1,
      calm = s and s.calm or 0,
      tries = 0, -- to put the first ones somewhere
    }
    field.roaming = s
    return s
  end

  local function fill(field, s)
    if s.at <= #s.ground then return end -- still looking
    local n = most(s)
    if #s.list >= n then
      s.tries = 2 * n -- from now on one that is gone is missed for a while
      return
    end
    if s.tries < 2 * n then -- on arriving: one in each step, out of the picture where there is room
      s.tries = s.tries + 1
      if not appear(field, s, true) then appear(field, s, false, s.tries > n and mod.near or nil) end
      s.wait = between(mod.back)
      return
    end
    s.wait = s.wait - 1
    if s.wait > 0 then return end
    -- a small place can be in the picture as a whole: after a while one comes there all the same
    local missed = s.missed or 0
    if appear(field, s, missed < mod.patient, missed >= 2 * mod.patient and mod.near or nil) then
      s.missed, s.wait = 0, between(mod.back)
    else
      s.missed, s.wait = missed + 1, 60
    end
  end

  -- What they do -----------------------------------------------------------------------------------------------------

  -- One step towards (dx, dy) from here; false when something is in the way
  local function go(field, r, dx, dy, speed)
    local o = r.o
    local vx, vy = pace(dx, dy, speed, LandView.behind(field))
    if vx == 0 and vy == 0 then return false end
    o.walking = Walk.step(field:walls(o), o, vx, vy, U.body)
    local n = sqrt(vx * vx + vy * vy)
    r.look = { vx / n, vy / n }
    o.dir = field.direction(vx, vy, true)
    return o.walking
  end

  local function rest(r)
    r.state, r.t, r.x, r.o.walking = "rest", between(mod.rest), nil, false
  end

  local function sees(field, r)
    local o, p = r.o, field.p
    local dx, dy = p.x - o.x, p.y - o.y
    return sqrt(dx * dx + dy * dy) <= mod.sight and ahead(r.look, dx, dy) >= VIEW and clear(field, o.x, o.y, p.x, p.y)
  end

  -- Somewhere near to stroll to
  local function choose(field, s, r)
    local a, far = random(0, 359) * math.pi / 180, between(mod.stroll)
    local x, y = floor(r.o.x + far * math.cos(a)), floor(r.o.y + far * math.sin(a) / 2)
    local g = good(field, s, x, y) and field:group(x, y)
    if g and g.step and clear(field, r.o.x, r.o.y, x, y) then
      r.state, r.t, r.x, r.y = "stroll", floor(far / mod.walk * 1.5), x, y
    else
      r.t = 10
    end
  end

  local function act(field, s, r)
    local o, p = r.o, field.p
    local dx, dy = p.x - o.x, p.y - o.y
    if abs(dx) > FAR or abs(dy) > FAR then return rest(r) end
    r.t = r.t - 1
    if field.calm then -- a Repel or the like is at work
      if sqrt(dx * dx + dy * dy) < mod.flee then
        if r.state ~= "flee" then
          r.state, field.events.emotes[o] = "flee", nil
        end
        return go(field, r, -dx, -dy, mod.speed)
      elseif r.state ~= "rest" and r.state ~= "stroll" then
        return rest(r)
      end
    elseif r.state == "startled" then
      if r.t <= 0 then
        r.state, r.t = "chase", mod.chase
      end
      return
    elseif r.state == "chase" then
      if r.t > 0 then return go(field, r, dx, dy, mod.speed) end
      r.calm = mod.calm
      return rest(r)
    elseif r.state == "flee" then
      return rest(r)
    elseif s.calm <= 0 and (r.calm or 0) <= 0 and sees(field, r) then
      r.state, r.t, o.walking = "startled", mod.startle, false
      local n = math.max(1, sqrt(dx * dx + dy * dy))
      r.look, o.dir = { dx / n, dy / n }, field.direction(dx, dy, true) or o.dir
      field.events.emotes[o] = { n = Frames.emotes.exclamation, ticks = 0 }
      return
    end
    r.calm = math.max(0, (r.calm or 0) - 1)
    if r.state == "stroll" then
      local x, y = r.x and r.x - o.x or 0, r.x and r.y - o.y or 0
      if r.t <= 0 or not go(field, r, x, y, mod.walk) then rest(r) end
    elseif r.t <= 0 then
      choose(field, s, r)
    end
  end

  -- The meeting ------------------------------------------------------------------------------------------------------

  local function touches(field, o)
    local t = mod.touch
    return abs(o.x - field.p.x) < t.x + math.min(t.most, math.max(t.x, o.w)) and abs(o.y - field.p.y) < t.y
  end

  -- Who begins: the one who runs into the back of the other. nil: nobody is surprised
  local function first(field, r)
    local dx, dy = field.p.x - r.o.x, field.p.y - r.o.y
    local ours, theirs = ahead(LOOK[field.dir % 8], -dx, -dy), ahead(r.look, dx, dy)
    if theirs > 0 and ours <= -BEHIND then return "enemies" end
    if ours > 0 and theirs <= -BEHIND then return "team" end
  end

  local function meet(field, s, i)
    local r = s.list[i]
    local met = { group = r.group, enemies = r.enemies, first = first(field, r) }
    remove(field, s, i)
    s.calm, s.wait = mod.calm, between(mod.back)
    for _, other in ipairs(s.list) do
      field.events.emotes[other.o] = nil
      rest(other)
    end
    return field:meet(met)
  end

  -- A scene in which somebody is sent about or the view moves: they would stand in the picture
  local function staged(field)
    local e = field.events
    return (field.p.hidden or field.look or field.glide or e.moves[0] or e.moves.camera or e.dark > 0) and true or false
  end

  add.hook("tick", function(state, _, field)
    local s = here(field)
    search(field, s)
    if field.events.busy then
      s.staged = s.staged or staged(field)
      for _, r in ipairs(s.list) do
        r.o.walking, r.o.hidden = false, s.staged or nil
      end
      return false
    end
    if s.staged then
      s.staged = false
      for _, r in ipairs(s.list) do
        r.o.hidden = nil
      end
    end
    if #state.party == 0 then return false end
    s.calm = math.max(0, s.calm - 1)
    fill(field, s)
    for i = #s.list, 1, -1 do
      local r = s.list[i]
      act(field, s, r)
      if s.calm <= 0 and not field.calm and touches(field, r.o) then return meet(field, s, i) end
    end
    return false
  end)

  add.hook("seen", function(_, _, field)
    local g = field:group()
    return g ~= nil and visible(g)
  end)
end
