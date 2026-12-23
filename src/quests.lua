-- Rules for the favours Digimon on the farm ask for. Records: content.quests, see src/rom/quests.lua.
-- One can be accepted at a time. The story flags keep what is known, accepted and done; the Digimon that asked has m.favor.
local Rules = require("data.rules")
local Items = require("src.items")
local Q = {}

local function cfg(content) return content.game.quests end
local function lists(state) return { state.party, state.reserve or {}, state.farm or {} } end
local function each(state, f) for _, l in ipairs(lists(state)) do for _, m in ipairs(l) do f(m) end end end

function Q.has(state, content, kind, id) return state.flags[cfg(content).flags[kind] + id] == true end

-- The accepted quest, or nil.
function Q.active(state, content)
  for id = 0, cfg(content).count - 1 do if Q.has(state, content, "accepted", id) then return content.quests[id] end end
end

function Q.count(state, content)
  local n = 0
  for id = 0, cfg(content).count - 1 do if Q.has(state, content, "done", id) then n = n + 1 end end
  return n
end

function Q.stage(content, species)
  for _, s in ipairs(content.game.stages or cfg(content) and cfg(content).stages or {}) do if species < s[1] then return s[2] end end
  return 0
end

-- Is m what a selector asks for? loose: stage 5 counts as 3, which the game does for allies only.
function Q.is(content, m, of, loose)
  if not of then return true end
  if of.species then return m.id == of.species end
  if of.personality then return m.personality == of.personality end
  if of.race then
    local sp = content.species[m.id]
    return (sp.base and sp.base.race or sp.race) == of.race
  end
  local s, want = Q.stage(content, m.id), of.stage
  if loose then s, want = s == 5 and 3 or s, want == 5 and 3 or want end
  return s == want
end

local function bitSet(mask, n) return math.floor(mask / 2 ^ n) % 2 == 1 end

-- The highest level and the most Digimon there have been so far; the original remembers them, so going back to a lower level closes no quest.
function Q.best(state)
  local b = state.best or { level = 0, owned = 0 }
  local owned = 0
  each(state, function(o) owned = owned + 1; if o.level > b.level then b.level = o.level end end)
  b.owned = math.max(b.owned, owned)
  state.best = b
  return b
end

-- How many species the player has met, in any battle, or had. Scan data goes away when it is made into a Digimon, this does not (World DS 0x020A0F1C,
-- 0x020A0F58; Dawn 0x0203315C). Saves from before this was kept have the scan data and what was owned. In World DS some species are there
-- twice, for bosses, with the same figure on the map; the first one counts (0x020A31E8).
local firsts = setmetatable({}, { __mode = "k" })          -- content -> { [walker] = species }: asked for often, in each picture of the farm
local function first(content, id)
  local walker = content.species[id].walker
  if not content.game.save.twins or not walker then return id end
  local own = firsts[content]
  if not own then
    own = {}
    for i = content.count - 1, 0, -1 do local sp = content.species[i]; if sp and sp.walker then own[sp.walker] = i end end
    firsts[content] = own
  end
  return own[walker] or id
end
function Q.meet(state, content, id)
  local save, sp = content.game.save, content.species[id]
  if save and save.met and sp and sp.listed ~= false then state.flags[save.met + first(content, id)] = true end
end
function Q.met(state, content)
  local save, n = content.game.save, 0
  for id = 0, content.count - 1 do
    local sp = content.species[id]
    if sp and sp.listed ~= false and (state.scan and (state.scan[id] or 0) > 0 or state.owned and state.owned[id]) then Q.meet(state, content, id) end
  end
  for id = 0, save and save.met and content.count - 1 or -1 do if state.flags[save.met + id] then n = n + 1 end end
  return n
end

-- Would m ask for this now? Returns true, or false and which condition fails first: "finished", "busy", or the name in needs.
function Q.meets(state, content, q, m)
  local n = q.needs
  if Q.has(state, content, "done", q.id) then return false, "finished" end
  if Q.active(state, content) then return false, "busy" end
  if (state.rank or 0) < n.rank then return false, "rank" end
  if (state.points or 0) < n.points then return false, "points" end
  if not Q.is(content, m, n.who) then return false, "who" end
  -- Whoever is on no farm has neither its ground nor its goods; without farms (games not decoded so far) every ground will do.
  local farm = m.farm and state.farms and state.farms[m.farm] or {}
  if farm.type and not bitSet(n.farmTypes, farm.type) then return false, "farmTypes" end
  if n.goods then
    local there = false
    for _, g in ipairs(state.goods or {}) do there = there or g.farm == m.farm and m.farm ~= nil and g.kind == n.goods end
    if not there then return false, "goods" end
  end
  local allies, best = 0, Q.best(state)
  each(state, function(o)
    if n.allies and Q.is(content, o, n.allies.of, true) then allies = allies + 1 end
  end)
  if n.allies and (n.allies.none and allies > 0 or n.allies.count and allies < n.allies.count) then return false, "allies" end
  if best.level < n.level then return false, "level" end
  if best.owned < n.most then return false, "most" end
  if n.seen > 0 and Q.met(state, content) < n.seen then return false, "seen" end
  if Q.count(state, content) < n.done then return false, "done" end
  if (state.time or 0) / 3600 < n.hours then return false, "hours" end
  if n.personalities ~= 255 and not bitSet(n.personalities, m.personality or 0) then return false, "personalities" end
  for f, wanted in pairs(n.flags) do if (state.flags[f] == true) ~= wanted then return false, "flags" end end
  return true
