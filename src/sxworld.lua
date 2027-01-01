-- What the scripts of Digimon Story: Super Xros Wars ask of the game besides what the others can do too: own functions
-- of src/events.lua (E:own). state.scan[species] counts the parts of a melody one has of it, 99 at most; away[species]
-- in state.vars are those the story took out of the team for a while.
local Items = require("src.items")
local Num = require("src.num")
local Quests = require("src.lequests")
local Rules = require("data.rules")
local St = require("src.state")
local T = require("src.lang").text
local World = require("src.leworld")
local W = setmetatable({}, { __index = World })

W.PARTS = 99

-- All one has: those who fight, those behind them, and the rest
local function everybody(state)
  local out = {}
  for _, l in ipairs({ state.party, state.reserve, state.farm }) do
    for _, m in ipairs(l) do
      out[#out + 1] = m
    end
  end
  return out
end

-- Command 153: what kind of thing an item is (0x020536F4): the lower bits of its record
function W.kind(_, content, id)
  local it = content.items[id]
  return it and it.kind or 0
end

-- Command 162 (0x020569B8); what no script asks for is left out
local ASKS = {
  [0] = function(state) return state.money or 0 end,
  function(state, content) return (Quests.count(state, content)) end,
  [7] = function(state) return Rules.partySize.all - 6 - #state.farm end,
  [8] = function(state) return 6 - #state.party - #state.reserve end,
}
function W.query(state, content, kind)
  local f = ASKS[kind]
  return f and f(state, content) or 0
end

-- Where one can fly to: { { id, name, ... }, ... }
function W.areas(state, content)
  local out = {}
  for _, p in ipairs(content.airports) do
    if p.flag < 0 or state.flags[p.flag] then out[#out + 1] = p end
  end
  return out
end

-- The story takes one of the two out of the team, with all it has, and gives it back (0x02048CA4, 0x02048E80). The
-- first of the others takes its place.
local TAKEN = { [357] = true, [358] = true }
function W.leave(state, _, species)
  if not TAKEN[species] then return end
  local away = state.vars.away or {}
  state.vars.away = away
  if away[species] or #everybody(state) < 2 then return end
  for _, l in ipairs({ state.party, state.reserve, state.farm }) do
    for i, m in ipairs(l) do
      if m.id == species and not away[species] then
        away[species] = m
        table.remove(l, i)
      end
    end
  end
  if #state.party == 0 then
    local from = #state.reserve > 0 and state.reserve or state.farm
    state.party[1] = table.remove(from, 1)
  end
  St.arrange(state.party)
end

function W.back(state, content, species)
  local m = (state.vars.away or {})[species]
  if not m then return end
  state.vars.away[species] = nil
  m.place = nil
  state.newest = St.join(state, content, nil, nil, m)
end

-- Parts of a melody -----------------------------------------------------------
function W.melody(state, _, species, n)
  state.scan[species] = Num.clamp((state.scan[species] or 0) + n, 0, W.PARTS)
  state.heard = state.heard or {}
  state.heard[species] = true
end
-- Part i of the reward of a quest, as in Lost Evolution. Numbers from 10000 on are parts of a melody (0x020568B0)
function W.reward(state, content, i)
  local q = Quests.active(state, content)
  local r = q and i < 3 and q.items[i + 1]
  if r and r.id >= Quests.MELODY then return "melody", content.species[r.id - Quests.MELODY].name, r.n end
  return World.reward(state, content, i)
end
function W.nameOf(_, content, who) return content.maps.person(who) end

-- Every Digimon by its name, for command 185; then the one that gets another
function W.names(state)
  local rows = {}
  for i, m in ipairs(everybody(state)) do
    rows[i] = m.name
  end
  return rows
end
function W.rename(state, _, i)
  state.newest = everybody(state)[i]
  return state.newest ~= nil
end

-- The lottery of the report: two numbers, and money when they are the same. Returns what is said (0x0209007C)
local LOTTERY = { texts = 1007, first = 53, prize = 50000 }
function W.lottery(state, content)
  local mine, drawn = love.math.random(0, 99), love.math.random(0, 99)
  local function text(i, n) return (content.message(LOTTERY.texts, LOTTERY.first + i):gsub("%^0", n or "")) end
  local out = { text(0), text(1, mine), text(mine == drawn and 2 or 3, drawn) }
  if mine == drawn then
    Items.pay(state, LOTTERY.prize)
    out[4] = text(4)
  end
  return out
end

-- Key items that ask for a melody: what the scripts want to know about one, and that it is done (0x02058464)
function W.challenge(_, content, item) return content.melodies[item] end
function W.challenged(state, content, item)
  local r = content.melodies[item]
  if not r or state.flags[r[9]] or Items.count(state, item) < 1 then return end
  Items.remove(state, item)
  state.flags[r[9]] = true
end

-- The tickets one has, their names, and what is said about them (0x020B2308)
local TICKETS = { texts = 1016, none = 57, which = 58 }
function W.tickets(state, content)
  local list, rows, words = {}, {}, {}
  for id in pairs(content.melodies) do
    if Items.count(state, id) > 0 then list[#list + 1] = id end
  end
  table.sort(list)
  for i, id in ipairs(list) do
    rows[i] = content.items[id].name
  end
  for _, k in ipairs({ "none", "which" }) do
    words[k] = content.message(TICKETS.texts, TICKETS[k])
  end
  return list, rows, words
end

-- What is asked and said where one saves
function W.saving() return T("system.save"), T("yes"), T("no"), T("saved"), T("notsaved") end

return W
