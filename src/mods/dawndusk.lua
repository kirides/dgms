-- Mod "dawndusk": brings the Digimon of Dawn and Dusk to World DS. Which ones, and the numbers: data/mods/dawndusk/.
-- A new Digimon has the number it has there plus Mods.FIRST, and so has a new skill. A form stays reachable the way it
-- is there; its stats, skills and what it leaves are put on the scale of World DS.
local Lang = require("src.lang")
local Mods = require("src.mods")
local Quests = require("src.quests")
local Rules = require("data.rules")

local STATUS = { [0x0A] = true, [0x0B] = true, [0x0C] = true, [0x0D] = true, [0x0E] = true }
local SPEED = 1013 -- a kind of condition that World DS does not have
local STATS = { [11] = "atk", [12] = "def", [13] = "spd", [14] = "spirit" } -- conditions on stats, there
-- Kinds of conditions, there = here; false: always met there
local NEEDS = {
  [11] = 11,
  [12] = 12,
  [13] = SPEED,
  [14] = 13,
  [15] = 14,
  [16] = false,
  [17] = false,
  [18] = 17,
  [19] = 18,
  [20] = 19,
  [21] = 20,
  [22] = 21,
  [23] = false,
  [24] = 23,
}
for t = 2, 10 do
  NEEDS[t] = t -- EXP
end

local function round(v) return math.floor(v + 0.5) end
local function clamp(v, lo, hi) return math.max(lo, math.min(hi, v)) end

