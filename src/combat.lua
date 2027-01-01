-- The rules of a fight, without any drawing: turn order, skills and their effects, status, wild choices. As in Digimon
-- World DS (overlay 2; addresses at each part). Numbers that can be tuned are in data/rules.lua. A fighter is a table
-- with hp, sp, level, stats, place, skills, enemy (true for wild ones) and, during a fight:
--   clock, step   when it acts next, and how much a turn costs it
--   status        { id, turns, value }, nil = none: 0 poison, 1 confusion, 3 paralysis, 4 sleep, 5 stagger, 6 blind
--   statusStays   Dawn and Dusk: confusion, paralysis and sleep do not replace another status (0x02248DDC)
--   mods          { atk = { add, turns }, ... } for atk, def, spirit, spd; also resist (all elements), resist1.. (one
--                 element), counter (percent)
-- A large boss stands on several places, and each of them is a fighter of its own: m.parts = { [place] = fighter } with
-- fighter.main = m. A part has its own turns, skills, stats and resistances, but the HP and the status are those of m
-- (0x0224A6AC and the places of the damage below). rng(n) returns 1..n.
local Rules = require("data.rules")
local Num = require("src.num")
local Ails = require("src.ails")
local C = {}

C.POISON, C.CONFUSION, C.FAINT, C.PARALYSIS, C.SLEEP, C.STAGGER = 0, 1, 2, 3, 4, 5
C.BLIND = 6 -- only in Super Xros Wars
local STATUS = { [0x0A] = "ko", [0x0B] = C.CONFUSION, [0x0C] = C.POISON, [0x0D] = C.PARALYSIS, [0x0E] = C.SLEEP }
local STAT = { [5] = "atk", [6] = "def", [7] = "spirit", [8] = "spd" }

local function body(m) return m.main or m end -- the one with the HP
C.body = body

local function chance(percent, rng, of) return percent > rng(of or 100) - 1 end
local function short(v) return (v + 32768) % 65536 - 32768 end -- as a number of 16 bits
-- the program cuts off what is behind the point
local function whole(v) return v < 0 and math.ceil(v) or math.floor(v) end

function C.effect(skill, type)
  for _, e in ipairs(skill.effects or {}) do
    if e.type == type then return e end
  end
end

-- support (0x0224BA58, 0x0224B8E8; Dawn 0x02228FC0) ---------------------------
-- Every species has a trait that helps the Digimon directly beside it, as long as the one who gives it
-- stands. m.lends = { stat = value }, from C.lends. Only the player's side: the enemies get theirs in a wireless battle
-- alone (battle flag 0x40: DS 0x02245318, Dawn 0x02228520 and 0x0222FA44), and a fight against Chronomon in the
-- original shows none.
function C.lends(content, m)
  local base = content.species and content.species[m.id] and content.species[m.id].base
  local t = base and content.traits and content.traits[base.support]
  if not t then return nil end
  return { atk = t.bonus.atk, def = t.bonus.def, spirit = t.bonus.spirit, spd = t.bonus.spd }
end

function C.support(units)
  for _, m in ipairs(units) do
    m.support = nil
    for _, o in ipairs(units) do
      if
        not m.enemy
        and not o.enemy
        and o ~= m
        and o.lends
        and body(o).hp > 0
        and o.place
        and m.place
        and math.abs(o.place - m.place) == 1
      then
        m.support = m.support or {}
        for stat, v in pairs(o.lends) do
          m.support[stat] = (m.support[stat] or 0) + v
        end
      end
    end
  end
end

-- `enemy` is true or missing
local function sameSide(a, b) return (a.enemy or false) == (b.enemy or false) end

-- places ----------------------------------------------------------------------
-- Moving is free: the one whose turn it is trades places with whoever stands at `place` (or nobody) and can still act.
-- What it lends and gets from those beside it changes at once.
function C.move(units, m, place)
  if place < 1 or place > 5 or place == m.place then return false end
  for _, o in ipairs(units) do
    if o ~= m and sameSide(o, m) and o.place == place then
      o.place = m.place
      break
    end
  end
  m.place = place
  C.support(units)
  C.guards(units)
  return true
end

-- Protecting (Dawn, overlay 2, 0x02249138): one place of the own side, until the one who protects it acts again; hits
-- on it do half the damage unless they are critical.
function C.protect(units, m, place)
  m.protects = place
  C.guards(units)
end

function C.guards(units)
  for _, m in ipairs(units) do
    m.guarding = false
    for _, o in ipairs(units) do
      if o.protects and o.protects == m.place and sameSide(o, m) then m.guarding = true end
    end
  end
end

-- turn order (0x0224A0C8, 0x02249F64) -----------------------------------------
-- Everyone has a clock; the lowest acts and pays its step, 200000 / speed. When the fastest is more than five times as
-- fast as the slowest, the speeds are squeezed so that it is exactly five times.
-- units.reserve: those who wait behind the team. Their clocks run as well and their speed counts for the slowest and the
-- fastest, but their turns pass (World DS 0x0224A0C8 and 0x0223140C, seen in DeSmuME there and in Dawn).

-- All who have a clock, as the original lists them: the team, those who wait, the enemies. Answers the list and how many
-- are before those who wait. Eggs are no fighters.
local function clocks(units)
  local all, n = units.clocks or {}, 0
  units.clocks = all
  local function add(m)
    n = n + 1
    all[n] = m
  end
  for _, m in ipairs(units) do
    if not m.enemy then add(m) end
  end
  units.ahead = n
  for _, m in ipairs(units.reserve or {}) do
    if not m.egg then add(m) end
  end
  units.waiting = n - units.ahead
  for _, m in ipairs(units) do
    if m.enemy then add(m) end
  end
  for i = #all, n + 1, -1 do
    all[i] = nil
  end
  return all
