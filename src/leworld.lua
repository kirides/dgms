-- What the scripts of Digimon Story: Lost Evolution ask of the game besides what the others can do too: own functions
-- of src/events.lua (E:own). state.vars keeps what only this game counts: `given` = plates given away, `fixed` = { [Bug
-- Plate] = how often it was cleaned }.
local Items = require("src.items")
local Fixes = require("src.fixes")
local Quests = require("src.lequests")
local Rules = require("data.rules")
local St = require("src.state")
local W = {}

local function carries(state, content, id)
  local it = content.items and content.items[id]
  if it and it.flag then return state.flags[it.flag] and 1 or 0 end
  return Items.count(state, id)
end

local SPARE = 20 -- a DigiPlate that one has already

-- Command 0x85: what a script wants to know (0x020A2680). A plate counts as put into its tree once the player has it.
local ASKS = {
  [0] = carries,
  function() return 0 end, -- a plate that is not in its tree yet
  function(state, content, id) return math.min(1, carries(state, content, id)) end, -- one that is
  function(state, content) -- tamer points
    local n, legend = state.points or 0, content.game.legend
    -- all quests together give fewer than the last examination asks for, the rest came from battles between two
    -- consoles
    if legend and Fixes.on(content.game, "legend") and Quests.count(state, content) >= legend.quests then
      n = math.max(n, legend.points)
    end
    return n
  end,
  function(state) return state.money or 0 end,
  function(state, content) return (Quests.count(state, content)) end,
  function(state, _, id) return (state.vars.fixed or {})[id] or 0 end,
}

function W.query(state, content, kind, id)
  local f = ASKS[kind]
  return f and f(state, content, id) or 0
end

-- The first of the team that can smash, cut, melt, dig or dive (1 to 5): its species, else -1 (0x020A2DB0)
function W.able(state, content, n)
  for _, l in ipairs({ state.party, state.reserve }) do
    for _, m in ipairs(l) do
      if content.species[m.id].base.ability == n then return m.id end
    end
  end
  return -1
end

function W.carries(state, content, id) return carries(state, content, id) end
function W.given(state) return state.vars.given or 0 end
function W.give(state)
  state.vars.given = math.min(999, W.given(state) + Items.count(state, SPARE))
  state.items[SPARE] = nil
end

-- Where the words of the Digimon that joined last begin, by its personality (0x02153068)
function W.voice(state) return 151 * (state.newest and state.newest.personality or 0) end

-- The quest that is on: "talk", "work", "report" or nil
function W.quest(state, content)
  local q = Quests.active(state, content)
  return q and Quests.state(state, q)
end
-- Near which port it goes on, once one was told about it (0x020ADB50)
function W.questPort(state, content)
  local q = Quests.active(state, content)
  return q and state.flags[q.flags.met] and q.port or nil
end
function W.told(state, content)
  local q = Quests.active(state, content)
  if q then state.flags[q.flags.met] = true end
end
function W.finish(state, content) Quests.finish(state, content) end
-- Part i of the reward of the quest that is on: 0 to 2 items, 3 money, 4 points -> kind (a category of items, "money"
-- or "points"), name, how many
function W.reward(state, content, i)
  local q = Quests.active(state, content)
  if not q then return nil end
  if i == 3 then return q.money > 0 and "money" or nil, "", q.money end
  if i == 4 then return q.points > 0 and "points" or nil, "", q.points end
  local r = q.items[i + 1]
  if r then return content.items[r.id].category, content.items[r.id].name, r.n end
end

function W.friendship(state, _, n)
  local m = state.newest
  if m then m.loyalty = n end
end
-- A new Digimon that belongs nowhere yet (0x020A3234); the next commands of the script are about it: join() brings it
-- to the team, settle() to the island made last (0x020A410C)
function W.fresh(state, content, species, level)
  state.newest = St.newMon(content, species, level)
  state.newest.loyalty = St.friendship(content)
end
-- What the Digimon or the farm is called that was named last
function W.called(state, content, what)
  if what == "farm" then return #state.farms > 0 and require("src.farm").name(state, content, #state.farms) or "" end
  return state.newest and state.newest.name or ""
end
function W.join(state, content)
  if state.newest then St.join(state, content, nil, nil, state.newest) end
end
function W.settle(state, content)
  local m, farms = state.newest, state.farms
  if not m then return end
  if content.farm and farms and #farms > 0 and #state.farm < Rules.partySize.all then
    m.farm = #farms
    table.insert(state.farm, m)
  else
    W.join(state, content)
  end
end

-- Cleaning a Bug Plate with a tool: true, or false and why. In the original one does it by hand, on the touch screen.
function W.clean(state, content, id)
  local it = content.items[id]
  if not it or not it.plate or Items.count(state, id) < 1 then return false, "none" end
  local tool = false
  for k = content.game.shops.tools[1], content.game.shops.tools[2] do
    tool = tool or Items.count(state, k) > 0
  end
  if not tool then return false, "tool" end
  Items.remove(state, id)
  state.vars.fixed = state.vars.fixed or {}
  state.vars.fixed[id] = (state.vars.fixed[id] or 0) + 1
  if Items.count(state, it.plate) > 0 then
    Items.add(state, content, SPARE)
    return true, SPARE
  end
  Items.add(state, content, it.plate)
  return true, it.plate
end

return W