end

-- What m would ask for: a quest, or nil. For a sign over its head.
function Q.offer(state, content, m)
  if m.favor or not content.quests then return nil end
  for id = 0, cfg(content).count - 1 do
    -- The last one is not asked for on the farm: the story starts it.
    if content.quests[id].ready and Q.meets(state, content, content.quests[id], m) then return content.quests[id] end
  end
end

-- Keep the flags up to date that depend on scan data or on who is on the farm. Call when either may have changed.
function Q.refresh(state, content)
  local q = content.quests and Q.active(state, content)
  local p = q and cfg(content).progress[q.id]
  if not p or p.trained then return end
  local ok = false
  if p.scan then ok = (state.scan[p.species] or 0) >= p.scan
  else for _, m in ipairs(state.farm or {}) do ok = ok or m.id == p.species end end
  for _, f in ipairs(p.flags) do state.flags[f] = ok or nil end
end

-- The Digimon that asked has trained.
function Q.trained(state, content, m)
  local q = content.quests and Q.active(state, content)
  local p = q and cfg(content).progress[q.id]
  if p and p.trained and m.favor then for _, f in ipairs(p.flags) do state.flags[f] = true end end
end

-- Can the Digimon be told that it is done?
function Q.ready(state, q) return q.ready ~= nil and state.flags[q.ready] == true end

-- For the quest list, in the order of the original: accepted, known, unknown, done.
-- Rows: { quest, state = "active" | "known" | "unknown" | "done", ready, locked = rank it takes to learn more or nil }.
-- The original hides the title and the text of unknown ones, and shows their conditions only when they are not locked.
function Q.list(state, content)
  local groups, active = { active = {}, known = {}, unknown = {}, done = {} }, Q.active(state, content)
  for id = 0, cfg(content).count - 1 do
    local q = content.quests[id]
    local kind = q == active and "active" or Q.has(state, content, "done", id) and "done" or Q.has(state, content, "known", id) and "known" or "unknown"
    local g = groups[kind]
    g[#g + 1] = { quest = q, state = kind, ready = kind == "active" and Q.ready(state, q),
      locked = kind == "unknown" and (state.rank or 0) < q.needs.rank and q.needs.rank or nil }
  end
  local out = {}
  for _, k in ipairs({ "active", "known", "unknown", "done" }) do for _, row in ipairs(groups[k]) do out[#out + 1] = row end end
  return out
end

-- Talking on the farm. Returns a script to run like those of the maps (requests say, choice, wait, stop), or nil when m has
-- nothing to do with quests now. After "stop" call Q.finish.
function Q.talk(state, content, m, host)
  if not (content.quests and content.maps and content.maps.script) then return nil end
  if Q.active(state, content) and not m.favor then return nil end
  Q.refresh(state, content)
  local s = content.maps.script(cfg(content).script, state, host, {
    mon = function() return m end,
    talkFile = function(quest)
      local t = cfg(content).talk
      return t.first + t.personality * (m.personality or 0) + math.floor(quest / t.quests)
    end,
    meets = function(quest) return (Q.meets(state, content, content.quests[quest], m)) end,
  })
  if s then s.inserts[0] = m.name end
  return s
end

-- What m says when it asks for nothing; see src/chat.lua. nil when the game has no such talk.
function Q.chat(state, content, m)
  local s = content.maps and content.maps.script and cfg(content).script and content.maps.script(cfg(content).script, state, {}, {})
  return s and require("src.chat").talk(state, content, m, s.env.text)
end

-- What came of the talk: "accepted", "declined", "done" (with the reward, already given), "dropped" or nil.
function Q.finish(state, content, m)
  local r = state.vars[cfg(content).result]
  state.vars[cfg(content).result] = nil
  if r == 1 then
    local q = Q.active(state, content)
    m.favor = true
    if q then state.flags[cfg(content).flags.known + q.id] = true; m.favorQuest = q.id end
    return "accepted"
  elseif r == 2 then return "declined"
  elseif r == 3 then
    local q = content.quests[m.favorQuest or -1]
    m.favor, m.favorQuest = nil, nil
    if not q then return "done" end
    local w = q.reward
    Items.points(state, w.points)
    Items.pay(state, w.money)
    if w.item then Items.add(state, content, w.item) end
    m.loyalty = math.min(100, (m.loyalty or 0) + w.friendship)
    return "done", w
  elseif r == 4 then m.favor, m.favorQuest = nil, nil; return "dropped" end
end

return Q
