-- The mod "Boss Rematch", see data/mods/rematch/mod.lua. When a day passes on the farm, a beaten boss of an area the
-- travel gate leads to waits in its old place until it is beaten again. Never where the story has something going on:
-- the script of the place is run on a copy of the game first (src/ghost.lua). Which boss it is and what it becomes
-- follows from the seed of the playthrough.
-- Kept in the save: { days, wins = { [boss] = victories in rematches }, grown = { [boss] = what it has become },
-- now = { boss, ... } }, a boss is "<species>@<place>".
local Ghost = require("src.ghost")
local Grown = require("src.grown")
local Numbers = require("src.modding.numbers")
local Seed = require("src.seed")
local St = require("src.state")
local Union = require("src.union")
local Rules = require("data.rules")
local T = require("src.lang").text
local HELLO = { "rematch.hello.1", "rematch.hello.2", "rematch.hello.3" }
local LONG = 3000 -- requests of a script, then it is taken to have no end

-- { species, area, flag of the gate, place, x, y, x and y beside it, flag of the victory, members, their
-- places, battlefield, tune }
local function read(list)
  local out = {}
  for i, l in ipairs(list) do
    local b = {
      species = l[1],
      area = l[2],
      gate = l[3],
      map = l[4],
      spots = { { l[5], l[6] }, { l[7], l[8] } },
      won = l[9],
      members = l[10],
      places = l[11],
      background = l[12],
      music = l[13],
    }
    b.key = b.species .. "@" .. b.map
    out[i], out[b.key] = b, b
  end
  return out
end

-- Where there is room for the boss: in its old place or beside it, where after the story often a machine stands. nil
-- when both are taken, or when it is there anyway
local function spot(host, content, b, near)
  for _, at in ipairs(b.spots) do
    local free = true
    for s, o in pairs(host.slots) do
      if s >= 4 and not o.hidden then
        if o.sprite == content.species[b.species].walker then return nil end
        free = free and not (math.abs(o.x - at[1]) <= near[1] and math.abs(o.y - at[2]) <= near[2])
      end
    end
    if free then return at end
  end
end

-- Lets the script go on until the player could walk. Returns "idle", or what it does instead: "battle", "map", "stop";
-- and whether anybody spoke
local function play(script, answer)
  local said = false
  for _ = 1, LONG do
    local q = script:resume(answer)
    answer = q.type == "choice" and 0 or nil
    said = said or q.type == "say" or q.type == "choice"
    if q.type == "idle" or q.type == "battle" or q.type == "map" or q.type == "stop" then return q.type, said end
  end
  return "stop", said
end