end
local function waits(units, i) return i > units.ahead and i <= units.ahead + units.waiting end

function C.steps(units)
  C.support(units)
  local all = clocks(units)
  local lo, hi = math.huge, 0
  local function speed(m) return math.max(1, Rules.stat(m, "spd")) end
  for _, m in ipairs(all) do -- also those that are down
    lo, hi = math.min(lo, speed(m)), math.max(hi, speed(m))
  end
  for _, m in ipairs(all) do
    local s = speed(m)
    if hi > 5 * lo then s = lo + math.floor((s - lo) * math.floor(4000 * lo / (hi - lo)) / 1000) end
    m.step = math.floor(200000 / math.max(1, s))
    m.clock = m.clock or m.step -- a change of speed leaves the next turn where it is (0x02249E6C)
  end
end

-- Answers who it is and the number in the list
local function first(all)
  local best, at
  for i, m in ipairs(all) do
    if not (m.enemy and body(m).hp <= 0) and (not best or m.clock < best.clock) then
      best, at = m, i
    end
  end
  return best, at
end

-- Its turn: in Dawn and Dusk whoever had the same clock waits a little longer (0x0222AA58)
local function pay(all, m)
  if m.statusStays then
    for _, o in ipairs(all) do
      if o ~= m and o.clock == m.clock then o.clock = o.clock + 1 end
    end
  end
  m.clock = m.clock + m.step
end

-- The next one to act. A party member that is down lets its turns pass, so it does not catch up after a revival.
function C.next(units)
  C.steps(units)
  for _ = 1, 1000 do
    local m, at = first(units.clocks)
    if not m then return nil end
    pay(units.clocks, m)
    if body(m).hp > 0 and not waits(units, at) then return m end
  end
end

-- `new` comes from the reserve for `old`: it keeps its own clock and what is on it, so it acts when its turn comes.
function C.replace(_, units, old, new)
  for i, m in ipairs(units) do
    if m == old then units[i] = new end
  end
  old.support, old.guarding, old.protects = nil, false, nil
  C.steps(units)
  C.guards(units)
end

