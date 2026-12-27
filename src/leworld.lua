-- What the scripts of Digimon Story: Lost Evolution ask of the game besides what the others can do too: own functions
-- of src/events.lua (E:own). state.vars keeps what only this game counts: `given` = plates given away, `fixed` = { [Bug
-- Plate] = how often it was cleaned }, `repaired` = { [Bug Plate] = percent of the best time }, `set` = { [DigiPlate] =
-- true } for those that were put into their tree.
local Items = require("src.items")
local Fixes = require("src.fixes")
local Quests = require("src.lequests")
local Rules = require("data.rules")
local St = require("src.state")
local Typed = require("src.typed")
local W = {}

local function carries(state, content, id)
  local it = content.items and content.items[id]
  if it and it.flag then return state.flags[it.flag] and 1 or 0 end
  return Items.count(state, id)
end

local SPARE = 20 -- a DigiPlate that one has already

-- The Bug Plate that a DigiPlate was
local bugs = setmetatable({}, { __mode = "k" })
function W.bugOf(content, plate)
  if not bugs[content] then
    bugs[content] = {}
    for id, it in pairs(content.items) do
      if it.plate then bugs[content][it.plate] = id end
    end
  end
  return bugs[content][plate]
end

-- Is a DigiPlate in its tree (0x020AD5A4)? A save from before one had to do that has no `set`: all it owns are.
function W.isSet(state, id)
  local set = state.vars.set
  if set then return set[id] == true end
  return Items.count(state, id) > 0
end

-- Puts one into its tree (0x020AD580); it stays there
function W.set(state, content, id)
  local set = state.vars.set
  if not set then
    set = {}
    for other in pairs(state.items) do
      local it = content.items[other]
      if it and it.category == "plate" and Items.count(state, other) > 0 then set[other] = true end
    end
    state.vars.set = set
  end
  set[id] = true
end

-- A Digimon that one got by digivolving or going back brings its plates along (0x020AD7C8): those one did not have are
-- hardly repaired, one percent. One from scan data needs them set before.
function W.bring(state, content, species)
  for _, id in ipairs((content.plates or {})[species] or {}) do
    if Items.count(state, id) < 1 then
      state.vars.repaired = state.vars.repaired or {}
      state.vars.repaired[W.bugOf(content, id) or id] = 1
      state.items[id] = 1
    end
    W.set(state, content, id)
  end
end

-- Command 0x85: what a script wants to know (0x020A2680)
local ASKS = {
  [0] = carries,
  function(state, content, id) return carries(state, content, id) > 0 and not W.isSet(state, id) and 1 or 0 end,
  function(state, _, id) return W.isSet(state, id) and 1 or 0 end,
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
  if what == "farm" then return #state.farms > 0 and Typed.farm(content, state, #state.farms) or "" end
  return state.newest and Typed.mon(content, state.newest) or ""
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

-- Bug Plates and DigiPlates. state.vars.repaired[Bug Plate] is the best percentage of its DigiPlate. One that somebody
-- owns without it, from an older save, is whole.

-- How well a DigiPlate is repaired, 0: one has not got it (0x020AD508)
function W.quality(state, content, plate)
  if Items.count(state, plate) < 1 then return 0 end
  return (state.vars.repaired or {})[W.bugOf(content, plate) or plate] or 100
end

-- How well those of a species are, of which one that is not in the tree is worth nothing (0x020AD690)
function W.percent(state, content, species)
  local plates = (content.plates or {})[species] or {}
  if not plates[1] then return 100 end
  local function worth(id) return W.isSet(state, id) and W.quality(state, content, id) or 0 end
  local a = worth(plates[1])
  if not plates[2] then return a end
  local b = worth(plates[2])
  local both = math.floor(a / 2) + math.floor(b / 2)
  return both == 0 and (a > 0 or b > 0) and 1 or both
end

-- The species a DigiPlate belongs to, if any, and its tree: those that lead to another one have none (0x0210CCC8, 0x0210CE64)
function W.owner(content, plate)
  local species
  for id, plates in pairs(content.plates or {}) do
    if plates[1] == plate or plates[2] == plate then species = id end
  end
  for i = 0, #(content.trees or {}) do
    for _, p in ipairs(content.trees and content.trees[i].places or {}) do
      if p.id == (p.kind == 0 and species or p.kind ~= 0 and plate) then return species, content.trees[i] end
    end
  end
  return species
end

-- The Bug Plates in the bag, in the order of their numbers: { { id, n = how many }, ... }
function W.bugs(state, content)
  local out = {}
  for id, it in pairs(content.items) do
    if it.plate and Items.count(state, id) > 0 then out[#out + 1] = { id = id, n = Items.count(state, id) } end
  end
  table.sort(out, function(a, b) return a.id < b.id end)
  return out
end

-- The DigiPlates one has that are not in their trees yet, in the same order: { { id }, ... }
function W.loose(state, content)
  local out = {}
  for id, it in pairs(content.items) do
    if it.category == "plate" and Items.count(state, id) > 0 and not W.isSet(state, id) then
      out[#out + 1] = { id = id }
    end
  end
  table.sort(out, function(a, b) return a.id < b.id end)
  return out
end

-- How many skills a species can learn at so many percent (0x0225B648)
local function learnable(content, species, percent)
  local n = 0
  for _, s in ipairs(species and content.species[species].base.skills or {}) do
    if percent >= (s.percent or 0) then n = n + 1 end
  end
  return n
end

-- A Bug Plate is taken out of the bag to be repaired: that comes first
function W.take(state, id)
  Items.remove(state, id)
  state.vars.fixed = state.vars.fixed or {}
  state.vars.fixed[id] = (state.vars.fixed[id] or 0) + 1
end

-- It was repaired as well as `percent` says, 0: it broke. Returns what became of it: "broken", "new", "better" (than the
-- one there was) or "worse", which leaves a spare plate; and whether its Digimon can now learn one skill more
-- (0x0225B5D0)
function W.repaired(state, content, id, percent)
  local plate, vars = content.items[id].plate, state.vars
  if percent < 1 then return "broken", false end
  vars.repaired = vars.repaired or {}
  local before = W.quality(state, content, plate)
  if percent <= before then
    Items.add(state, content, SPARE)
    return "worse", false
  end
  vars.repaired[id] = percent
  if before == 0 then
    Items.add(state, content, plate)
    return "new", false
  end
  local species = W.owner(content, plate)
  return "better", learnable(content, species, percent) > learnable(content, species, before)
end

-- What Lopmon makes of a plate that one has with `old` percent: more by chance, the better the more plates are set and
-- the more were repaired; else a little less (0x0225B420). random(n) -> 1 to n
local FIRST, PLATES = 286, 253
function W.lopmon(state, content, old, random)
  if old >= 100 then return 100 end
  local set, all = 0, 0
  for id = FIRST, FIRST + PLATES - 1 do
    if W.isSet(state, id) then set = set + 1 end
  end
  for _, n in pairs(state.vars.fixed or {}) do
    all = all + n
  end
  local share = math.floor(set * 100 / PLATES)
  if set > 0 then share = math.max(1, share) end
  if random(1000) - 1 < math.min(990, 550 + share + all) then return old + math.floor((100 - old) / 4) + 1 end
  return math.max(0, old - random(5))
end

return W
