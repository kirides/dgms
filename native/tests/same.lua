-- Plays the rules of a game with the data of a ROM and writes everything that happens: fights, things bought, worn and used, wild groups, changes
-- of the team, saves. Every number of chance comes from here and is written, too. What the rules in C++ write has to be what those in Lua write:
--   dgms same.lua game.nds 300 > a.txt;  dgms --lua-rules same.lua game.nds 300 > b.txt
-- native/tests/same.py does that for all ROMs of a folder.
package.path = "./?.lua;" .. package.path
local file = assert(io.open(assert(arg[1], "give the path of a ROM"), "rb"))
local bytes = file:read("*a")
file:close()
local rounds, quiet = tonumber(arg[2] or 100), arg[3] == "quiet"

local seed, drawn = 12345, 0
local function rng(n)
  seed = (seed * 16807) % 2147483647
  drawn = drawn + 1
  if not n then return seed / 2147483647 end
  return seed % n + 1
end
local function pick(l) return l[rng(#l)] end
math.random = function(a, b)
  if b then return a + rng(b - a + 1) - 1 end
  return rng(a)
end

local lines = {}
local sum = 0
local function out(...)
  if quiet then return end
  local t = { ... }
  for i = 1, select("#", ...) do
    t[i] = type(t[i]) == "number" and ("%.17g"):format(t[i]) or tostring(t[i])
  end
  lines[#lines + 1] = table.concat(t, " ")
end

local content = require("src.games").load(bytes)
bytes = nil
local St, Items, Encounter = require("src.state"), require("src.items"), require("src.encounter")
local Rules = require("data.rules")
local C = require(content.game.law or "src.combat")

local ID = {} -- names for the tables that a result refers to
local function text(v, depth)
  if type(v) ~= "table" then return type(v) == "number" and ("%.17g"):format(v) or tostring(v) end
  if ID[v] then return ID[v] end
  if depth <= 0 then return "..." end
  local keys, o = {}, {}
  for k in pairs(v) do
    keys[#keys + 1] = k
  end
  table.sort(keys, function(a, b)
    if type(a) == type(b) and type(a) ~= "table" and type(a) ~= "boolean" then return a < b end
    return text(a, 1) < text(b, 1)
  end)
  for _, k in ipairs(keys) do
    if v[k] ~= false then o[#o + 1] = text(k, 1) .. "=" .. text(v[k], depth - 1) end -- false and nothing are the same to the rules
  end
  return "{" .. table.concat(o, " ") .. "}"
end
local SHOWN = { "hp", "sp", "loyalty", "place", "status", "mods", "support", "guarding", "clock", "step", "ahead", "stunned", "rank", "ails", "wide" }
local function show(m)
  if quiet then return end
  local o = {}
  for _, k in ipairs(SHOWN) do
    if m[k] then o[#o + 1] = k .. "=" .. text(m[k], 4) end
  end
  out(ID[m], table.concat(o, " "))
end

local own, wild, gear, uses, all = {}, {}, {}, {}, {}
for i, sp in pairs(content.species) do
  if type(i) == "number" then
    if sp.base then own[#own + 1] = i end
    if sp.wild then wild[#wild + 1] = i end
  end
end
table.sort(own)
table.sort(wild)
for id, it in pairs(content.items or {}) do
  all[#all + 1] = id
end
table.sort(all)
for _, id in ipairs(all) do
  local c = content.items[id].category
  if c == "use" then uses[#uses + 1] = id end
  if c == "weapon" or c == "armor" or c == "ring" then gear[#gear + 1] = id end
end
local traits = {}
for id in pairs(content.traits or {}) do
  traits[#traits + 1] = id
end
table.sort(traits)

local s = { party = {}, reserve = {}, farm = {}, scan = {}, flags = {}, vars = {}, items = {}, money = 500000, food = 0, rank = 3, points = 0 }
local function member()
  local m = St.newMon(content, pick(own), rng(90) + 5)
  m.loyalty = rng(100)
  m.degree = rng(12)
  if #traits > 0 then m.traits = { pick(traits), pick(traits) } end
  St.refresh(content, m)
  for _ = 1, 6 do
    local id = #gear > 0 and pick(gear)
    if id then
      Items.add(s, content, id, 1)
      out("wear", id, Items.wear(s, content, m, content.items[id].category, id, St.refresh))
    end
  end
  m.hp, m.sp = m.stats.hp, m.stats.sp
  return m
end

local function fight(n)
  local team, foes = {}, {}
  for i = 1, 3 do
    team[i] = member()
    team[i].place = i + 1
    ID[team[i]] = "own" .. i
  end
  for i = 1, rng(3) do
    foes[i] = St.newWild(content, pick(wild), { 5, 50 }, rng)
    foes[i].enemy, foes[i].place = true, i + 1
    if foes[i].wild == nil and content.species[foes[i].id].wild == nil then foes[i].enemy = true end
    ID[foes[i]] = "foe" .. i
  end
  C.prepare(content, foes)
  local units, reserve = {}, { member() }
  ID[reserve[1]] = "reserve"
  for _, l in ipairs({ team, foes }) do
    for _, m in ipairs(l) do
      units[#units + 1] = m
    end
  end
  units.reserve, team.reserve = reserve, reserve
  C.begin(content, units)
  if rng(4) == 1 then C.surprise(units, rng(2) == 1) end
  for _, m in ipairs(units) do
    out(ID[m], m.id, m.level, text(m.stats, 2), text(m.gear, 3), text(m.resist, 1), text(m.lends, 2))
  end
  local basic = Rules.basicSkill
  for turn = 1, 60 do
    local ours, theirs = 0, 0
    for _, m in ipairs(units) do
      if m.hp > 0 then
        if m.enemy then
          theirs = theirs + 1
        else
          ours = ours + 1
        end
      end
    end
    if ours == 0 or theirs == 0 then break end
    if turn % 5 == 0 then
      local soon = {}
      for i, m in ipairs(C.preview(units, 6)) do
        soon[i] = ID[m]
      end
      out("soon", table.concat(soon, " "))
    end
    local m = C.next(units)
    if not m then break end
    local why = C.beginTurn(m, rng, false)
    out("turn", turn, ID[m], why, drawn)
    if not why and m.hp > 0 then
      local mine, others = m.enemy and foes or team, m.enemy and team or foes
      local skill, target
      if m.enemy or rng(3) == 1 then
        skill, target = C.choose(m, mine, others, basic, rng, true)
      elseif C.auto and rng(2) == 1 then
        skill, target = C.auto(m, mine, others)
      elseif #(m.skills or {}) > 0 then
        skill = pick(m.skills)
        local spots, from = C.places(skill.own and mine or others, skill)
        target = spots[rng(math.max(1, #spots))]
        out("spots", #spots, from)
      end
      out("does", skill and skill.id, target and text({ target.place }, 1), drawn)
      if skill and target then
        local side = skill.own and mine or others
        local r = C.use(m, skill, C.reach(side, skill, target), rng, side, nil, { team, foes })
        out(text(r, 5), C.cost(m, skill), drawn)
      elseif rng(3) == 1 then
        C.protect(units, m, rng(5))
      elseif not m.enemy then
        out("runs", C.canRun(m, foes, rng, team, reserve))
      end
      if turn == 7 and not m.enemy and reserve[1] then
        local new = table.remove(reserve)
        for i, x in ipairs(team) do
          if x == m then team[i] = new end
        end
        new.place = m.place
        C.replace(content, units, m, new)
      end
    elseif why == "confused" and C.confused then
      local skill, target = C.confused(m, m.enemy and foes or team, m.enemy and team or foes, rng)
      out("confused", skill and skill.id, target and target.place)
    end
    out("end", C.endTurn(m))
    for _, x in ipairs(units) do
      show(x)
    end
  end
  if C.reward then out("reward", C.reward(team, "exp", 1234), C.reward(team, "money", 777)) end
  local bag = #uses > 0 and pick(uses)
  if bag then
    Items.add(s, content, bag, 2)
    s.party = team
    local it = content.items[bag]
    out("item", bag, text(Items.use(s, content, bag, Items.reach(s, it, team[1]), rng(2) == 1), 3))
  end
  C.clear(units)
  for _, x in ipairs(units) do
    show(x)
  end
  for k in pairs(ID) do
    ID[k] = nil
  end
end

local function shop()
  for _ = 1, 20 do
    local id = pick(all)
    out("buy", id, Items.buy(s, content, id, rng(3)))
    out("sell", id, Items.sell(s, content, id, 1))
    out(id, Items.room(s, content, id), Items.free(s, id), s.money)
  end
  local m = member()
  s.party = { m }
  Items.strongest(s, content, m, { "weapon", "armor", "ring" }, St.refresh)
  out("strongest", text(m.equip, 1), text(m.stats, 1), text(Items.try(content, m, "weapon", pick(gear)), 1))
end

local groups, loot = {}, {}
for id, g in pairs(content.groups or {}) do
  if g.pick and #g.pick > 0 then groups[#groups + 1] = id end
end
for id in pairs(content.loot or {}) do
  loot[#loot + 1] = id
end
table.sort(groups)
table.sort(loot)
local function meet()
  if #groups == 0 then return end
  local g = content.groups[pick(groups)]
  local area = rng(2) == 1 and { one = 30, most = rng(5) } or nil
  out("group", text(Encounter.formation(g, area, s.flags, rng), 4))
  if #loot > 0 then out("leaves", Encounter.loot(content.loot[pick(loot)], rng(3) == 1 and pick(all) or nil, rng)) end
end

local function changes()
  local t = { party = {}, reserve = {}, farm = {}, scan = {}, flags = {}, vars = {}, items = {}, money = 0, food = 0, rank = 0 }
  for i = 1, 9 do
    local m, where = St.join(t, content, pick(own), rng(50))
    ID[m] = "m" .. i
    out("joins", where, m.place, m.loyalty)
  end
  local lists = { "party", "reserve", "farm" }
  for _ = 1, 30 do
    local a, b = pick(t[pick(lists)]), rng(2) == 1 and pick(t[pick(lists)]) or nil
    if a and a ~= b then out("swap", ID[a], b and ID[b], St.swap(t, a, b, not b and pick(lists) or nil, content)) end
    for _, l in ipairs(lists) do
      local o = {}
      for i, m in ipairs(t[l]) do
        o[i] = ID[m] .. ":" .. tostring(m.place)
      end
      out(l, table.concat(o, " "))
    end
    if t.party[1] then St.shift(t.party, t.party[1], rng(3) - 2) end
  end
  out("count", St.count(t, content, "all"), St.count(t, content, "stage", 2), St.count(t, content, "farm"))
  local copy = assert(loadstring(St.text(t.party[1].stats)))()
  out(text(copy, 2), St.text({ 'a"b\\\n\1' .. "2\r\0", 1 / 3, -0.5, 1e15, true }))
  for k in pairs(ID) do
    ID[k] = nil
  end
end

local clock, spent = os.clock, {}
local function part(name, times, f)
  local t = clock()
  for i = 1, times do
    out("==", name, i)
    f(i)
  end
  spent[#spent + 1] = ("%s %.3f"):format(name, clock() - t)
end
part("fights", rounds, fight)
part("shops", math.ceil(rounds / 10), shop)
part("groups", rounds, meet)
part("team", math.ceil(rounds / 4), changes)
if quiet then
  collectgarbage()
  collectgarbage()
  print(table.concat(spent, " "), "lua", math.floor(collectgarbage("count")), "state", engine and math.floor(engine.stats().bytes / 1024) or 0, drawn)
else
  print(table.concat(lines, "\n"))
  print("groups", #groups, "drawn", drawn)
end
