-- Rules for the quests of the Tamer Unions (Dawn and Dusk). Records: content.union, see src/rom/dwquests.lua. The rules
-- follow 0x021FA9A8 (begin), 0x021FAB4C (cancel), 0x021FABAC (finish), 0x021FBE2C and 0x021FBF40 (who may ask) and
-- 0x021FDF48 (the reward) of Dawn. One can be on at a time: state.vars.quest, -1 for none.
local Items = require("src.items")
local N = {}

local function cfg(content) return content.game.union end
local function has(state, f) return f == nil or state.flags[f] == true end -- no flag asked for: fine
local function put(state, f, on)
  if f then state.flags[f] = on or nil end
end

function N.active(state, content) return content.union and content.union[state.vars.quest or -1] end

-- The doors and people that change with the quests: `now` holds for this quest, the same flag + step for good.
local function restore(state, l)
  for f = l.from, l.from + l.count - 1 do
    put(state, f, state.flags[f + l.step] == true)
  end
end

function N.new(state, content)
  local l = cfg(content).looks
  for _, f in ipairs(content.union.first) do
    state.flags[f], state.flags[f + l.step] = true, true
  end
end

function N.isMain(content, q)
  for _, k in ipairs(cfg(content).main) do
    if q.kind == k then return true end
  end
  return false
end

local function clear(state, content, q)
  -- The groups of species have ten flags in a row; those of the unions belong to the story and stay.
  if not N.isMain(content, q) then
    for i = 0, 9 do
      put(state, q.flags.started and q.flags.started + i, false)
    end
  end
  for _, name in ipairs({ "started", "met", "got", "ready", "done" }) do
    put(state, q.flags[name], false)
  end
  for _, id in ipairs(q.takes) do
    state.items[id] = nil
  end
end

function N.begin(state, content, id)
  local q = content.union[id]
  state.vars.quest = id
  restore(state, cfg(content).looks)
  for _, l in ipairs(q.looks) do
    put(state, l[1], l[2])
  end
  clear(state, content, q)
  put(state, q.flags.started, true)
end

local function drop(state, content, q)
  if q.area then put(state, cfg(content).open + q.area, false) end
  restore(state, cfg(content).looks)
  clear(state, content, q)
  state.vars.quest = -1
end

-- Give it up. The story's quests can't be.
function N.cancel(state, content)
  local q = N.active(state, content)
  if not q or N.isMain(content, q) then return false end
  drop(state, content, q)
  return true
end

function N.finish(state, content)
  local q, l = N.active(state, content), cfg(content).looks
  if not q then return nil end
  if q.area then put(state, cfg(content).finished + q.area, true) end
  put(state, q.flags.done, true)
  for f = l.from, l.from + l.gone - 1 do
    if not state.flags[f] then put(state, f + l.step, false) end
  end
  for f = l.from + l.gone, l.from + l.gone + l.come - 1 do
    if state.flags[f] then put(state, f + l.step, true) end
  end
  restore(state, l)
  state.vars.quest = -1
  return q
end

-- Can the one that is on be reported?
function N.ready(state, content)
  local q = N.active(state, content)
  return q and q.flags.ready and state.flags[q.flags.ready] == true and not state.flags[q.flags.done] or false
end

-- Report it: the reward and the quest it was for.
function N.report(state, content)
  if not N.ready(state, content) then return nil end
  local q = N.active(state, content)
  Items.points(state, q.points)
  Items.pay(state, q.money)
  if q.item then Items.add(state, content, q.item) end
  return N.finish(state, content)
end

local function ours(content, q)
  local k = cfg(content).kinds
  return q.kind >= k[1] and q.kind <= k[2]
end

function N.done(state, content, q) return q.flags.done ~= nil and state.flags[q.flags.done] == true end
function N.count(state, content)
  local n, all = 0, 0
  for id = 0, cfg(content).count - 1 do
    local q = content.union[id]
    if ours(content, q) then
      all = all + 1
      if N.done(state, content, q) then n = n + 1 end
    end
  end
  return n, all
end

-- Saves made while the counters of Dusk still had the quests of the other city: such a quest can never be reported, so
-- it goes.
function N.repair(state, content)
  local q = N.active(state, content)
  if q and not ours(content, q) then drop(state, content, q) end
end

-- The Digimon that asks: one of its species with the right personality. In the original it lives on the farm.
local function client(state, content, q)
  for _, l in ipairs({
    state.farm or {},
    not content.farm and state.party or {},
    not content.farm and state.reserve or {},
  }) do
    for _, m in ipairs(l) do
      if
        m.id == q.species
        and (q.personalities == 255 or math.floor(q.personalities / 2 ^ (m.personality or 0)) % 2 == 1)
      then
        return m
      end
    end
  end
end

-- Is it offered now? Returns true, or false and what is missing: "done", "story", "count" or "client".
-- q.link (the last quest of the story wants a connection to another player) counts as met: there is nobody to connect
-- to here.
function N.offered(state, content, q)
  if N.done(state, content, q) then return false, "done" end
  for _, f in ipairs(q.after) do
    if not has(state, f) then return false, "story" end
  end
  if N.count(state, content) < q.done then return false, "count" end
  if q.species and not client(state, content, q) then return false, "client" end
  return true
end

-- The kind of quests at a counter. The scripts of both games number the five counters from 0; the program of Dusk adds
-- five (its 0x020E5C44), so that each city has its own quests.
function N.counter(content, n) return n + cfg(content).kinds[1] end

-- The list at a counter: { quest, state = "active", "open", "wanting" or "done" }. Every counter has the quests of one
-- kind (0x021FBD64); without a kind only the one that is on. Of those that are not offered yet only the ones the story
-- has reached.
function N.list(state, content, kind)
  local open, wanting, done, out, active = {}, {}, {}, {}, N.active(state, content)
  if active then out[1] = { quest = active, state = "active", ready = N.ready(state, content) } end
  for id = 0, cfg(content).count - 1 do
    local q = content.union[id]
    if q ~= active and q.kind == kind then
      local ok, why = N.offered(state, content, q)
      if ok then
        open[#open + 1] = { quest = q, state = "open" }
      elseif why == "done" then
        done[#done + 1] = { quest = q, state = "done" }
      elseif why ~= "story" then
        wanting[#wanting + 1] = { quest = q, state = "wanting" }
      end
    end
  end
  for _, l in ipairs({ open, wanting, done }) do
    for _, row in ipairs(l) do
      out[#out + 1] = row
    end
  end
  return out
end

-- Its steps so far, as the notebook shows them.
-- Returns those that are done and the one that comes next: a step has a flag once it is done, and the first one without
-- is where the red arrow points in the original (seen in melonDS). Nothing behind it is shown.
function N.steps(state, q)
  local out = {}
  for _, s in ipairs(q.steps) do
    if not state.flags[s.flag] then return out, s.text end
    out[#out + 1] = s.text
  end
  return out
end

-- What it takes to be offered, in the words of the game
function N.needs(q) return q.needs end

-- The rules of the quests of a game: these, or its own with the same functions
function N.of(content)
  local rules = content.game.union and content.game.union.rules
  return rules and require(rules) or N
end

return N
