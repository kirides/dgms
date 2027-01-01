-- Rules for the favours Digimon on the farm ask for. Records: content.quests, see src/rom/quests.lua.
-- One can be accepted at a time. The story flags keep what is known, accepted and done; the Digimon that asked has
-- m.favor.
local Items = require("src.items")
local Typed = require("src.typed")
local Q = {}

local function cfg(content) return content.game.quests end
local function lists(state) return { state.party, state.reserve or {}, state.farm or {} } end
local function each(state, f)
  for _, l in ipairs(lists(state)) do
    for _, m in ipairs(l) do
      f(m)
    end
  end
end

function Q.has(state, content, kind, id) return state.flags[cfg(content).flags[kind] + id] == true end

-- The accepted quest, or nil.
function Q.active(state, content)
  for id = 0, cfg(content).count - 1 do
    if Q.has(state, content, "accepted", id) then return content.quests[id] end
  end
end

function Q.count(state, content)
  local n = 0
  for id = 0, cfg(content).count - 1 do
    if Q.has(state, content, "done", id) then n = n + 1 end
  end
  return n
end

function Q.stage(content, species)
  local sp = content.species and content.species[species]
  if content.game.ownStages then return sp and sp.base and sp.base.stage or 0 end -- each species says it itself
  if sp and sp.stage then return sp.stage end -- one that a mod added
  for _, s in ipairs(content.game.stages or cfg(content) and cfg(content).stages or {}) do
    if species < s[1] then return s[2] end
  end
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
  if loose then
    s, want = s == 5 and 3 or s, want == 5 and 3 or want
  end
  return s == want
end

local function bitSet(mask, n) return math.floor(mask / 2 ^ n) % 2 == 1 end

-- The highest level and the most Digimon there have been so far; the original remembers them, so going back to a lower
-- level closes no quest.
function Q.best(state)
  local b = state.best or { level = 0, owned = 0 }
  local owned = 0
  each(state, function(o)
    owned = owned + 1
    if o.level > b.level then b.level = o.level end
  end)
  b.owned = math.max(b.owned, owned)
  state.best = b
  return b
end

-- How many species the player has met, in any battle, or had. Scan data goes away when it is made into a Digimon, this
-- does not (World DS 0x020A0F1C, 0x020A0F58; Dawn 0x0203315C). Saves from before this was kept have the scan data and
-- what was owned. In World DS some species are there twice, for bosses, with the same figure on the map; the first one
-- counts (0x020A31E8).
-- content -> { [walker] = species }: asked for often, in each picture of the farm
local firsts = setmetatable({}, { __mode = "k" })
local function first(content, id)
  local walker = content.species[id].walker
  if not (content.game.save and content.game.save.twins) or not walker then return id end
  local own = firsts[content]
  if not own then
    own = {}
    for i = content.count - 1, 0, -1 do
      local sp = content.species[i]
      if sp and sp.walker then own[sp.walker] = i end
    end
    firsts[content] = own
  end
  return own[walker] or id
end

local function never(save, id) return save.neverMet and id >= save.neverMet[1] and id <= save.neverMet[2] end

function Q.meet(state, content, id)
  local save, sp = content.game.save, content.species[id]
  if id >= content.count or not (save and save.met) then -- one that a mod added has no flag
    state.met = state.met or {}
    state.met[id] = true
    return
  end
  if never(save, id) then return end
  if sp and sp.listed ~= false then state.flags[save.met + first(content, id)] = true end
end

-- One more of a species was met (what = "seen") or defeated ("beaten"), up to 999, for the page with the scan data
-- (World DS 0x020A0684 and 0x020A05E4, Dawn 0x02033A08 and 0x02033A94). A boss counts as one of its
-- kind.
function Q.tally(state, content, what, id)
  local sp = content.species[id]
  if sp and sp.of then
    id = sp.of
  elseif sp and sp.listed == false and id < content.count then
    id = first(content, id)
  end
  state[what] = state[what] or {}
  state[what][id] = math.min(999, (state[what][id] or 0) + 1)
end

-- { met, defeated } of a species; one that was had or gave scan data was met at least once
function Q.tallied(state, id)
  local known = state.owned and state.owned[id] or state.met and state.met[id] or (state.scan[id] or 0) > 0
  local seen, beaten = state.seen and state.seen[id] or 0, state.beaten and state.beaten[id] or 0
  return math.max(known and 1 or 0, seen), beaten
end

