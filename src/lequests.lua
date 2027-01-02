-- Rules for the quests of Digimon Story: Lost Evolution, with the functions of src/union.lua for the same screens.
-- Records: content.union, see src/rom/leitems.lua. One at a time can be on; its flags tell how far it is (0x020D5F70 to
-- 0x020D6478). It is taken at a Quest PC and reported to whoever asked: a person of the story, or a Digimon the player
-- has, which then waits on the farm.
local Items = require("src.items")
local N = {}

N.MELODY = 10000 -- a reward from here on is that many parts of the melody of species number - 10000
N.LAST = 65 -- Lost Evolution has 52, Super Xros Wars 66; each version lacks those of the other one
local function each(content, f)
  for id = 0, N.LAST do
    local q = content.union and content.union[id]
    local out = q and f(q)
    if out then return out end
  end
end

local function has(state, f) return not f or state.flags[f] == true end

function N.active(state, content)
  return each(content, function(q) return state.flags[q.flags.started] and q end)
end

function N.new() end
function N.repair() end
function N.isMain() return false end

-- How many of its steps are done (0x020D63D4): several can count as one, then all of them are needed
function N.step(state, q)
  local n, whole = 0, true
  for i, s in ipairs(q.steps) do
    whole = whole and has(state, s.flag)
    local after = q.steps[i + 1]
    if not after or after.step ~= s.step then
      if whole then n = s.step end
      whole = true
    end
  end
  return n
end

-- What is to be done: "talk" to the one who asked, "work", or "report"
function N.state(state, q)
  if not state.flags[q.flags.met] then return "talk" end
  return N.step(state, q) == q.last and "report" or "work"
end

-- The Digimon that asks: one of the right species and personality, wherever it is; q.asks says more in Super Xros Wars
function N.client(state, q)
  local asks = q.asks
  local anywhere = not asks or not (asks.farm or asks.team or asks.away)
  for _, where in ipairs({ "farm", "party", "reserve" }) do
    local may = anywhere
    if where == "farm" then
      may = may or asks.farm or asks.away
    else
      may = may or asks.team
    end
    for _, m in ipairs(may and state[where] or {}) do
      local right = not asks and m.personality == q.personality
        or asks and math.floor(asks.natures / 2 ^ (m.personality or 0)) % 2 == 1
      if m.id == q.client and not m.egg and right then return m end
    end
  end
end

local function busy(state, q, on)
  local m = q.client and N.client(state, q)
  if m then m.favor = on or nil end
end

local function drop(state, content, q)
  state.flags[q.flags.started] = nil
  for _, s in ipairs(q.steps) do
    if s.flag then state.flags[s.flag] = nil end
  end
  for _, f in ipairs(q.clears) do
    state.flags[f] = nil
  end
end

function N.begin(state, content, id)
  local q = content.union[id]
  if N.active(state, content) then return false end
  state.flags[q.flags.started] = true
  busy(state, q, true)
  return true
end

function N.cancel(state, content)
  local q = N.active(state, content)
  if not q then return false end
  drop(state, content, q)
  state.flags[q.flags.done] = nil
  for _, id in ipairs(q.takes) do
    Items.lose(state, content, id)
  end
  busy(state, q, false)
  return true
end

-- The one who asked has heard of it: the reward (0x020D627C), and it is over (0x020D614C)
function N.finish(state, content)
  local q = N.active(state, content)
  if not q then return nil end
  for i = 1, 3 do
    local r = q.items[i]
    if r and r.id >= N.MELODY then
      state.scan[r.id - N.MELODY] = math.min(99, (state.scan[r.id - N.MELODY] or 0) + r.n)
      state.heard = state.heard or {}
      state.heard[r.id - N.MELODY] = true
    elseif r then
      Items.add(state, content, r.id, r.n)
    end
  end
  Items.pay(state, q.money)
  Items.points(state, q.points)
  drop(state, content, q)
  state.flags[q.flags.done] = true
  busy(state, q, false)
  return q
end

-- Never at the PC
function N.ready() return false end
function N.report() return nil end

function N.done(state, _, q) return state.flags[q.flags.done] == true end
function N.count(state, content)
  local n, all = 0, 0
  each(content, function(q)
    all = all + 1
    if N.done(state, content, q) then n = n + 1 end
  end)
  return n, all
end

-- Can it be taken now (0x020D6324)? true, or false and what is missing: "done", "story", "count" or "client".
function N.offered(state, content, q)
  if N.done(state, content, q) then return false, "done" end
  if not has(state, q.after[1]) or not has(state, q.after[2]) then return false, "story" end
  if N.count(state, content) < q.done then return false, "count" end
  if q.client and not N.client(state, q) then return false, "client" end
  return true
end

function N.counter() return 0 end

-- The list: at a PC everything the story has reached, else only the one that is on
function N.list(state, content, counter)
  local groups, out, active = { active = {}, open = {}, wanting = {}, done = {} }, {}, N.active(state, content)
  each(content, function(q)
    local kind = q == active and "active"
      or not has(state, q.listed) and "hidden"
      or N.offered(state, content, q) and "open"
      or N.done(state, content, q) and "done"
      or "wanting"
    if groups[kind] and (counter or kind == "active" or kind == "done") then
      table.insert(groups[kind], { quest = q, state = kind, ready = false })
    end
  end)
  for _, k in ipairs({ "active", "open", "wanting", "done" }) do
    for _, row in ipairs(groups[k]) do
      out[#out + 1] = row
    end
  end
  return out
end

-- Its steps so far, and the one that comes next
function N.steps(state, q)
  local out, n = {}, state.flags[q.flags.met] and N.step(state, q) or 0
  local coming = {}
  for _, s in ipairs(q.steps) do
    if s.step <= n then
      out[#out + 1] = s.text
    elseif s.step == n + 1 then
      coming[#coming + 1] = s.text
    end
  end
  return out, #coming > 0 and table.concat(coming, "\n") or nil
end

-- What it takes, in the words of the game
function N.needs(q)
  local out = {}
  for i = 1, 3 do
    if q["need" .. i] ~= "" then out[#out + 1] = q["need" .. i] end
  end
  return table.concat(out, "\n")
end

-- Talking to m, the one who asked: a script to run, or nil
function N.talk(state, content, m)
  local q = N.active(state, content)
  if not q or not q.script or not m.favor or N.client(state, q) ~= m then return nil end
  local own = require(content.game.special)
  return content.maps.script(q.script, state, {
    own = function(_, what, ...) return own[what](state, content, ...) end,
  })
end

return N