return function(add)
  local mod, content = add.mod, add.content
  local B = mod.balance
  local guest, bank = add.guest()
  local lab = guest.lab

  local function species(id) return id and (mod.species[id] or Mods.FIRST + id) end
  local function known(id) return guest.species[id] and guest.species[id].listed end

  -- links: all digivolutions there, { from, to, level, needs } with the numbers of there, ways[to]: into one form
  local links, ways, armor = {}, {}, {}
  local function link(from, to, level, needs)
    local l = { from = from, to = to, level = level, needs = needs }
    links[#links + 1] = l
    ways[to] = ways[to] or {}
    table.insert(ways[to], l)
  end
  for id = 0, guest.count - 1 do
    if known(id) then
      for _, e in ipairs(guest.species[id].evolutions) do
        if known(e.target) then link(id, e.target, e.level, e.needs) end
      end
    end
  end
  local lined = {} -- forms that have a line of their own there
  for id in pairs(ways) do
    lined[id] = true
  end
  -- { type, value } of a recipe: the first one is the level
  local function recipe(from, to, needs, more)
    local level, rest = 1, { more }
    for _, n in ipairs(needs) do
      if n.type == 1 then
        level = n.value
      else
        rest[#rest + 1] = n
      end
    end
    link(from, to, level, rest)
  end
  for _, j in ipairs(mod.joined) do
    for _, e in ipairs(lab.dna[j[1]] or {}) do
      if e.id == j[2] and e.with == j[3] then recipe(j[1], j[2], e.needs, { type = 21, value = j[3] }) end
    end
  end
  for id = 0, guest.count - 1 do
    for _, e in ipairs(known(id) and lab.armor[id] or {}) do
      armor[e.id] = true
      recipe(id, e.id, e.needs, { type = 20, value = e.item })
    end
  end

  local function stage(id) return armor[id] and 5 or Quests.stage(guest, id) end
  -- The conditions of a digivolution of there, here
  local function conditions(link)
    local out = {}
    for _, n in ipairs(link.needs) do
      local t, v = NEEDS[n.type], n.value
      if n.type >= 2 and n.type <= 10 then
        v = math.floor(v / 10)
      elseif STATS[n.type] then
        v = round(v * B.stats[stage(link.from)][STATS[n.type]]) -- the same share of what it has itself
      elseif n.type == 20 then
        v = mod.items[v]
      elseif n.type == 21 or n.type == 22 then
        v = v ~= link.to and species(v) -- never the form itself: nobody could begin
      end
      if t and v then out[#out + 1] = { type = t, value = v } end
    end
    if #out == 0 then out[1] = { type = 0, value = 0 } end
    return out
  end

  local function level(id)
    local least
    for _, l in ipairs(ways[id] or {}) do
      least = math.min(least or l.level, l.level)
    end
    return least and math.min(B.most, least + B.above) or B.level[stage(id)]
  end

  -- Which form it goes back to: there it is written down but for those that only two make together. One of the same
  -- stage is no step back, then it is the one before that.
  local function before(id)
    local back = guest.species[id].degeneratesTo or ways[id] and ways[id][1].from
    if back and stage(back) == stage(id) then back = guest.species[back].degeneratesTo or back end
    return back and known(back) and back or nil
  end

  -- skills ------------------------------------------------------------------------------------------------------------
  local S = B.skill
  local function covers(s)
    local n = 0
    for bit = 0, 4 do
      n = n + math.floor(s.targets / 2 ^ bit) % 2
    end
    return math.max(1, n)
  end

  local function skillHere(id)
    local s, attack = guest.skills[id], guest.skills[id].kind == 0
    local out = {}
    for k, v in pairs(s) do
      out[k] = v
    end
    out.id, out.from, out.level, out.effects = Mods.FIRST + id, bank + id, nil, {}
    out.element = 0 -- only attacks have one here
    out.sp = s.sp > 0 and math.max(1, round(s.sp * (attack and S.cost or S.costOther))) or s.sp
    Lang.follow(out, "name", s, "name")
    if attack then
      out.element = B.elements[s.element]
      out.acc = clamp(s.acc, S.acc[1], S.acc[2])
      out.crit = clamp(S.crit[1] + math.floor((s.crit - 5) / 3), S.crit[1], S.crit[2])
    else
      out.acc, out.turns = math.min(s.acc, 100), s.turns > 0 and math.max(2, s.turns) or 0
    end
    -- its power as far above or below the usual one for its MP as it is there
    local n = covers(s)
    local there, here = S.there[n], S.here[n]
    local usual = there[1] * math.max(1, s.sp) ^ there[2]
    local function power(v) return math.max(1, round(v / usual * here[1] * math.max(1, out.sp) ^ here[2])) end
    for _, e in ipairs(s.effects) do
      local new = { type = e.type, percent = e.percent, value = e.value, idle = e.idle, void = e.void }
      if e.type == 1 then
        new.value = power(e.value)
      elseif e.type == 2 or e.type == 3 then
        out.effects[#out.effects + 1] = { type = 1, percent = false, value = power(e.value * S.drainPower) }
        new.percent, new.value = true, S.drain[e.type - 1]
      elseif e.type >= 5 and e.type <= 8 and not e.percent then
        new.percent, new.value = true, round(e.value * S.stat)
      elseif STATUS[e.type] then
        new.value = attack and math.min(S.most, round(e.value * S.chance)) or math.min(S.chanceOther, e.value)
      elseif (e.type == 0x10 or e.type == 0x11) and not e.percent then
        new.value = round(e.value * S.heal)
      elseif e.type == 0x0F and e.element then
        new.element = B.elements[e.element]
        if new.element == 0 then -- Earth, which nothing here protects from: a little of all others instead
          new.element, new.value = nil, round(e.value * S.earth)
        end
      end
      out.effects[#out.effects + 1] = new
    end
    return out
  end

  -- A skill of there, here: its number
  local function skill(id)
    if mod.skills[id] then return mod.skills[id] end
    if not guest.skills[id] then return nil end
    add.thing("skills", Mods.FIRST + id, function() return skillHere(id) end)
    return Mods.FIRST + id
  end

  -- species -----------------------------------------------------------------------------------------------------------
  local function trait(list)
    for _, t in ipairs(list or {}) do
      if not B.otherTraits[t] then return t end
    end
    return B.noTrait
  end

  local function resist(there)
    local out = { 500, 500, 500, 500, 500, 500, 500 }
    for e, here in ipairs(B.resist) do
      if here then out[here] = 500 + round((there[e] - 500) * B.spread) end
    end
    return out
  end

  local function spoils(lv)
    local a, b = B.spoils[1], B.spoils[1]
    for _, r in ipairs(B.spoils) do
      a, b = b, r
      if r[1] >= lv then break end
    end
    local k = b[1] > a[1] and clamp((lv - a[1]) / (b[1] - a[1]), 0, 1) or 0
    return round(a[2] + (b[2] - a[2]) * k), round(a[3] + (b[3] - a[3]) * k), round(a[4] + (b[4] - a[4]) * k)
  end

  local function speciesHere(id)
    local sp = guest.species[id]
    local s, lv = stage(id), level(id)
    local usual, base = Rules.stats(sp, lv, guest.growth), {}
    for k, v in pairs(sp.base) do
      base[k] = v
    end
    for k, share in pairs(B.stats[s]) do
      base[k] = math.max(1, round(usual[k] * share))
    end
    base.level, base.listed, base.affinity, base.traits = lv, true, nil, nil
    base.race, base.eva = B.races[sp.base.race], B.eva[s]
    base.aptitude = round(sp.base.aptitude * B.aptitude[s])
    base.resist, base.trait, base.support = resist(sp.base.resist), trait(sp.base.traits), trait({ sp.base.support })
    base.skills = {}
    for _, k in ipairs(sp.base.skills) do
      local n = skill(k.id)
      if n then base.skills[#base.skills + 1] = { id = n, level = math.max(1, k.level) } end
    end

    local w = sp.wild
    local wild = {
      species = Mods.FIRST + id,
      level = lv,
      race = base.race,
      sp = -1,
      eva = base.eva,
      resist = resist(w.resist),
      skills = {},
      weights = {},
      exp = {},
      drops = {},
      traits = { trait(w.traits) },
    }
    for k, share in pairs(B.wild) do
      wild[k] = math.max(1, round(base[k] * share))
    end
    for _, k in ipairs(w.skills) do
      local n = skill(k.id)
      if n then
        wild.skills[#wild.skills + 1] = { id = n }
        if w.weights[k.id] then wild.weights[n] = (wild.weights[n] or 0) + w.weights[k.id] end
      end
    end
    wild.healSkill = w.healSkill and skill(w.healSkill)
    wild.expTotal, wild.money, wild.food = spoils(lv)
    for r = 0, 7 do
      wild.exp[r] = r == base.race and wild.expTotal or 0
    end

    local face = guest.game.classic.face - content.game.classic.face
    local out = {
      id = Mods.FIRST + id,
      from = bank + id,
      stage = s,
      evolutions = {},
      degeneratesTo = species(before(id)),
      walker = sp.walker and bank + sp.walker,
      sprite = sp.sprite and bank + face + sp.sprite, -- only for its face, src/ui/balloon.lua
      base = base,
      wild = wild,
    }
    Lang.follow(out, "name", sp, "name")
    Lang.follow(out, "dex", sp, "dex")
    return out
  end

  -- all of it ---------------------------------------------------------------------------------------------------------
  add.set(content.game.conditions, SPEED, { what = "spd", say = "mod.condition.speed" })
  for id = 0, guest.count - 1 do
    if known(id) and not mod.species[id] then
      add.thing("species", species(id), function() return speciesHere(id) end)
      for _, k in ipairs(guest.species[id].base.skills) do
        skill(k.id) -- also when the Digimon was made before
      end
      for _, k in ipairs(guest.species[id].wild.skills) do
        skill(k.id)
      end
      if guest.species[id].wild.healSkill then skill(guest.species[id].wild.healSkill) end
    end
  end

  -- With "lines" the Digimon that both games have lose their digivolutions first, but for those into forms that have no
  -- line there: they would be out of reach.
  if add.option("lines") then
    local theirs = {} -- forms here that have a line there
    for id in pairs(lined) do
      theirs[species(id)] = true
    end
    for id, here in pairs(mod.species) do
      local sp, stay = content.species[here], {}
      for _, e in ipairs(sp.evolutions) do
        if not theirs[e.target] then stay[#stay + 1] = e end
      end
      add.set(sp, "evolutions", stay)
      local back = before(id)
      if back and lined[id] then add.set(sp, "degeneratesTo", species(back)) end
    end
  end
  for _, l in ipairs(links) do
    local target = species(l.to)
    add.evolution(species(l.from), { target = target, level = l.level, needs = conditions(l) })
  end

  if add.option("wild") then
    local list = {}
    for i, w in ipairs(mod.wild) do
      local copy = {}
      for k, v in pairs(w) do
        copy[k] = v
      end
      copy.species = species(w.species)
      list[i] = copy
    end
    add.wild(list)
  end
end