-- What "Tamer Info" counts: how much of the DigiDex and of the quests is done, in tenths of a percent, how many were
-- defeated, the most damage at once and the highest level (World DS 0x0227C9D8, Dawn 0x022920EC)
function Q.record(state, content)
  local rows, _, had = Q.gallery(state, content)
  local best, beaten, all, done = Q.best(state), 0, 0, 0
  for _, g in ipairs(rows) do
    beaten = beaten + (state.beaten and state.beaten[g.id] or 0)
  end
  for id = 0, content.quests and cfg(content).count - 1 or -1 do
    all = all + 1
    if Q.has(state, content, "done", id) then done = done + 1 end
  end
  for id = 0, content.union and #content.union or -1 do
    local q = content.union[id]
    if q.kind < 5 then -- those of the other city do not count
      all = all + 1
      if q.flags.done and state.flags[q.flags.done] then done = done + 1 end
    end
  end
  return {
    dex = #rows > 0 and math.floor(had * 1000 / #rows) or 0,
    quests = all > 0 and math.floor(done * 1000 / all) or 0,
    beaten = math.min(99999, beaten),
    damage = best.damage or 0,
    level = best.level,
  }
end

-- The most damage at once that one of the team has done, up to 9999
function Q.struck(state, n)
  local best = Q.best(state)
  best.damage = math.min(9999, math.max(best.damage or 0, n))
end

function Q.met(state, content)
  local save, n = content.game.save, 0
  each(state, function(m) -- whoever is in the team was had, also when it changes or leaves later (Dawn 0x020330B8)
    if m.egg then return end -- nobody knows yet what is in there
    state.owned = state.owned or {}
    state.owned[m.id] = true
  end)
  for id = 0, content.count - 1 do
    local sp = content.species[id]
    if sp and sp.listed ~= false and (state.scan and (state.scan[id] or 0) > 0 or state.owned and state.owned[id]) then
      Q.meet(state, content, id)
    end
  end
  for id = 0, save and save.met and content.count - 1 or -1 do
    if state.flags[save.met + id] and not never(save, id) then n = n + 1 end -- older saves of ours have such flags
  end
  return n
end