-- The next n turns, without changing anything; a part of a boss shows as the boss.
-- The screen asks in each picture, so the copies are used again; they keep no fighter.
local copies, sim = {}, {}
function C.preview(units, n)
  local out, all = {}, units.clocks or clocks(units)
  for i, m in ipairs(all) do
    local c = copies[i] or {}
    copies[i], sim[i] = c, c
    c.ref, c.enemy, c.hp, c.clock, c.step = body(m), m.enemy, body(m).hp, m.clock or 0, m.step or 1
    c.statusStays = m.statusStays
  end
  for _ = 1, 100 do
    local m, at = first(sim)
    if not m or #out == n then break end
    pay(sim, m)
    if m.hp > 0 and not waits(units, at) then out[#out + 1] = m.ref end
  end
  for i = #sim, 1, -1 do
    sim[i].ref, sim[i] = nil, nil
  end
  return out
end

-- start and end of a turn (0x0224F720, 0x0224F6D0, 0x0224F610) ----------------
-- Effects last for as many of the owner's own turns as the skill says. Returns nil when it can act, else the reason:
-- "confused", "paralysed", "asleep" or "disobeys".
-- tooStrong: its stage is above what the rank of the player can handle (Evolve.tooStrong).
function C.beginTurn(m, rng, tooStrong)
  m.protects = nil
  local function count(o)
    for k, mod in pairs(o.mods or {}) do
      if not mod.turns then -- stays, see setMod
      elseif mod.turns <= 0 then
        o.mods[k] = nil
      else
        mod.turns = mod.turns - 1
      end
    end
  end
  if not m.main then -- those of a boss count on the turns of the one with the HP
    count(m)
    for _, part in pairs(m.parts or {}) do
      count(part)
    end
  end
  local s = m.status
  if s then
    if s.turns <= 0 then
      m.status, s = nil, nil
    else
      s.turns = s.turns - 1
    end
  end
  local loyalty = m.enemy and Rules.wildLoyalty or m.loyalty or Rules.loyalty
  if s and s.id == C.SLEEP then return "asleep" end
  if s and s.id == C.CONFUSION and not chance(loyalty - 25, rng, 101) then return "confused" end
  if s and s.id == C.PARALYSIS and not chance(loyalty - 50, rng, 101) then return "paralysed" end
  if not m.enemy and loyalty < 33 and rng(4) == 1 or tooStrong and rng(3) == 1 then return "disobeys" end
end

local function hurt(m, n)
  m = body(m)
  m.hp = Num.clamp(m.hp - n, 0, m.stats.hp)
  if m.hp == 0 then
    m.status = nil
    if not m.enemy then m.loyalty = math.max(0, (m.loyalty or Rules.loyalty) - 5) end
  end
end

-- Poison takes a tenth of the full HP after what its owner did, and can knock it out. Returns the damage.
function C.endTurn(m)
  if m.hp <= 0 or not (m.status and m.status.id == C.POISON) then return nil end
  local n = math.max(1, math.floor(m.stats.hp / 10))
  hurt(m, n)
  return n
end

-- A large boss of Dawn and Dusk that changes instead of acting (overlay 2, 0x02248638 and 0x02248FB4; Dusk 0x02248838):
-- once its HP are below a share of the full ones, the part whose turn it is changes. "resist" shuffles its resistances
-- (16 times two of the eight change places), atk, def and spirit rise by a tenth. The next step counts for the whole
-- battle, one after the other. A part without HP of its own has -1 of -1 there, which is always below: so the parts,
-- quicker than the one with the HP, change on their very first turns. steps = content.game.changes, { [species with the
-- HP] = { { percent, { what, ... } }, ... } }; battle.changes counts. Returns true if it changed.
function C.change(m, steps, battle, rng)
  local boss = body(m)
  local step = m.enemy and steps and steps[boss.id] and steps[boss.id][(battle.changes or 0) + 1]
  if not step then return false end
  local hp, full = m.main and -1 or m.hp, m.main and 0 or m.stats.hp
  if hp >= math.floor(full * step[1] / 100) then return false end
  battle.changes = (battle.changes or 0) + 1
  for _, what in ipairs(step[2]) do
    if what == "resist" then
      local r = {}
      for e = 1, 8 do
        r[e] = m.resist and m.resist[e] or 500
      end
      for _ = 1, 16 do
        local a, b = rng(8), rng(8)
        r[a], r[b] = r[b], r[a]
      end
      m.resist = r
    else
      m.stats[what] = m.stats[what] + math.floor(m.stats[what] / 10)
    end
  end
  return true
end

-- When a fight begins: C.prepare may still change where the enemies stand, C.begin makes everyone ready.
function C.prepare() end
function C.begin(content, units)
  C.clear(units)
  C.clear(units.reserve or {})
  for _, m in ipairs(clocks(units)) do
    m.lends, m.statusStays = C.lends(content, m), content.game.statusStays
  end
  C.steps(units)
end

-- One side was taken by surprise: all of the other act once before any of it, however fast it is. Among themselves they
-- keep their order, and from their next turn on the speed counts as ever. enemies: is it they who begin?
local GAP = 10 -- between two clocks, see `pay`
function C.surprise(units, enemies)
  local list, limit = {}, math.huge
  for i, m in ipairs(units) do
    if body(m).hp > 0 then
      if (m.enemy or false) == enemies then
        list[#list + 1] = { m = m, i = i }
      else
        limit = math.min(limit, m.clock)
      end
    end
  end
  table.sort(list, function(a, b)
    if a.m.clock ~= b.m.clock then return a.m.clock < b.m.clock end
    return a.i < b.i
  end)
  for i = #list, 1, -1 do
    local m = list[i].m
    m.clock = math.min(m.clock, limit - GAP)
    limit = m.clock
  end
end

function C.clear(units)
  for _, m in ipairs(units) do
    m.clock, m.step, m.status, m.mods, m.guarding, m.protects, m.support, m.lends =
      nil, nil, nil, nil, nil, nil, nil, nil
    m.ails, m.plan = nil, nil -- only mods have such: src/ails.lua, src/plans.lua
  end
end

-- skills ----------------------------------------------------------------------
-- The Digimon a skill (or an item, content.items) reaches when it is aimed at `target`, from the skill's five places.
-- Every part of a large boss counts: an attack hits each one covered, with its own defence, and all that damage goes to
-- the one with the HP.
function C.reach(side, skill, target)
  local at, byPlace = (skill.all and not skill.itself or not target) and 3 or target.place, {}
  local fallen = C.effect(skill, 0x12) ~= nil or skill.effect == "revive" -- reviving looks for those who are down
  for _, m in ipairs(side) do
    byPlace[m.place] = m
    for place, part in pairs(m.parts or {}) do
      byPlace[place] = part
    end
  end
  local mask, out, seen = skill.targets == 0 and 4 or skill.targets, {}, {}
  for bit = 4, 0, -1 do -- from the left to the right
    local m = math.floor(mask / 2 ^ bit) % 2 == 1 and byPlace[at + 2 - bit]
    if m and (body(m).hp > 0) ~= fallen and not seen[m] then
      out[#out + 1], seen[m] = m, true
    end
  end
  if #out == 0 and target then out[1] = target end
  local places = 0
  for _ in pairs(C.covers(skill, target)) do
    places = places + 1
  end
  out.one = places == 1 -- it covers a single place, see C.use
  return out
end

-- The number behind "Effect" where a skill is chosen, as in the original: only what does damage has one, else nil
function C.power(skill)
  local e = skill.kind == 0 and skill.effects and skill.effects[1]
  return e and e.value or nil
end

-- Whom one can aim at on a side: everybody still there, each part of a large boss for itself, from the left to the
-- right. Answers the list and the number in it of the first of the side that is there (of a boss the part with the HP).
function C.aims(side)
  local out, first, at = {}, nil, 1
  for _, m in ipairs(side) do
    if m.hp > 0 then
      first = first or m
      out[#out + 1] = m
      for _, part in pairs(m.parts or {}) do
        out[#out + 1] = part
      end
    end
  end
  table.sort(out, function(a, b) return a.place < b.place end)
  for i, m in ipairs(out) do
    if m == first then at = i end
  end
  return out, at
end

-- Where a skill can be aimed at on a side, from the left to the right, and the number in the list where one begins. The
-- whole of what it covers moves by one place and stays on the field (Dawn 0x02234644), so its middle may lie on an
-- empty place: such a target is { place, enemy, over = a unit it covers }. One begins where it covers the most, first
-- as it is, then one place to the left, to the right, two to the left, to the right (0x022339E0), on one's own side
-- from the left (0x022337B8). Ours leaves out where it would reach nobody; there the original does not let one confirm.
-- One for all places (skill.all) does not move. down: those who are down are asked for, as by an item that revives.
function C.places(side, skill, down)
  local own, list = skill.own or false, {}
  local function add(at, places)
    local n, unit, over = 0, nil, nil
    for _, m in ipairs(down and side or C.aims(side)) do
      if m.place == at then unit = m end
      if places[m.place] then
        if not over or math.abs(m.place - at) < math.abs(over.place - at) then over = m end
        if own or not m.main then n = n + 1 end
      end
    end
    if over then
      list[#list + 1] = { at = at, n = n, target = unit or { place = at, enemy = side[1].enemy, over = over } }
    end
  end
  if skill.all then
    add(3, C.covers(skill))
  else
    for _, w in ipairs(C.windows(skill)) do
      add(w.at, w.places)
    end
  end
  local out, best, from = {}, nil, 1
  for i, w in ipairs(list) do
    out[i] = w.target
    local d = w.at - 3
    local rank = own and (d == 0 and -9 or d) or (d < 0 and -2 * d - 1 or 2 * d)
    if not best or w.n > best.n or w.n == best.n and rank < best.rank then
      best, from = { n = w.n, rank = rank }, i
    end
  end
  return out, from
end

-- Which of these targets covers the place of m, who was touched on the screen, and is nearest to it; nil: none does.
-- what: the skill or item.
function C.aimOn(targets, what, m)
  local best, near
  for i, t in ipairs(targets) do
    local d = math.abs(t.place - m.place)
    if (what and C.covers(what, t)[m.place] or not what and d == 0) and (not near or d < near) then
      best, near = i, d
    end
  end
  return best
end

-- The same list with a boss in it only once, for what belongs to the whole of it and for the screens.
function C.whole(list)
  local out, seen = {}, {}
  for _, m in ipairs(list) do
    m = body(m)
    if not seen[m] then
      out[#out + 1], seen[m] = m, true
    end
  end
  return out
end

-- The places { [1..5] = true } it covers then, whether somebody stands there or not.
function C.covers(skill, target)
  local at, mask, out =
    (skill.all and not skill.itself or not target) and 3 or target.place, skill.targets == 0 and 4 or skill.targets, {}
  for bit = 0, 4 do
    local place = at + 2 - bit
    if math.floor(mask / 2 ^ bit) % 2 == 1 and place >= 1 and place <= 5 then out[place] = true end
  end
  return out
end

-- Chance in 1000 left after what equipment protects from.
local function guarded(m, id, value) return value - (m.gear and m.gear.statusResist[id] or 0) end

local function immune(m, id) return m.gear and m.gear.immune and m.gear.immune[id] or false end

-- In Dawn and Dusk confusion, paralysis and sleep do not replace another status. One looks for it at the part of a boss,
-- which never has one.
local function refuses(m, id)
  return m.statusStays
    and m.status
    and not m.main
    and m.status.id ~= id
    and (id == C.CONFUSION or id == C.PARALYSIS or id == C.SLEEP)
end

local function setStatus(m, id, turns)
  if id == "ko" then return hurt(m, body(m).hp) end
  if immune(m, id) then return end
  local kept = refuses(m, id)
  m = body(m)
  if m.status and not (m.waking and id == C.SLEEP) and (m.status.id == id or kept) then return end
  m.status = { id = id, turns = turns }
  if id == C.STAGGER then m.clock = (m.clock or 0) + (m.step or 0) end -- its next turn comes one turn later
end

-- A changed stat (0x0224C92C). On a boss it changes by the same for every part. Each Digimon counts the turns of the
-- last change only: one of another kind that it had before is not counted any more and stays until the end of the fight
-- or until the same kind comes again. of: { [element] = true }, those that a change of all resistances reaches; nil = all
local function setMod(m, key, add, turns, void, of)
  m = body(m)
  local function set(o)
    o.mods = o.mods or {}
    for k, mod in pairs(o.mods) do
      if k ~= key then mod.turns = nil end
    end
    o.mods.counter = nil -- striking back ends with the next change
    if void then return end -- the old value stays
    local all, one = o.mods.resist, tonumber(key:match("^resist(%d)$"))
    if key == "resist" then -- instead of those to a single element, too
      for k in pairs(o.mods) do
        local e = tonumber(k:match("^resist(%d)$"))
        if e and (not of or of[e]) then o.mods[k] = nil end
      end
    elseif one and all then -- instead of its share of the one to all
      local rest = {}
      for e = 1, 8 do
        rest[e] = e ~= one and (not all.of or all.of[e]) or nil
      end
      o.mods.resist = { add = all.add, turns = all.turns, of = rest }
    end
    o.mods[key] = { add = add, turns = turns, of = of } -- replaces an earlier one
  end
  set(m)
  for _, part in pairs(m.parts or {}) do
    set(part)
  end
end

local HALF = { [2] = true, [3] = true, [4] = true, [5] = true } -- Dark, Fire, Earth, Wind
-- Is this mistake of the original put right here? fixes = { [id] = false } where it is not, see src/fixes.lua
local function right(fixes, id) return not fixes or fixes[id] ~= false end

-- Stat and status effects of one skill on one Digimon (attacks 0x0224E450, others 0x0224EC20). Results go into `r`.
local function sideEffects(a, m, skill, rng, r, fixes)
  local turns = skill.turns and skill.turns + (a.gear and a.gear.turns or 0)
  local function power(x) return 5 * x.level + Rules.stat(x, "spirit") end
  -- Attacks always change stats; other skills compare level and spirit, and always work on the own side.
  local attack, change, drew = skill.kind == 0, nil, 0
  -- all = 101 for a changed stat in Dawn and Dusk (0x02249544), whose chance is a little higher that way
  local function works(guard, never, all)
    local n = never and 0 or whole((all or 100) * power(a) / math.max(1, power(m) + guard))
    return chance(skill.own and 100 or n, rng)
  end
  for _, e in ipairs(skill.effects) do
    local who = body(m)
    if who.hp <= 0 then return end
    local stat = STAT[e.type]
    if e.idle then -- the program passes over it
    elseif stat or e.type == 0x0F or e.type == 9 then
      drew = drew + 1
      -- One change for each use: of two the second. One that fails sets it back to nothing (0x0224EC58, the kind is
      -- noted before the roll) some only change the resistance to one element
      local what = (stat or (e.type == 9 and "counter" or "resist")) .. (e.element or "")
      change = { what, change and change[2] or 0, change and change[3] or 0 }
      if works(0, false, a.affinity and 101) or attack then -- for an attack the draw decides nothing
        local add = stat and e.percent and whole(m.stats[stat] * e.value / 100) or e.value
        change = { what, add, skill.turns, e.void } -- Skill Adept and Skill Master only make a status last longer
        r[#r + 1] = { who = who, mod = stat or (e.type == 9 and "counter" or "resist"), up = e.value > 0 }
      else
        r[#r + 1] = { who = who, miss = true }
      end
    elseif STATUS[e.type] then
      drew = drew + 1
      -- What protects from it counts against the value of an attack, but against the power of the user of another skill
      local guard = e.value - guarded(m, STATUS[e.type], e.value)
      -- a chance of 0 then (0x0224E688, 0x0224EFB4)
      local never = immune(m, STATUS[e.type]) or refuses(m, STATUS[e.type])
      if
        attack and chance(never and 0 or e.value - guard, rng, 1000)
        or not attack and works(guard, never) and chance(e.value, rng, 1000)
      then
        if attack and e.type == 0x0A and not right(fixes, "ko") then
          who.status = { id = C.FAINT, turns = turns } -- without losing its HP: it goes on, see src/fixes.lua "ko"
        else
          setStatus(m, STATUS[e.type], turns)
          r[#r + 1] = { who = who, status = STATUS[e.type], down = who.hp == 0 }
        end
      elseif skill.kind ~= 0 then
        r[#r + 1] = { who = who, miss = true }
      end
    end
  end
  if attack and drew == 0 and body(m).hp > 0 then rng(1000) end -- it draws for nothing, too
  if change then
    -- In Dawn and Dusk a change of all resistances reaches only four of the eight (0x0224C22C, src/fixes.lua "resist")
    local of = change[1] == "resist" and a.affinity and not right(fixes, "resist") and HALF or nil
    setMod(m, change[1], change[2], change[3], change[4], of)
  end
end

-- MP a skill takes from this one; some traits make it cheaper.
function C.cost(m, skill)
  local sp = skill.sp or 0
  return math.max(0, sp - Rules.share(m.gear, "cost", sp, m.gear and m.gear.cost))
end

local function healed(a, n) return math.min(9999, n + Rules.share(a.gear, "heal", n, a.gear and a.gear.heal)) end
-- What the Digivolve Disk does grows with the traits Friend Power and Finishing Power (0x0224CCA0).
local function disk(a, skill, n)
  return skill.disk and a.gear and a.gear.disk and math.min(9999, n + Rules.share(a.gear, "disk", n, a.gear.disk)) or n
end

-- The skill that a Digivolve Disk (0x0224CFF8) sets free: one for each race and, for those above the first stage,
-- another. It costs no MP.
function C.diskSkill(content, race, stage)
  local s = content.skills[content.game.disk.first + 2 * race + (stage > 1 and 1 or 0)]
  return s and setmetatable({ sp = 0, disk = true }, { __index = s })
end

-- A skill without damage on one target: revives, heals, gives MP, cures; then what else it does
local function help(a, t, skill, rng, r, fixes)
  local m, part = body(t), t.main ~= nil
  local revived = false
  for _, e in ipairs(skill.effects) do
    if e.type == 0x12 then
      if m.hp <= 0 then
        revived = true
        r[#r + 1] = { who = m, revived = true }
      end
    elseif e.type == 0x10 and (m.hp > 0 or revived) then
      -- a part has -1 HP (0x02080C64)
      local n = e.percent and short(whole((part and -1 or m.stats.hp) * e.value / 100)) or e.value
      n = math.min(m.stats.hp - m.hp, disk(a, skill, healed(a, n)))
      m.hp = m.hp + n
      r[#r + 1] = { who = m, heal = n }
    elseif e.type == 0x11 and m.hp > 0 and m.sp >= 0 then
      -- the traits count here too (0x02080D98)
      local n = math.min(m.stats.sp - m.sp, disk(a, skill, healed(a, Rules.heal(e, m.stats.sp))))
      m.sp = m.sp + n
      r[#r + 1] = { who = m, sp = n }
    elseif
      (e.type == 0x14 or e.type == 0x13)
      and m.status
      and not part
      and (e.type == 0x14 and m.status.id ~= C.FAINT or m.status.id == C.POISON)
    then
      m.status = nil
      r[#r + 1] = { who = m, cured = true }
    end
  end
  if revived then m.hp = math.max(1, m.hp) end
  if skill.kind ~= 2 then sideEffects(a, t, skill, rng, r, fixes) end
end

-- An attack that hits several times strikes one place after the other, each chosen for itself.
local function strikes(skill)
  return C.effect(skill, 1) or skill.kind == 0 and (C.effect(skill, 2) or C.effect(skill, 3)) or nil
end
function C.hits(skill) return strikes(skill) and math.max(1, skill.hits or 1) or 1 end

-- Whom hit n goes to in Dawn and Dusk when the one at its only place has fallen (0x02249800): to one chosen for a later
-- hit, else to the first of the side that stands. The original begins to look at hit 2n - 1, so only the second of three
-- or more finds a later one.
local function goesOn(targets, side, n)
  local picks = targets.picks or {}
  for i = 2 * n - 1, #picks do
    local m = picks[i][1]
    if m and (body(m).hp or 0) > 0 then return picks[i] end
  end
  for _, m in ipairs(side or {}) do
    if m.hp > 0 then return { m, one = true } end
  end
  return targets
end

-- How the attacker a and those in the results from number `from` on are after one hit, see C.use
local function after(a, r, from, back)
  local out, seen = {}, {}
  local function add(m, hp)
    if not seen[m] then
      out[#out + 1], seen[m] = { who = m, hp = hp, sp = m.sp, status = m.status }, true
    end
  end
  add(body(a), back == 0 and body(a).hp or math.max(1, math.min(body(a).stats.hp, body(a).hp + back)))
  for i = from, #r do
    add(r[i].who, r[i].who.hp)
  end
  return out
end

-- Use a skill on the Digimon it reaches. Changes them and returns what happened, in order:
--   { who, damage, crit } | { who, miss } | { who, heal } | { who, sp } | { who, status } | { who, mod, up } |
--   { who, cured } | { who, revived }; down = true when that knocked it out.
-- side: all those it could be aimed at. targets.picks = { [n] = those that hit n reaches }, without it all hits go to
-- `targets`. The results have `strikes`, one for each hit that found somebody: { on = those it reached, from, to = the
-- numbers of its results, after = { { who, hp, sp, status } } as they are then }.
-- fixes: { ko = false, resist = false } does what the original does, see src/fixes.lua.
function C.use(a, skill, targets, rng, side, fixes)
  local r = {}
  if a.sp and a.sp >= 0 then a.sp = math.max(0, a.sp - C.cost(a, skill)) end -- below 0: never runs out
  -- some of Dawn and Dusk only drain (0x02249D58)
  local hit = strikes(skill)
  if not hit then
    for _, t in ipairs(targets) do -- each part of a boss for itself, all for its HP and status
      help(a, t, skill, rng, r, fixes)
    end
    return r
  end
  local hp, sp = C.effect(skill, 2), C.effect(skill, 3)
  local back = 0 -- HP that come back to the attacker, or that it loses: after all hits
  -- Dawn and Dusk (0x0224BF4C): `left` is what the attacker has left after those that strike back. Is that nothing any
  -- more, the first target of each further hit loses no HP. What strikes back in one hit is taken off `left` again with
  -- everything that is written down after it. In a fight against a large boss it is always the HP of the boss that are
  -- looked at, whoever attacks.
  local landed, left, late, big = 0, body(a).hp, a.affinity ~= nil, targets[1] and body(targets[1])
  if big and big.parts then left = big.hp end
  r.strikes = {}
  for n = 1, C.hits(skill) do
    local on, from = targets.picks and targets.picks[n] or targets, #r + 1
    local got, struck, written = 0, 0, 0
    local function write()
      left, written = left - struck, written + 1
    end
    if late and on.one and (body(on[1]).hp or 0) <= 0 then on = goesOn(targets, side, n) end
    for _, m in ipairs(on) do
      local who = body(m)
      if late and who.status and who.status.id == C.FAINT then -- no longer a target
        who.status.turns = 0
      elseif (who.hp or 0) > 0 then -- nobody may stand there any more
        local dmg, crit = Rules.damage(a, m, skill, hit.value, rng, landed)
        if not dmg then
          r[#r + 1] = { who = who, miss = true }
          write()
        else
          dmg = disk(a, skill, dmg)
          if a.ails or who.ails then dmg = Ails.damage(a, m, dmg) end
          -- What it drains is limited by the HP there are. A part of a boss counts as one with -1 HP: that costs the
          -- attacker 1 (0x0224E27C)
          local drained = hp and math.min(m.main and -1 or who.hp, math.floor(dmg * hp.value / 100)) or 0
          local sip = sp and math.floor(dmg * sp.value / 100) or 0
          if sp and not m.main and m.sp >= 0 then sip = math.min(m.sp, sip) end
          local own = m.status -- of a boss only the part with the HP has one
          got = got + drained
          local last = dmg + got >= who.hp -- 0x0224E390; what was drained counts as well
          landed = landed + 1
          local lost = late and written == 0 and left <= 0 and 0 or dmg
          hurt(m, lost)
          r[#r + 1] = { who = who, damage = lost, crit = crit, down = who.hp == 0 }
          back = back + drained
          if sp and a.sp >= 0 then a.sp = math.min(a.stats.sp, a.sp + sip) end
          if who.hp > 0 and not last then
            local wakes = own and own.id == C.SLEEP -- a hit wakes it up
            -- in Dawn and Dusk only after the skill has asked for its status: it can fall asleep again, but not get
            -- another (0x0224A59C)
            if wakes and who.statusStays then
              who.waking = true
            elseif wakes then
              who.status = nil
            end
            local counter = m.mods and m.mods.counter
            if counter and chance(50, rng) then
              local n = math.max(1, math.floor(dmg * counter.add / 100))
              back, struck = back - n, struck + n
              r[#r + 1] = { who = body(a), damage = n, down = body(a).hp + back <= 0 }
            end
            local before = #r
            sideEffects(a, m, skill, rng, r, fixes)
            who.waking = nil
            local faint = who.status and who.status.id == C.FAINT
            if wakes and who.status == own then who.status = nil end
            local given, open = false, not own
            for i = before + 1, #r do
              if not r[i].miss then write() end
              given = given or r[i].status ~= nil
              -- a changed stat is written down first, and with it that it woke up
              open = open or late and wakes and r[i].mod ~= nil
            end
            if
              who.hp > 0
              and open
              and not faint
              and (not given or late and m.main) -- a part has no status of its own to see there (0x0224A6E4)
              and chance(immune(m, C.STAGGER) and 0 or guarded(m, C.STAGGER, skill.stagger or 0), rng)
            then
              setStatus(m, C.STAGGER, 0)
              r[#r + 1] = { who = who, status = C.STAGGER }
              write()
            end
          end
          write()
        end
      end
    end
    if #r >= from then
      r.strikes[#r.strikes + 1] = { on = on, from = from, to = #r, after = after(a, r, from, back) }
    end
  end
  if back ~= 0 then hurt(a, -back) end
  return r
end

-- running (0x0224D044) and wild choices (0x02250E28) --------------------------
-- A target chosen here is one of the units or, for a skill that covers several places, only { place } in the middle of
-- them.
function C.canRun(m, enemies, rng)
  local sum, n = 0, 0
  for _, e in ipairs(enemies) do
    if e.hp > 0 then
      sum, n = sum + Rules.stat(e, "spd"), n + 1
    end
  end
  local faster = Rules.stat(m, "spd") > math.floor(sum / math.max(1, n))
  return chance((faster and Rules.run.faster or Rules.run.slower) + (m.gear and m.gear.run or 0), rng, 106)
end

local function living(list)
  local out = {}
  for _, m in ipairs(list) do
    if m.hp > 0 then out[#out + 1] = m end
  end
  return out
end

-- Those with the most (or, sign -1, the least) of what `value` tells; one of them by chance
local function extreme(list, value, rng, sign)
  local best, out = nil, {}
  for _, m in ipairs(list) do
    local v = value(m) * (sign or 1)
    if not best or v > best then
      best, out = v, { m }
    elseif v == best then
      out[#out + 1] = m
    end
  end
  return out[rng(#out)]
end

-- As the original looks for the highest level and the lowest HP (0x0224FBB0): from the first to the last, and whoever
-- was the best so far stays in the draw when a better one comes.
local function soFar(list, value, rng, sign)
  local best, out = nil, {}
  for _, m in ipairs(list) do
    local v = value(m) * (sign or 1)
    if not best or v >= best then
      best, out[#out + 1] = v, m
    end
  end
  return out[rng(#out)]
end

-- Anyone who stands, as the original draws (0x02250CF0)
local function anyone(list, rng)
  local n = rng(98)
  return list[#list == 2 and (n <= 50 and 1 or 2) or #list > 2 and (n <= 33 and 1 or n <= 66 and 2 or 3) or 1]
end

-- Where a skill for several places can be put so that all of its places are on the field, from the first place on: {
-- at, places = { [1..5] = true } }
local function windows(skill)
  local mask, bits, out = (skill.targets or 0) == 0 and 4 or skill.targets, 0, {}
  for bit = 0, 4 do
    bits = bits + math.floor(mask / 2 ^ bit) % 2
  end
  for at = -1, 7 do
    local places, n = C.covers(skill, { place = at }), 0
    for _ in pairs(places) do
      n = n + 1
    end
    if n == bits then out[#out + 1] = { at = at, places = places } end
  end
  return out, bits
end
C.windows = windows

-- Those of the windows that reach the most of `side`, and how many that is.
local function widest(skill, side, list)
  local best, out = 0, {}
  for _, w in ipairs(list) do
    local n = 0
    for _, m in ipairs(side) do
      if w.places[m.place] then n = n + 1 end
    end
    if n > best then
      best, out = n, { w }
    elseif n == best then
      out[#out + 1] = w
    end
  end
  return out, best
end

-- Aimed at `m`, a skill for several places always covers all of them: at the edge it moves inwards, and one for two
-- places takes the other one to the left or to the right by chance.
local function around(skill, m, rng)
  local list, bits = windows(skill)
  if bits < 2 or skill.all or not m.place or #list == 0 then return m end
  local with = {}
  for _, w in ipairs(list) do
    if w.places[m.place] then with[#with + 1] = w end
  end
  if #with == 0 then return m end
  local w
  if m.place == 1 then
    w = list[1]
  elseif m.place == 5 then
    w = list[#list]
  elseif bits == 2 then
    w = with[rng(100) % 2 == 0 and 1 or #with]
  elseif bits == 3 then
    w = list[math.min(m.place - 1, #list)]
  else
    w = list[(skill.targets % 2 == 1 or rng(100) % 2 == 0) and #list or 1]
  end
  return w.at == m.place and m or { place = w.at }
end

-- Skills other than attacks (0x0224F82C). `side` are those it can be aimed at.
local function aim(skill, side, rng, late)
  local list = living(side)
  if skill.all or #list == 0 then return list[1] end
  local all, bits = windows(skill)
  if bits > 1 then -- the places where it reaches the most, if that is two or more
    local out, best = widest(skill, list, all)
    -- for the own side the draw goes by how many it reaches, not by how many such places there are (0x0224FDF0; no
    -- longer in Dawn and Dusk, 0x0224D130)
    if best > 1 then
      return { place = out[#out == 1 and 1 or math.min(#out, rng(skill.own and not late and best or #out))].at }
    end
  end
  local type = skill.effects[1] and skill.effects[1].type
  local stat = STAT[type]
  local function hp(m) return m.hp end
  local function level(m) return m.level end
  local function now(m) return m.stats[stat] + (m.mods and m.mods[stat] and m.mods[stat].add or 0) end -- without help
  if skill.own then
    if stat then return extreme(list, now, rng, -1) end -- help for the weakest
    if type == 9 then return extreme(list, hp, rng) end
    return list[rng(#list)]
  end
  if stat and stat ~= "def" then return extreme(list, now, rng) end
  if stat == "def" or type == 0x0C then
    for _ = 1, 2 do
      if rng(124) < 81 then return soFar(list, level, rng) end
      if rng(124) < 66 then return soFar(list, hp, rng, -1) end
    end
    return anyone(list, rng)
  end
  return soFar(list, level, rng)
end

-- Where a heal does some good: at the one of the side with the smallest share of its HP among those who need it, nil
-- when nobody does. Ours, as the original never gets that far (see C.again); its healing skill (C.choose) looks for the
-- weakest, too.
local function needing(skill, own, rng)
  local raises, best, share = C.effect(skill, 0x12), nil, nil
  for _, m in ipairs(own) do
    local needs = raises and m.hp <= 0
    if not raises and m.hp > 0 then
      for _, e in ipairs(skill.effects) do
        needs = needs
          or e.type == 0x10 and m.hp < m.stats.hp
          or m.status and (e.type == 0x14 or e.type == 0x13 and m.status.id == C.POISON)
      end
    end
    if needs and (not best or m.hp / m.stats.hp < share) then
      best, share = m, m.hp / m.stats.hp
    end
  end
  return best and around(skill, best, rng)
end

-- Where its healing skill goes: at the edge it moves inwards; else mostly as far to the right as it still reaches the
-- weak one, sometimes anywhere that does (0x022509BC, Dawn 0x0224C524)
local function healAt(skill, m, rng)
  local list, bits = windows(skill)
  if bits < 2 or bits == 5 or m.place == 1 or m.place == 5 then return around(skill, m, rng) end
  local with = {}
  for _, w in ipairs(list) do
    if w.places[m.place] then with[#with + 1] = w end
  end
  if #with == 0 then return m end
  return { place = with[rng(219) < 178 and #with or rng(#with)].at }
end

-- What a wild Digimon does: returns skill, target. First its healing skill (about one time in ten) when one of its side
-- has a third of its HP or less; else one of its skills by their weights, where a skill of fixed places counts only
-- while somebody stands there (0x02250718). MP is not asked for. A heal among the usual skills gives nil: see C.again;
-- with `heals` (the fix "heal", src/fixes.lua) it is used, and counts only while somebody needs it.
function C.choose(a, own, foes, basic, rng, heals)
  if a.healSkill and a.healSkill.kind == 2 then -- some of Dawn and Dusk have an attack there, never used (0x0224C4EC)
    local weak
    for _, m in ipairs(living(own)) do
      if m.hp <= m.stats.hp / 3 and (not weak or m.hp < weak.hp) then weak = m end
    end
    if weak and chance(71, rng, 220) and chance(71, rng, 220) then
      return a.healSkill, healAt(a.healSkill, weak, rng)
    end
  end
  local total, skill = 0, basic
  local function weight(s, i)
    for k = 1, i - 1 do -- one that stands there twice: its weight is already that of both (Patamon in Dawn and Dusk)
      if a.skills[k] == s then return 0 end
    end
    if heals and s.kind == 2 and not needing(s, own, rng) then return 0 end
    if s.all then
      local covered, stands = C.covers(s), false
      for _, m in ipairs(living(s.own and own or foes)) do
        stands = stands or covered[m.place]
      end
      if not stands then return 0 end
    end
    return a.weights and (a.weights[s.id] or 0) or 1
  end
  for i, s in ipairs(a.skills or {}) do
    total = total + weight(s, i)
  end
  if total > 0 then
    local n = rng(total)
    for i, s in ipairs(a.skills) do
      n = n - weight(s, i)
      if n <= 0 then
        skill = s
        break
      end
    end
  end
  if skill.kind == 2 then
    if heals then return skill, needing(skill, own, rng) end
    return nil
  end
  if skill.kind ~= 0 then
    if skill.itself then return skill, a end
    local target = aim(skill, skill.own and own or foes, rng, a.affinity ~= nil)
    return skill, target and target.hp and around(skill, target, rng) or target
  end
  -- Attacks (0x0225018C, Dawn 0x0224CA44): a quarter of those for several places goes where most stand, of equal ones
  -- where the levels are higher, also when nobody stands in the middle of it. The others are aimed at anyone
  -- (0x02250CF0).
  local list = living(skill.own and own or foes)
  if #list == 0 or skill.all then return skill, list[1] end
  local all, bits = windows(skill)
  if bits > 1 then
    local out, best = widest(skill, list, all)
    if best > 1 and rng(220) >= 110 and rng(220) >= 110 then
      return skill,
        {
          place = extreme(out, function(w)
            local sum = 0
            for _, m in ipairs(list) do
              if w.places[m.place] then sum = sum + m.level end
            end
            return sum
          end, rng).at,
        }
    end
  end
  return skill, around(skill, anyone(list, rng), rng)
end

-- When the choice falls on a heal among its usual skills, the original writes no action down (0x02250E28, Dawn
-- 0x0224C390), and what stands there from the turn before is carried out once more, by the one who did it and on the
-- same places: seen in a fight in the original. `last` = { who, skill, target } of the turn before; returns the same or
-- nil when nobody can do it or there is nobody to reach.
function C.again(last, units)
  if not last or not last.skill or C.body(last.who).hp <= 0 then return nil end
  local side = {}
  for _, m in ipairs(units) do
    if (not m.enemy) == ((not last.who.enemy) == (last.skill.own or false)) then side[#side + 1] = m end
  end
  local target, picked = last.place and { place = last.place } or last.target, nil
  for i, t in ipairs(last.picked or {}) do
    picked = picked or {}
    picked[i] = { place = t.place }
  end
  for _, t in ipairs(picked or { target }) do
    for _, m in ipairs(C.reach(side, last.skill, t)) do
      if (m.hp or 0) > 0 then return last.who, last.skill, target, picked end
    end
  end
end

return C