-- Where b can wait, { x, y }; nil while something of the story goes on in its place: a quest in the area, a scene on
-- arriving or on walking about, or somebody to fight.
local function room(state, content, b, near)
  local quest = content.union and Union.active(state, content)
  if quest and quest.area == b.area then return nil end
  local function arrive()
    local entrance
    for k in pairs(content.maps.info(b.map).triggers) do
      if (not entrance or k < entrance) and content.maps.arrival(b.map, k, state.flags) then entrance = k end
    end
    local script, host = Ghost.begin(content, Ghost.world(state), b.map, entrance or -1)
    local what, said = play(script)
    return script, host, what, said
  end
  local script, host, what, said = arrive()
  local at = what == "idle" and not said and spot(host, content, b, near)
  if not at then return nil end
  local events = {}
  for k, t in pairs(host.triggers) do
    events[#events + 1] = { k, not t.button } -- those with a button are valves and the like, which only say how they are
  end
  for s, o in pairs(host.slots) do
    if s >= 4 and s <= 47 and not o.hidden then events[#events + 1] = { (script.TALK or 100) + s, false } end
  end
  for _, e in ipairs(events) do
    script = arrive()
    if not script.answers or script:answers(e[1]) then
      what, said = play(script, e[1])
      if what == "battle" or e[2] and said then return nil end
    end
  end
  return at
end

return function(add)
  local content, mod = add.content, add.mod
  local bosses = read(require(mod.bosses[content.game.id]))

  -- What the save holds, which may be damaged
  local function data(state)
    local r = add.data(state)
    r.days = type(r.days) == "number" and r.days or 0
    r.wins = type(r.wins) == "table" and r.wins or {}
    r.grown = type(r.grown) == "table" and r.grown or {}
    local now = {}
    for _, key in ipairs(type(r.now) == "table" and r.now or {}) do
      if bosses[key] and #now < mod.most then now[#now + 1] = key end
    end
    r.now = now
    return r
  end
  local function wins(state, b)
    local n = data(state).wins[b.key]
    return type(n) == "number" and n >= 0 and math.floor(n) or 0
  end

  local function free(state, b)
    local ok, at = pcall(room, state, content, b, mod.near)
    return ok and at or nil
  end

  -- A beaten boss that could come back now, by the seed; nil: none. In an area without another one, and not where the
  -- player is. why: what else it depends on
  local function choose(state, why)
    local r, list, used = data(state), {}, {}
    for _, key in ipairs(r.now) do
      used[bosses[key].area] = true
    end
    for _, b in ipairs(bosses) do
      local open = state.flags[b.won] and state.flags[b.gate] and not used[b.area] and state.map ~= b.map
      if open and content.maps.info(b.map) then list[#list + 1] = b end
    end
    while #list > 0 do
      local n = Seed.number(state, #list, "rematch", r.days, why, #list)
      if free(state, list[n]) then return list[n] end
      table.remove(list, n)
    end
  end

  -- The story has come to the place of number i of those that wait: another one takes its turn elsewhere
  local function move(state, i)
    local r = data(state)
    local key = table.remove(r.now, i)
    local other = choose(state, key)
    if other then table.insert(r.now, i, other.key) end
  end

  -- What it has become: { id, step = digivolutions so far, at = victories by then, level = the one it had then }. The save
  -- has the name of a form that a mod brought (Numbers.key). While that mod is off the boss is as it was at first, and
  -- `waits` says that its form comes back.
  local function form(state, b)
    local g = data(state).grown[b.key]
    local id, waits = type(g) == "table" and g.id, nil
    if id and type(g.step) == "number" and type(g.at) == "number" and type(g.level) == "number" then
      local number = Numbers.number("species", id)
      -- a bare number of a mod, from an older version, may mean another Digimon by now
      local good = g.at <= wins(state, b) and not Numbers.isOurs(id)
      if good and content.species[number] then return { id = number, step = g.step, at = g.at, level = g.level } end
      waits = good and Numbers.isName(id)
    end
    return { id = b.species, step = 0, at = 0, level = content.species[b.species].wild.level, waits = waits }
  end
  -- The level it has in its next rematch
  local function level(state, b)
    local f = form(state, b)
    return math.min(99, f.level + mod.levels * (wins(state, b) + 1 - f.at))
  end

  -- Has the story come so far that such a form is nothing special? As many beaten bosses as mod.common says are on its
  -- stage or above, and as many on the level it needs.
  local function common(state, id)
    local stage, needs, high, strong = Grown.stage(content, id), Grown.needs(content, id) or 0, 0, 0
    for _, b in ipairs(bosses) do
      if state.flags[b.won] then
        if Grown.stage(content, Grown.kind(content, b.species)) >= stage then high = high + 1 end
        if content.species[b.species].wild.level >= needs then strong = strong + 1 end
      end
    end
    local want = mod.common[stage] or 0
    return high >= want and strong >= want
  end

  -- When it comes back: it goes one step further when it has lost `grows` times in its form and the story is so far. The
  -- seed decides which way, also when that one has to wait.
  local function grow(state, b)
    local f, n = form(state, b), wins(state, b)
    if f.waits or n - f.at < mod.grows then return end
    local ahead, least = {}, math.huge
    for _, l in ipairs(Grown.later(content, f.id)) do
      if l.steps < least then
        ahead, least = {}, l.steps
      end
      if l.steps == least then ahead[#ahead + 1] = l.id end
    end
    local to = Seed.pick(state, ahead, "rematch", b.key, f.step + 1)
    if not to or not common(state, to) then return end
    -- its next rematch is at least on the level at which one can get this form
    local had = math.max(f.level + mod.levels * (n - f.at), (Grown.needs(content, to) or 0) - mod.levels)
    data(state).grown[b.key] = { id = Numbers.key(to), step = f.step + 1, at = n, level = had }
  end

  add.hook("day", function(state)
    local r = data(state)
    r.days = r.days + 1
    local b = #r.now < mod.most and choose(state, "day")
    if b then r.now[#r.now + 1] = b.key end
  end)

  add.hook("areas", function(state, _, areas)
    local r = data(state)
    for i = #r.now, 1, -1 do
      if not free(state, bosses[r.now[i]]) then move(state, i) end
    end
    for _, key in ipairs(r.now) do
      for _, a in ipairs(areas) do
        if a.k == bosses[key].area then a.boss = true end
      end
    end
  end)

  add.hook("enemies", function(state, _, wild, enemies, rng)
    local b = wild.mod and wild.mod.rematch
    if not b then return end
    local n, to = wins(state, b), form(state, b).id
    local share = mod.stronger ^ (n + 1)
    local more = mod.levels * (n + 1)
    local function strong(id, record)
      local own = content.species[id].wild
      return Grown.stronger(record or Grown.level(content, own, own.level + more), share, true)
    end
    for i, m in ipairs(enemies) do
      for place, part in pairs(m.parts or {}) do
        m.parts[place] = St.newWild(content, part.id, Rules.wildLevels, rng, strong(part.id))
      end
      if m.id == b.species and to ~= b.species then
        local record = Grown.record(content, m.id, to, level(state, b))
        enemies[i] = St.newWild(content, to, Rules.wildLevels, rng, strong(to, record))
      else
        enemies[i] = St.newWild(content, m.id, Rules.wildLevels, rng, strong(m.id))
      end
    end
  end)

  local function talk(state, field, b, id)
    local n, events, slot = wins(state, b), field.events, mod.slot
    local name = content.species[id].name
    local who = { slot = slot, name = name, mon = id }
    local boss = field.slots[slot]
    boss.dir = field.direction(field.p.x - boss.x, field.p.y - boss.y, true)
    local words = T(Seed.pick(state, HELLO, "rematch", b.key, "hello"))
    if n > 0 then words = T("rematch.again") end
    if n > 0 and n == form(state, b).at and id ~= b.species then
      words = T("rematch.grown", content.species[b.species].name, name)
    end
    local function won()
      local r = data(state)
      r.wins[b.key] = n + 1
      for i = #r.now, 1, -1 do
        if r.now[i] == b.key then table.remove(r.now, i) end
      end
      events:ask(T("rematch.beaten"), nil, function() field:put(slot, nil) end, who)
    end
    events:ask(words, { T("rematch.yes"), T("rematch.no") }, function(answer)
      if answer ~= 0 then return end
      events.busy = true
      local alone = id ~= b.species -- what it has become has no parts, but whoever fought at its side still does
      local members, places = {}, {}
      for i, m in ipairs(b.members) do
        if not (alone and content.species[m].partOf == b.species) then
          members[#members + 1], places[#places + 1] = m, b.places[i]
        end
      end
      events:battle({
        members = members,
        places = places,
        background = b.background,
        music = b.music,
        mod = { rematch = b },
      }, won)
    end, who)
  end

  add.hook("place", function(state, _, field)
    if field.slots[mod.slot] then return end
    local r = data(state)
    for i = #r.now, 1, -1 do
      local b = bosses[r.now[i]]
      if b.map == field.index then
        local at = free(state, b)
        if not at then return move(state, i) end
        grow(state, b)
        local id = form(state, b).id
        local sprite = content.species[id].walker or content.species[b.species].walker
        field:put(mod.slot, { sprite = sprite, x = at[1], y = at[2], open = true })
        local boss = field.slots[mod.slot]
        if boss then
          boss.reach = mod.reach
          boss.talk = function() talk(state, field, b, id) end
        end
        return
      end
    end
  end)
end