-- The DigiDex as the originals fill it (World DS overlay 6, 0x02299A90; Dawn overlay 7, 0x022A2B94). A byte of the
-- species says whether it is in there at all; its number is its place among those that are. One that was neither met
-- nor had keeps its row, but is not named. Returns { { id, number, met, had }, ... }, how many were met (as in the
-- original with the bosses of World DS that have no row) and how many the player had.
function Q.gallery(state, content)
  local rows, had = {}, 0
  local met = Q.met(state, content) -- notes those met and had, too
  local own = {}
  for id in pairs(state.owned or {}) do
    if content.species[id] then own[id < content.count and first(content, id) or id] = true end
  end
  local save, more = content.game.save, content.more or {} -- more: the species that mods added
  for n = 0, content.count + #more - 1 do
    local id = more[n - content.count + 1] or n
    local sp = content.species[id]
    local listed = sp.listed
    if listed == nil and sp.base then listed = sp.base.listed end
    if listed == nil then listed = sp.dex ~= nil end -- the demo
    if listed and sp.name ~= "" then
      local flag = id < content.count and save and save.met and state.flags[save.met + id]
      local row = { id = id, number = #rows + 1, had = own[id] or false }
      row.met = row.had or flag or state.met and state.met[id] or (state.scan[id] or 0) > 0 or false
      rows[#rows + 1] = row
      had = had + (row.had and 1 or 0)
      if row.met and not flag then met = met + 1 end -- one of a mod
    end
  end
  return rows, math.min(met, #rows), had
end

-- May someone on a farm of this type ask for it? The mask goes by the kind of ground, not by the number of the type.
function Q.suits(content, q, farmType)
  local t = content.farm and content.farm.types[farmType]
  return bitSet(q.needs.farmTypes, t and t.ground or farmType)
end

-- Would m ask for this now? Returns true, or false and which condition fails first: "finished", "busy", or the name in
-- needs. known: what holds for all quests at once, for those who ask for many: { free = no quest is accepted, done = how
-- many are done, once it was counted }
function Q.meets(state, content, q, m, known)
  local n = q.needs
  if m.egg then return false, "who" end -- 0x0208B40C
  if Q.has(state, content, "done", q.id) then return false, "finished" end
  if not (known and known.free) and Q.active(state, content) then return false, "busy" end
  if (state.rank or 0) < n.rank then return false, "rank" end
  if (state.points or 0) < n.points then return false, "points" end
  if not Q.is(content, m, n.who) then return false, "who" end
  -- Whoever is on no farm has neither its ground nor its goods; without farms (games not decoded so far) every ground
  -- will do.
  local farm = m.farm and state.farms and state.farms[m.farm] or {}
  if farm.type and not Q.suits(content, q, farm.type) then return false, "farmTypes" end
  if n.goods then
    local there = false
    for _, g in ipairs(state.goods or {}) do
      there = there or g.farm == m.farm and m.farm ~= nil and g.kind == n.goods
    end
    if not there then return false, "goods" end
  end
  local allies, best = 0, Q.best(state)
  each(state, function(o)
    if n.allies and Q.is(content, o, n.allies.of, true) then allies = allies + 1 end
  end)
  if n.allies and (n.allies.none and allies > 0 or n.allies.count and allies < n.allies.count) then
    return false, "allies"
  end
  if best.level < n.level then return false, "level" end
  if best.owned < n.most then return false, "most" end
  if n.seen > 0 and Q.met(state, content) < n.seen then return false, "seen" end
  local done = known and known.done or Q.count(state, content)
  if known then known.done = done end
  if done < n.done then return false, "done" end
  if (state.time or 0) / 3600 < n.hours then return false, "hours" end
  if n.personalities ~= 255 and not bitSet(n.personalities, m.personality or 0) then return false, "personalities" end
  for f, wanted in pairs(n.flags) do
    if (state.flags[f] == true) ~= wanted then return false, "flags" end
  end
  return true
end

-- What m would ask for: a quest, or nil. For a sign over its head.
function Q.offer(state, content, m)
  if m.favor or not content.quests or Q.active(state, content) then return nil end
  local known = { free = true }
  for id = 0, cfg(content).count - 1 do
    -- The last one is not asked for on the farm: the story starts it.
    if content.quests[id].ready and Q.meets(state, content, content.quests[id], m, known) then return content.quests[id] end
  end
end

-- Keep the flags up to date that depend on scan data or on who is on the farm. Call when either may have changed.
function Q.refresh(state, content)
  local q = content.quests and Q.active(state, content)
  local p = q and cfg(content).progress[q.id]
  if not p or p.trained then return end
  local ok = false
  if p.scan then
    ok = (state.scan[p.species] or 0) >= p.scan
  else
    for _, m in ipairs(state.farm or {}) do
      ok = ok or m.id == p.species
    end
  end
  for _, f in ipairs(p.flags) do
    state.flags[f] = ok or nil
  end
end

-- The Digimon that asked has trained with success.
function Q.trained(state, content, m)
  local q = content.quests and Q.active(state, content)
  local p = q and cfg(content).progress[q.id]
  if p and p.trained and m.favor then
    for _, f in ipairs(p.flags) do
      state.flags[f] = true
    end
  end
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
    local kind = q == active and "active"
      or Q.has(state, content, "done", id) and "done"
      or Q.has(state, content, "known", id) and "known"
      or "unknown"
    local g = groups[kind]
    g[#g + 1] = {
      quest = q,
      state = kind,
      ready = kind == "active" and Q.ready(state, q),
      locked = kind == "unknown" and (state.rank or 0) < q.needs.rank and q.needs.rank or nil,
    }
  end
  local out = {}
  for _, k in ipairs({ "active", "known", "unknown", "done" }) do
    for _, row in ipairs(groups[k]) do
      out[#out + 1] = row
    end
  end
  return out
end

-- Talking on the farm. Returns a script to run like those of the maps (requests say, choice, wait, stop), or nil when m
-- has nothing to do with quests now. After "stop" call Q.finish.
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
  if s then s.inserts[0] = Typed.mon(content, m) end
  return s
end

-- What m says when it asks for nothing; see src/chat.lua. nil when the game has no such talk.
function Q.chat(state, content, m)
  local s = content.maps
    and content.maps.script
    and cfg(content).script
    and content.maps.script(cfg(content).script, state, {}, {})
  return s and require("src.chat").talk(state, content, m, s.env.text)
end

-- What came of the talk: "accepted", "declined", "done" (with the reward, already given), "dropped" or nil.
function Q.finish(state, content, m)
  local r = state.vars[cfg(content).result]
  state.vars[cfg(content).result] = nil
  if r == 1 then
    local q = Q.active(state, content)
    m.favor = true
    if q then
      state.flags[cfg(content).flags.known + q.id] = true
      m.favorQuest = q.id
    end
    return "accepted"
  elseif r == 2 then
    return "declined"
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
  elseif r == 4 then
    m.favor, m.favorQuest = nil, nil
    return "dropped"
  end
end

return Q
