-- Rules for items: carrying, buying, selling, wearing and using them. The screens call these and only show the result.
-- App.state.items = { [id] = how many, worn ones included }, App.state.money, App.state.food;
-- a Digimon's m.equip = { weapon = id, armor = id, ring = id }. Records: content.items, see src/rom/items.lua.
local Rules = require("data.rules")
local Fixes = require("src.fixes")
local Num = require("src.num")
local Ails = require("src.ails")
local I = {}

local GEAR = { weapon = true, armor = true, ring = true }

local function lists(state) return { state.party, state.reserve or {}, state.farm or {} } end

function I.count(state, id) return state.items[id] or 0 end

-- How many are worn, and by whom (list of Digimon).
function I.wearers(state, id)
  local out = {}
  for _, l in ipairs(lists(state)) do
    for _, m in ipairs(l) do
      for _, worn in pairs(m.equip or {}) do
        if worn == id then out[#out + 1] = m end
      end
    end
  end
  return out
end

function I.free(state, id) return I.count(state, id) - #I.wearers(state, id) end

-- How many more fit in: 99 of a thing to use (50 kinds); 50 weapons, 50 suits of armour and 50 rings altogether,
-- unless the game has its own `carry`.
function I.room(state, content, id)
  local it = content.items and content.items[id]
  if not it then return 0 end
  if it.category == "use" or not GEAR[it.category] then return math.max(0, Rules.carry.each - I.count(state, id)) end
  local n, carry = 0, content.game.shops and content.game.shops.carry or Rules.carry
  for other, c in pairs(state.items) do
    local o = content.items[other]
    if o and (o.category == it.category or carry.together and GEAR[o.category]) then n = n + c end
  end
  return math.max(0, carry.gear - n)
end

function I.add(state, content, id, n)
  if content.farm and content.farm.asItems and id <= content.farm.asItems and content.farm.goods[id] then -- farm goods count as things there
    n = n or 1
    for k = 1, n do
      if not require("src.farm").gain(state, content, id) then return k - 1 end
    end
    return n
  end
  n = math.min(n or 1, I.room(state, content, id))
  if n > 0 then state.items[id] = I.count(state, id) + n end
  local it = content.items and content.items[id]
  if it and it.flag then state.flags[it.flag] = true end -- things of the story that it knows by a flag
  return n
end

function I.remove(state, id, n)
  local left = I.count(state, id) - (n or 1)
  state.items[id] = left > 0 and left or nil
end

-- The story takes it away: all of it
function I.lose(state, content, id)
  local it = content.items and content.items[id]
  I.remove(state, id, it and it.flag and I.count(state, id) or 1)
  if it and it.flag then state.flags[it.flag] = nil end
end

function I.pay(state, n) state.money = Num.clamp((state.money or 0) + n, 0, Rules.maxMoney) end

-- Tamer points: for levels gained, training and favours (0x020A0864).
function I.points(state, n) state.points = Num.clamp((state.points or 0) + n, 0, Rules.maxPoints) end

-- Buy or sell n of an item. Returns true, or false and why: "money", "room", "none" (nothing free to sell), "price".
function I.buy(state, content, id, n)
  local it = content.items[id]
  n = n or 1
  if not (it and it.price) then return false, "price" end
  if (state.money or 0) < it.price * n then return false, "money" end
  if I.room(state, content, id) < n then return false, "room" end
  I.pay(state, -it.price * n)
  I.add(state, content, id, n)
  return true
end

function I.sell(state, content, id, n)
  local it = content.items[id]
  n = n or 1
  if not (it and it.sell) then return false, "price" end
  if I.free(state, id) < n then return false, "none" end
  I.remove(state, id, n)
  I.pay(state, it.sell * n)
  return true
end

-- What a shop sells now: { { id, item }, ... } for things to use, in the order of the original; for equipment { weapons
-- = {...}, armor = {...}, rings = {...} }, for farm goods { goods = { kind, ... } }. rng(n) returns 1..n. The drawn
-- part is kept in state.shops.
local function draw(content, shop, rank, rng, category)
  local cfg = content.game.shops.stock[shop.rare or false]
  local function tier()
    local n = rng(cfg.roll[Num.clamp(rank, 0, 5)]) - 1
    for _, b in ipairs(cfg.bands) do
      if n < b[1] then return b[2] end
    end
  end
  local out, range = {}, nil
  for _, g in ipairs(content.game.shops.gear) do
    if g.category == category then range = g end
  end
  for race = 0, 7 do
    local a, b = tier(), tier()
    while b == a do
      b = tier()
    end
    if b < a then
      a, b = b, a
    end
    for _, t in ipairs({ a, b }) do
      for id = range.from, range.to do
        local it = content.items[id]
        if it and it.race == race and it.tier == t then
          out[#out + 1] = id
          break
        end
      end
    end
  end
  return out
end

function I.stock(state, content, kind, rng)
  local shop = content.shops and content.shops[kind]
  if not shop then return nil end
  if shop.type == "items" and not shop.weapons then return shop.items end
  if shop.goods then return { goods = shop.goods } end
  if shop.fixed then
    return { items = shop.items, weapons = shop.weapons, armor = shop.armor, rings = shop.rings or {} }
  end
  if shop.type ~= "gear" and not (shop.type == "goods" and content.farm) then return nil end
  local flag = content.game.shops.stock.flag
  if not state.shops or not state.flags[flag] or not state.shops[kind] then
    state.shops = {}
    for k, s in pairs(content.shops) do
      if s.type == "gear" then
        state.shops[k] = {
          weapons = draw(content, s, state.rank or 0, rng, "weapon"),
          armor = draw(content, s, state.rank or 0, rng, "armor"),
        }
      elseif s.type == "goods" and content.farm then
        state.shops[k] = { goods = require("src.farm").draw(state, content, rng) }
      end
    end
    state.flags[flag] = true
  end
  local function join(a, b)
    local out = {}
    for _, l in ipairs({ a, b }) do
      for _, id in ipairs(l) do
        out[#out + 1] = id
      end
    end
    return out
  end
  local drawn = state.shops[kind]
  if shop.type == "goods" then return drawn end
  return { weapons = join(shop.weapons, drawn.weapons), armor = join(shop.armor, drawn.armor), rings = shop.rings }
end

-- Wearing ---------------------------------------------------------------------
-- The elements a thing to wear protects from: those its text names, or (fix off) those the original raises
function I.resist(content, it) return it.named and Fixes.on(content.game, "gear") and it.named or it.resist end

-- Everything worn and all traits, added up: { atk, def, spirit, spd, hit, eva, crit, run, damage, money, exp, resist,
-- statusResist, skills, set,
--   drop, cost, turns, heal, scan, train, immune, reduce }: see src/rom/evolve.lua for the last ones
function I.bonus(content, m)
  local b = { resist = {}, statusResist = {}, skills = {}, set = false }
  local e = m.equip or {}
  local function add(to, from)
    for k, v in pairs(from) do
      to[k] = (to[k] or 0) + v
    end
  end
  b.immune, b.reduce, b.shares = {}, {}, {} -- shares: the percentages one by one, see Rules.share
  for _, id in ipairs(m.traits or {}) do
    local t = content.traits and content.traits[id]
    if t then
      add(b, t.bonus)
      add(b.resist, t.resist)
      add(b.statusResist, t.statusResist)
      add(b.reduce, t.reduce)
      for s in pairs(t.immune) do
        b.immune[s] = true
      end
      for _, from in ipairs({ t.bonus, t.reduce }) do
        for k, v in pairs(from) do
          b.shares[k] = b.shares[k] or {}
          table.insert(b.shares[k], v)
        end
      end
    end
  end
  if not content.items then return b end
  for _, s in ipairs(content.sets or {}) do
    if s.weapon == e.weapon and s.armor == e.armor and s.ring == e.ring then b.set = true end
  end
  for _, slot in ipairs({ "weapon", "armor", "ring" }) do
    local it = e[slot] and content.items[e[slot]]
    if it then
      add(b, it.bonus)
      add(b.resist, I.resist(content, it))
      add(b.statusResist, it.statusResist)
      if b.set then add(b, it.set) end
      if it.skill then b.skills[#b.skills + 1] = it.skill end
    end
  end
  return b
end

-- Can it wear this? true, or false and why: "level", "race", "item".
function I.canWear(content, m, id)
  local it = content.items[id]
  if not it or not (it.category == "weapon" or it.category == "armor" or it.category == "ring") then
    return false, "item"
  end
  if m.level < (it.level or 0) then return false, "level" end
  local sp = content.species[m.id]
  local race = sp.base and sp.base.race or sp.race
  if it.race and it.race ~= race then return false, "race" end
  if it.races and math.floor(it.races / 2 ^ race) % 2 == 0 then return false, "race" end
  return true
end

-- Put on a weapon, armour or ring that nobody wears, or take it off (id nil). refresh(content, m) recalculates the
-- stats.
function I.wear(state, content, m, slot, id, refresh)
  if id then
    local ok, why = I.canWear(content, m, id)
    if not ok then return false, why end
    if content.items[id].category ~= slot then return false, "item" end
    if (m.equip or {})[slot] ~= id and I.free(state, id) < 1 then return false, "none" end
  end
  m.equip = m.equip or {}
  m.equip[slot] = id
  refresh(content, m)
  return true
end

-- What the values of m would be with item id (nil: nothing) in this slot: { atk, def, spirit, spd }
function I.try(content, m, slot, id)
  local worn, out = {}, {}
  for k, v in pairs(m.equip or {}) do
    worn[k] = v
  end
  worn[slot] = id
  local now, new = I.bonus(content, m), I.bonus(content, setmetatable({ equip = worn }, { __index = m }))
  for _, k in ipairs({ "atk", "def", "spirit", "spd" }) do
    if m.stats[k] then out[k] = m.stats[k] - (now[k] or 0) + (new[k] or 0) end
  end
  return out
end

-- The strongest things nobody else wears, for the games that offer it: the weapon with the best attack, the armour with
-- the best defence, then whatever adds more
function I.strongest(state, content, m, slots, refresh)
  for _, slot in ipairs(slots) do
    local best = m.equip and m.equip[slot]
    local function worth(id)
      local v = I.try(content, m, slot, id)
      return 1000 * (v[slot == "armor" and "def" or "atk"] or 0) + (v.atk or 0) + (v.def or 0) + (v.spd or 0)
    end
    local most = worth(best)
    for id, it in pairs(content.items) do
      if it.category == slot and I.free(state, id) > 0 and I.canWear(content, m, id) then
        local w = worth(id)
        if w > most or w == most and best and id < best then
          best, most = id, w
        end
      end
    end
    I.wear(state, content, m, slot, best, refresh)
  end
end

-- Using -----------------------------------------------------------------------
local CURES = { confusion = 1, paralysis = 3, poison = 0, sleep = 4 }

-- Those it reaches in the menu when it is aimed at m: neighbours among the fighters (places 1 to 5) or among those in the
-- reserve (three places). What it covers stays inside of them: it moves inwards at the edge (DS 0x02276EA0 on), and one
-- for all reaches all of the reserve (Lost Evolution 0x020C446C).
function I.reach(state, it, m)
  local side, place, last = {}, m.place, 5
  if place then
    for _, p in ipairs(state.party) do
      side[p.place] = p
    end
  else
    last = 3
    for i, r in ipairs(state.reserve or {}) do
      side[i] = r
      if r == m then place = i end
    end
  end
  if not place then return { m } end
  local mask, best = (it.targets or 0) == 0 and 4 or it.targets, nil
  local low, high = 5, 1 -- the first and the last of its five places that it covers
  for bit = 0, 4 do
    if math.floor(mask / 2 ^ bit) % 2 == 1 then
      low, high = math.min(low, 5 - bit), math.max(high, 5 - bit)
    end
  end
  for at = 4 - low, last + 3 - high do -- where its middle can be
    if not best or math.abs(at - place) < math.abs(best - place) then best = at end
  end
  local out = {}
  for i = 1, last do
    local bit = (best or 3) + 2 - i
    if side[i] and (not best or bit >= 0 and bit <= 4 and math.floor(mask / 2 ^ bit) % 2 == 1) then
      out[#out + 1] = side[i]
    end
  end
  return out
end

-- Would it do something for this Digimon? battle: in a battle, the only place for what adds EXP to those it brings
function I.helps(it, m, battle)
  if it.effect == "revive" then return m.hp <= 0 end
  if m.hp <= 0 then return false end
  if it.gives and battle then return true end -- of a mod
  for _, id in ipairs(it.cures or {}) do
    if Ails.find(m, id) then return true end
  end
  if it.effect == "exp" then return battle == true end
  if it.effect == "hp" then
    return m.hp < m.stats.hp
  elseif it.effect == "sp" then
    return m.sp < m.stats.sp
  elseif it.effect == "cure" then
    return m.status ~= nil or m.ails ~= nil and Ails.curable(m)
  elseif it.effect == "stress" then
    return (m.stress or 0) > 0
  elseif it.effect == "full" then
    return m.hp < m.stats.hp or m.sp < m.stats.sp or m.status ~= nil or m.ails ~= nil and Ails.curable(m)
  elseif CURES[it.effect] then
    return m.status ~= nil and m.status.id == CURES[it.effect]
  end
  return false
end

-- Use one on the Digimon it covers (Combat.reach(side, item, target) finds them). Takes it from the bag when it helped
-- anyone. Returns the results in the form of Combat.use, or nil when it did nothing.
function I.use(state, content, id, targets, battle)
  local it, r = content.items[id], {}
  if not it or it.category ~= "use" or I.count(state, id) < 1 then return nil end
  for _, m in ipairs(targets) do
    if it.effect == "exp" and I.helps(it, m, battle) then -- once, whomever it reaches (0x02258584)
      r[1] = { who = m, exp = it.value }
      break
    elseif I.helps(it, m, battle) then
      local function heal(key, max)
        local n = math.min(max - m[key], Rules.heal(it, max))
        m[key] = m[key] + n
        return n
      end
      if it.gives or it.cures then Ails.land(content, m, it, { m }, r, love and love.math.random or math.random) end
      if it.effect == "revive" then
        r[#r + 1] = { who = m, revived = true }
        r[#r + 1] = { who = m, heal = heal("hp", m.stats.hp) }
      elseif it.effect == "sp" then
        r[#r + 1] = { who = m, sp = heal("sp", m.stats.sp) }
      elseif it.effect == "stress" then
        local n = math.min(m.stress, Rules.heal(it, 100))
        m.stress = m.stress - n
        r[#r + 1] = { who = m, stress = n }
      elseif it.effect == "hp" then
        r[#r + 1] = { who = m, heal = heal("hp", m.stats.hp) }
      else
        local cured = m.status and (it.effect == "cure" or it.effect == "full" or CURES[it.effect])
        if cured then m.status = nil end
        if (it.effect == "cure" or it.effect == "full") and Ails.cure(m) then cured = true end
        if cured then r[#r + 1] = { who = m, cured = true } end
        if it.effect == "full" then
          r[#r + 1] = { who = m, heal = heal("hp", m.stats.hp) }
          r[#r + 1] = { who = m, sp = heal("sp", m.stats.sp) }
        end
      end
    end
  end
  if #r == 0 then return nil end
  I.remove(state, id)
  return r
end

return I
