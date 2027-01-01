-- Digivolving, degenerating, traits, and creating Digimon from scan data. Data: species[id].evolutions, content.evolve
-- and content.traits (src/rom/evolve.lua). A Digimon carries what it brings along from earlier forms:
--   m.extra     what its stats have more (or less) than usual for its species and level
--   m.aptitude  its level limit
--   m.traits    up to four trait ids
--   m.moves     in Dawn and Dusk: up to four skill ids it has learned; m.wants: those for which there was no place,
--               until asked
--   m.forms     species it was at each step: { [0] = In-Training's predecessor, 1, 2, 3 = Ultimate or Armor, 4 = Mega }
--   m.highest   the stage it had last when it was created or digivolved; m.sees: up to which its later forms are shown
--   m.raceExp   EXP by race of the defeated, { [0] = Dragon, ... }; the races are numbered as in the game
--   m.stress    0 to 100
--   m.degree    in Lost Evolution: how many stages it went up and down; m.degreeMost: as many as it can, if not the
--               usual number
local Rules = require("data.rules")
local Quests = require("src.quests")
local St = require("src.state")
local Num = require("src.num")
local E = {}
local STATS = { "atk", "def", "spirit", "spd", "hp", "sp" }
local LIMIT = { atk = 999, def = 999, spirit = 999, spd = 999, hp = 9999, sp = 9999 }

local function cfg(content) return content.game.evolve end
-- How many skills one knows besides that of its species, where it keeps them
local function maxMoves(content) return content.game.maxMoves or cfg(content) and cfg(content).maxMoves end
function E.stage(content, id) return Quests.stage(content, id) end
function E.step(content, id)
  local s = E.stage(content, id)
  return s == 5 and not content.game.ownStages and 3 or s
end

local function limit(v, max) return Num.clamp(math.floor(v), 1, max) end
local function owned(state) return ipairs({ state.party, state.reserve or {}, state.farm or {} }) end

-- Has the player ever had one of this species?
function E.known(state, id)
  if state.owned and state.owned[id] then return true end
  for _, l in owned(state) do
    for _, m in ipairs(l) do
      if m.id == id then return true end
    end
  end
  return false
end

-- Give a Digimon what the fields above say, where they are missing. St.refresh calls this.
function E.prepare(content, m)
  local sp = content.species[m.id]
  if not (sp.base and (content.evolve or content.fuse)) then return end
  m.aptitude = m.aptitude or sp.base.aptitude
  -- a new one knows only the first of its species, whatever its level (Dawn 0x02030C64)
  if content.game.maxMoves and not m.moves then -- all up to its level, at least one (0x0205B150)
    m.moves = {}
    for _, s in ipairs(sp.base.skills) do
      if s.level <= m.level then m.moves[#m.moves + 1] = s.id end
    end
    if not m.moves[1] and sp.base.skills[1] then m.moves[1] = sp.base.skills[1].id end
  elseif maxMoves(content) and not m.moves then
    m.moves = {}
    for _, s in ipairs(sp.base.skills or {}) do
      if not s.own then
        m.moves[1] = s.id
        break
      end
    end
  end
  if not m.traits then -- some species bring several
    m.traits = {}
    for i, t in ipairs(sp.base.traits or { sp.base.trait }) do
      m.traits[i] = t
    end
  end
  if not m.forms then
    m.forms = {}
    local id, step = m.id, E.step(content, m.id)
    while id and step >= 0 and not m.forms[step] do
      m.forms[step] = id
      id = content.species[id] and content.species[id].degeneratesTo
      step = step - 1
    end
  end
  if cfg(content) and cfg(content).sees and not m.sees then
    m.highest = E.step(content, m.id)
    m.sees = cfg(content).sees.made[m.highest]
  end
end

-- Does the page of its forms show id, one it never was? A Digimon knows the forms one stage further than it ever got.
function E.shown(content, m, id) return not m.sees or E.step(content, id) <= m.sees end

-- conditions ------------------------------------------------------------------
-- One need { type, value } of dat/sk (0x020A170C): met, what it has now, what it takes. What a type means is in
-- data/games/<id>/conditions.lua, or in `kinds`. `have` and `want` stay out where there is only yes or no.
function E.need(state, content, m, n, kinds)
  local t, v = n.type, n.value
  local c = t == 1 and { what = "level" } or (kinds or content.game.conditions)[t]
  if t == 0 or c and c.what == "always" then return true end
  if not c then return false end
  if c.test then return c.test(state, m) == true end -- of a mod
  local have
  if c.what == "level" then
    have = m.level
  elseif c.what == "exp" then
    have = 0
    for race, e in pairs(m.raceExp or {}) do
      if not c.race or race == c.race then have = have + e end
    end
  elseif c.what == "aptitude" or c.what == "stress" or c.what == "degree" then
    have = m[c.what] or 0
  elseif c.what == "loyalty" then
    have = m.loyalty or Rules.loyalty
  elseif c.what == "time" then
    have = math.floor((state.time or 0) / 3600)
  elseif c.what == "item" then
    return (state.items[v] or 0) > 0
  elseif c.what == "set" then
    return cfg(content).isSet(state, v)
  elseif c.what == "known" then
    return E.known(state, v)
  elseif c.what == "owned" then
    for _, l in owned(state) do
      for _, o in ipairs(l) do
        if o.id == v then return true end
      end
    end
    return false
  else
    have = St.baseStats(content, m)[c.what]
  end
  local want = v * (c.scale or 1)
  if c.most then return have <= want, have, want end
  return have >= want, have, want
end

-- skills ----------------------------------------------------------------------
-- Learn the skill `id`: true when it knows it now, false when it knows four others; then teach(content, m, id, slot)
-- replaces one.
function E.teach(content, m, id, slot)
  for _, k in ipairs(m.moves) do
    if k == id then return true end
  end
  if slot then
    m.moves[slot] = id
  elseif #m.moves < maxMoves(content) then
    m.moves[#m.moves + 1] = id
  else
    return false
  end
  St.refresh(content, m)
  return true
end

-- A new level: skills of its species with exactly this level (0x0203450C). In Lost Evolution its plates have to be
-- repaired well enough (0x020B14FC).
local function reach(content, m, state)
  if not (m.moves and maxMoves(content)) then return end
  local percent = state and cfg(content) and cfg(content).percent and cfg(content).percent(state, content, m.id) or 100
  for _, s in ipairs(content.species[m.id].base.skills or {}) do
    local may = not s.own and s.level == m.level and percent >= (s.percent or 0)
    if may and not E.teach(content, m, s.id) then
      m.wants = m.wants or {}
      m.wants[#m.wants + 1] = s.id
    end
  end
end

-- The next one that has to decide about a skill, and the skill; nil when all is settled.
function E.undecided(state)
  for _, l in owned(state) do
    for _, m in ipairs(l) do
      if m.wants and m.wants[1] then return m, m.wants[1] end
    end
  end
end

-- Its decision: slot of the skill it forgets for the new one, or nil to go without the new one.
function E.decide(content, m, slot)
  local id = table.remove(m.wants, 1)
  if not m.wants[1] then m.wants = nil end
  if slot then E.teach(content, m, id, slot) end
end

-- Is a form next to the present one still hidden (cfg.near)? Plates of both that are not set, what lies
-- between.
local function hidden(state, content, from, to, path)
  if not (cfg(content) and cfg(content).near) then return nil end
  local plates = content.plates or {}
  for _, things in ipairs({ plates[from] or {}, plates[to] or {}, path or {} }) do
    for _, id in ipairs(things) do
      if not cfg(content).isSet(state, id) then return true end
    end
  end
end

-- Where forms may be hidden, those come last.
local function sorted(content, rows)
  if not (cfg(content) and cfg(content).near) then return rows end
  local out = {}
  for k = 1, 2 do
    for _, r in ipairs(rows) do
      r.open = not r.unknown
      if (k == 2) == (r.unknown or false) then out[#out + 1] = r end
    end
  end
  return out
end

-- What m can become: { { id, known, ok, needs = { { type, value, ok, have, want }, ... } }, ... }. The first need is
-- always the level. unknown = true: it is not to be known yet, see above;
-- open = true: it is, where that is a rule.
function E.options(state, content, m)
  local out = {}
  for _, e in ipairs(content.species[m.id].evolutions or {}) do
    local row = E.check(state, content, m, { { type = 1, value = e.level }, unpack(e.needs) })
    row.id, row.known = e.target, E.known(state, e.target)
    row.unknown = hidden(state, content, m.id, e.target, e.path)
    row.ok = row.ok and not row.unknown
    out[#out + 1] = row
  end
  return sorted(content, out)
end

-- The forms that m can take now: { [species] = true }
function E.ready(state, content, m)
  local out = {}
  for _, o in ipairs(E.options(state, content, m)) do
    local ok = o.ok
    if content.species[o.id].asks then ok = not o.unknown and select(2, E.lines(state, content, m, o.id)) end
    if ok then out[o.id] = true end
  end
  return out
end

-- { ok = all are met, needs = { { type, value, ok, have, want }, ... } }
function E.check(state, content, m, needs, kinds)
  local row = { ok = true, needs = {} }
  for _, n in ipairs(needs) do
    if n.type ~= 0 then
      local ok, have, want = E.need(state, content, m, n, kinds)
      row.needs[#row.needs + 1] = { type = n.type, value = n.value, ok = ok, have = have, want = want }
      row.ok = row.ok and ok
    end
  end
  return row
end

-- What species id asks of m (species[id].asks), line by line: { true or false, ... }, and whether all of it is met.
-- "Revived" means that all plates of a species are set.
local REVIVED = 11
function E.lines(state, content, m, id)
  local out, all = {}, true
  for i, n in ipairs(content.species[id].asks or {}) do
    if n.type == REVIVED then
      out[i] = true
      for _, thing in ipairs(content.plates[n.value] or {}) do
        out[i] = out[i] and cfg(content).isSet(state, thing) and true or false
      end
    else
      out[i] = E.need(state, content, m, n) and true or false
    end
    all = all and out[i]
  end
  return out, all
end

-- changing form ---------------------------------------------------------------
-- Learn a trait. With four already it returns false; then learn(content, m, id, slot) replaces that one, or drop the
-- new one.
function E.learn(content, m, id, slot)
  if not id then return true end
  for _, t in ipairs(m.traits) do
    if t == id then return true end
  end
  if slot then
    m.traits[slot] = id
  elseif #m.traits < cfg(content).maxTraits then
    m.traits[#m.traits + 1] = id
  else
    return false
  end
  St.refresh(content, m)
  return true
end

-- What the stats of m would be as id, and what is usual for that; see `become`
local function values(content, m, id, percent, made, floor)
  local before, usual =
    St.baseStats(content, m), St.baseStats(content, { id = id, level = content.species[id].base.level })
  local new = {}
  for _, k in ipairs(STATS) do
    local v = made and made[k] or math.floor(before[k] * percent[k] / 100)
    if floor then v = math.max(v, usual[k]) end
    new[k] = limit(v, LIMIT[k])
  end
  return new, usual
end

local function further(content, m, id)
  local far = math.abs(E.step(content, id) - E.step(content, m.id))
  return math.min(m.degreeMost or cfg(content).degrees, (m.degree or 0) + far)
end

-- m gets another form. percent: what remains of each of its stats, with `floor` at least what is usual; or made: its
-- new stats
local function become(state, content, m, id, percent, made, floor)
  if cfg(content) and cfg(content).degrees then m.degree = further(content, m, id) end
  local base = content.species[id].base
  local new, usual = values(content, m, id, percent, made, floor)
  m.wants = nil
  if not m.nick then m.called = m.called or m.id end -- the name it has in the original, see src/state.lua
  m.id, m.level, m.exp, m.extra, m.stress = id, base.level, 0, nil, 0
  m.equip = nil -- it takes off what it wears
  m.resistOwn = nil -- and has the resistances of its new form
  m.extra = {}
  for _, k in ipairs(STATS) do
    m.extra[k] = new[k] - usual[k]
  end
  state.owned = state.owned or {}
  state.owned[id] = true
  if cfg(content) and cfg(content).bring then cfg(content).bring(state, content, id) end
  local learned = true
  if base.traits then -- Dawn and Dusk: traits belong to the form (their arm9 0x0203109C)
    m.traits = {}
    for i, t in ipairs(base.traits) do
      m.traits[i] = t
    end
    m.personality = St.personality(content.species[id]) -- so does the personality; World DS keeps it
  else
    learned = E.learn(content, m, base.trait)
  end
  St.refresh(content, m)
  m.hp, m.sp = m.stats.hp, m.stats.sp
  return not learned and base.trait or nil
end
E.become = become

-- Up to id, without asking for conditions. Returns true and a trait without a place.
function E.turn(state, content, m, id)
  state.owned = state.owned or {}
  state.owned[m.id] = true
  local base = content.species[id].base
  local left = become(state, content, m, id, content.evolve.up[base.statType], nil, cfg(content).floor)
  m.forms[E.step(content, id)] = id
  if m.sees then
    m.sees = cfg(content).sees.raised[m.highest]
    if m.highest ~= 4 then m.highest = E.stage(content, id) end -- once a Mega, it stays at that
  end
  m.aptitude = math.max(m.aptitude or 0, base.aptitude)
  return true, left
end

-- Down to id, without asking either, and the level limit it has then.
function E.backAptitude(content, m, id)
  local a = math.max(m.aptitude, content.species[id].base.aptitude)
    + content.evolve.aptitude[E.step(content, m.id)][E.step(content, id)]
  return math.min(99, math.max(1, a))
end

local function downPercent(content, m, id)
  local percent, steps = {}, E.step(content, m.id) - E.step(content, id)
  for k, v in pairs(content.evolve.down[content.species[id].base.statType]) do
    percent[k] = cfg(content) and cfg(content).floor and v or v - 10 * (steps - 1)
  end
  return percent
end

-- What m would have as id, one step up or back: its stats, `degree` and `aptitude`
function E.preview(content, m, id, back)
  local base = content.species[id].base
  local percent = back and downPercent(content, m, id) or content.evolve.up[base.statType]
  local new = values(content, m, id, percent, nil, cfg(content).floor)
  new.degree = further(content, m, id)
  new.aptitude = back and E.backAptitude(content, m, id) or math.max(m.aptitude or 0, base.aptitude)
  return new
end

function E.back(state, content, m, id)
  local step, percent, aptitude = E.step(content, id), downPercent(content, m, id), E.backAptitude(content, m, id)
  local left = become(state, content, m, id, percent, nil, cfg(content) and cfg(content).floor) -- (0x020B0F98)
  if cfg(content) and cfg(content).near then m.forms[step] = id end -- which need not be the one it was
  for s = step + 1, 6 do
    m.forms[s] = nil
    if m.lost then m.lost[s] = nil end
  end
  m.aptitude = aptitude
  if cfg(content) and cfg(content).oneStep then -- its way is the usual one of its new form (0x02030F78)
    m.forms, m.sees = nil, nil
    E.prepare(content, m)
  end
  return true, left
end

-- Digivolve into one of E.options (0x020A23E4). Returns false when it may not, else true and, when it already has four
-- traits, the id of the one that still wants a place (see E.learn).
function E.digivolve(state, content, m, id)
  for _, o in ipairs(E.options(state, content, m)) do
    if o.id == id and o.ok then return E.turn(state, content, m, id) end
  end
  return false
end

-- The forms m can go back to, nearest first: { { id, aptitude = its new limit, ok, needs as in E.options }, ... }. In
-- Digimon World DS empty until the story allows it; in Dawn and Dusk only the one before, on conditions; in Lost
-- Evolution all that become this one.
function E.earlier(state, content, m)
  local out, now = {}, E.step(content, m.id)
  local one, sp = cfg(content).oneStep, content.species[m.id]
  if cfg(content) and cfg(content).near then
    for _, b in ipairs(sp.before or {}) do
      local row = E.check(state, content, m, { { type = 1, value = b.level }, unpack(b.needs) })
      row.id, row.aptitude, row.unknown =
        b.id, E.backAptitude(content, m, b.id), hidden(state, content, m.id, b.id, b.path)
      row.ok, row.back = row.ok and not row.unknown, true
      out[#out + 1] = row
    end
    return sorted(content, out)
  end
  if not one and not state.flags[cfg(content).downFlag] then return out end
  for step = now - 1, one and math.max(0, now - 1) or 0, -1 do
    local id = m.forms and m.forms[step]
    if id and (not one or id == sp.degeneratesTo) then
      local row = E.check(state, content, m, one and sp.degenerateNeeds or {})
      row.id, row.aptitude = id, E.backAptitude(content, m, id)
      out[#out + 1] = row
    end
  end
  return out
end

-- Go back (0x020A1F30). Costs nothing; lowers the stats and raises the level limit. Returns like E.digivolve.
function E.degenerate(state, content, m, id)
  for _, o in ipairs(E.earlier(state, content, m)) do
    if o.id == id and o.ok then return E.back(state, content, m, id) end
  end
  return false
end

-- Its way: the forms it had (nearest last), the present one and those it can become. { { id, back, now or up = true,
-- ok, needs, aptitude, locked = true when going back to it is not possible at all now }, ... }
function E.route(state, content, m)
  local out, earlier, now = {}, {}, E.step(content, m.id)
  for _, o in ipairs(E.earlier(state, content, m)) do
    earlier[o.id] = o
  end
  for step = 0, now - 1 do
    local id = m.forms and m.forms[step]
    if id then
      local row = earlier[id] or { id = id, ok = false, needs = {}, locked = true }
      row.back = true
      out[#out + 1] = row
    end
  end
  out[#out + 1] = { id = m.id, now = true, needs = {} }
  for _, o in ipairs(E.options(state, content, m)) do
    o.up = true
    out[#out + 1] = o
  end
  return out
end

-- E.columns where only the forms next to the present one are shown (cfg.near)
local function near(state, content, m, trail)
  local out = {}
  local function column(forms)
    if #forms == 0 then return end
    local c = { forms = forms, at = 1 }
    out[#out + 1] = c
    for k, s in ipairs(forms) do
      if s.id == trail[#out] then c.at = k end
    end
  end
  column(E.earlier(state, content, m))
  column({ { id = m.id, now = true, needs = {} } })
  local later = E.options(state, content, m)
  for _, o in ipairs(later) do
    o.up = true
  end
  column(later)
  return out
end

-- The tree of its forms, one column for each stage: { { forms = { row, ... }, at = index of the chosen one }, ... }. As
-- in the original branches are open only around the column one is in: that and the next one, which holds what the
-- chosen form can become, first the one it really took. All others hold one form. Rows are those of E.route; for a form
-- off its way side = true and from = the species that becomes it. trail: ids of the chosen forms by column, nil: its
-- own way. at: the column one is in; the tree goes one further than that, and along its own way always to the present
-- form. Forms it does not know yet are left out (E.shown).
function E.columns(state, content, m, trail, at)
  if cfg(content) and cfg(content).near then return near(state, content, m, trail) end
  local line, options = {}, {}
  for _, s in ipairs(E.route(state, content, m)) do
    table.insert(s.up and options or line, s)
  end
  local out, own, i = { { forms = { line[1] }, at = 1 } }, true, 1
  while true do
    local from, forms = out[i].forms[out[i].at], {}
    own = own and from == line[i]
    if i > at and (not own or i == #line) then break end
    if own and i == #line then
      forms = options
    else
      local took = own and line[i + 1]
      if took then forms[1] = took end
      for _, e in ipairs(content.species[from.id].evolutions or {}) do
        if content.species[e.target] and not (took and took.id == e.target) and E.shown(content, m, e.target) then
          local row = E.check(state, content, m, { { type = 1, value = e.level }, unpack(e.needs) })
          row.id, row.known, row.side, row.from, row.ok = e.target, E.known(state, e.target), true, from.id, false
          forms[#forms + 1] = row
        end
      end
    end
    if #forms == 0 then break end
    i = i + 1
    local pick
    for k, s in ipairs(forms) do
      if s.id == trail[i] then pick = k end
    end
    if not pick then
      for k, s in ipairs(forms) do
        if s.ok and s.up then
          pick = k
          break
        end
      end
    end
    out[i] = { forms = forms, at = pick or 1 }
  end
  for k, c in ipairs(out) do
    if k < at or k > at + 1 then
      c.forms, c.at = { c.forms[c.at] }, 1
    end
  end
  return out
end

-- scan data -------------------------------------------------------------------
-- Percent of scan data for one defeated (0x0224D1EC). bonus: the best "scan" trait of the party.
function E.scanGain(state, content, id, bonus)
  local own = cfg(content) and cfg(content).scanned
  if own then
    local s = own[content.species[id].base.stage]
    if not s then return 0 end -- one without a stage gives none
    local i = (state.scan[id] or 0) < 100 and 1 or 3
    return s[i] + math.random(0, s[i + 1]) + (bonus or 0)
  end
  local v = (E.stage(content, id) - (state.rank or 0)) * 5 * (100 + (bonus or 0)) / 100
  return math.max(1, 15 - (v >= 0 and math.floor(v) or math.ceil(v)))
end

function E.addScan(state, content, id, n)
  state.scan[id] = math.max(0, math.min(cfg(content) and cfg(content).maxScan or 100, (state.scan[id] or 0) + n))
  -- whoever has all its data counts as befriended (World DS 0x020A04C0, Dawn 0x02033B88)
  if content.game.dex and state.scan[id] >= 100 then
    state.owned = state.owned or {}
    state.owned[id] = true
  end
  Quests.refresh(state, content)
  return state.scan[id]
end

-- Species with enough scan data to create one: { { id, scan, known }, ... }, most data first.
function E.convertible(state, content)
  local out = {}
  for id, scan in pairs(state.scan) do
    if scan >= cfg(content).convertAt and content.species[id] and content.species[id].base then
      out[#out + 1] = { id = id, scan = scan, known = E.known(state, id) }
    end
  end
  table.sort(out, function(a, b)
    if a.scan ~= b.scan then return a.scan > b.scan end
    return a.id < b.id
  end)
  return out
end

-- The original counts the scan data down on the screen, one in every picture, and makes the Digimon while the last
-- flash fades: 46 are gone by then and do not make it stronger (seen in Dawn, 200 became 154; World DS has the same
-- routine at 0x02046A18).
local COUNTED = 46

-- Why there cannot be one of species id from its scan data now: "full", what a game has besides, or "scan"
function E.refused(state, content, id)
  if #state.party + #state.reserve + #state.farm >= Rules.partySize.all then return "full" end
  local why = cfg(content).refuses and cfg(content).refuses(state, content, id)
  if why then return why end
  if (state.scan[id] or 0) < cfg(content).convertAt then return "scan" end
end

-- Create one on the farm (0x020A1C70); uses up all its scan data, and the more there was, the stronger it is. Returns
-- it, or nil and "scan" or "full". farm: index of the farm it shall live on, or nil for the first one with room. A game
-- that has several places for new ones (cfg.anywhere) takes the reserve when no farm has room.
function E.convert(state, content, id, farm)
  local scan, why = state.scan[id] or 0, E.refused(state, content, id)
  if why then return nil, why end
  local m = St.newMon(content, id)
  local home = state.farm
  if
    content.farm
    and state.farms
    and not cfg(content).toBank
    and not require("src.farm").place(state, content, m, farm)
  then
    if not cfg(content).anywhere or #state.reserve >= Rules.partySize.reserve then return nil, "full" end
    home = state.reserve
  end
  local g = content.evolve.scan[content.species[id].base.statType]
  local c = cfg(content)
  local left = c.over and math.floor(math.min(scan - c.convertAt, c.over) * 100 / c.over) or math.max(0, scan - COUNTED)
  local function more(v, k) return math.floor(v * (100000 + left * g[k]) / 100000) end
  local usual = St.baseStats(content, m)
  m.extra = {}
  for _, k in ipairs(STATS) do
    m.extra[k] = limit(more(usual[k], k), LIMIT[k]) - usual[k]
  end
  m.aptitude = limit(more(m.aptitude, "aptitude"), 99)
  m.loyalty = St.friendship(content)
  if c.degrees then m.degreeMost = math.max(c.degrees, math.min(c.maxScan, scan)) end
  St.refresh(content, m)
  m.hp, m.sp = m.stats.hp, m.stats.sp
  home[#home + 1] = m
  state.scan[id] = 0
  state.owned = state.owned or {}
  state.owned[id] = true
  return m
end

-- Digimon Load: m gets a little of what `other` has, which is gone then ------------------------------------------------

-- Why m cannot be one of the two, as a number in the game's order of what it says last: m is what is given away if
-- `main` is there, else what gets it (0x0210CFC0, 0x0210D518)
function E.loadRefused(state, m, main)
  local why
  if (m.loyalty or Rules.loyalty) < 100 then why = "friend" end
  if m.egg then why = "egg" end
  if m.favor then why = "favor" end
  if m.job then why = "job" end
  if #state.party + #state.reserve + #state.farm < 2 then why = "few" end
  if main then
    for _, l in ipairs({ state.party, state.reserve }) do
      for _, p in ipairs(l) do
        if p == m then why = "party" end
      end
    end
    if m == main then why = "same" end
  end
  return why
end

-- What m has after it (0x020B0788): each value rises by a 33rd of both, which the original wants to round up and
-- instead loses 32 now and then, and by a 16th of both levels
function E.loaded(content, m, other)
  local c = cfg(content).load
  local new, a, b = {}, St.baseStats(content, m), St.baseStats(content, other)
  for _, k in ipairs(STATS) do
    local sum = a[k] + b[k] + 32
    if math.floor(sum / 32) % 2 == 1 then sum = sum - 32 end
    new[k] = limit(a[k] + math.ceil((m.level + other.level) / 16) + math.floor(sum / 33), LIMIT[k])
  end
  local mine, its = content.species[m.id].base, content.species[other.id].base
  local most = m.degreeMost or cfg(content).degrees
  for _, k in ipairs({ "stage", "race", "type" }) do
    if mine[k] == its[k] then most = most + c.alike end
  end
  new.degree, new.degreeMost = m.degree or 0, math.min(c.most, most)
  return new
end

function E.load(state, content, m, other)
  local new, now = E.loaded(content, m, other), St.baseStats(content, m)
  m.extra = m.extra or {}
  for _, k in ipairs(STATS) do
    m.extra[k] = (m.extra[k] or 0) + new[k] - now[k]
  end
  m.degreeMost = new.degreeMost
  for _, l in owned(state) do
    for i = #l, 1, -1 do
      if l[i] == other then table.remove(l, i) end
    end
  end
  St.refresh(content, m)
  m.hp, m.sp = m.stats.hp, m.stats.sp
end

-- EXP -------------------------------------------------------------------------
-- races = { [race] = EXP }. Returns how many levels it gained; it stops at its aptitude. state: for what it may learn
function E.addExp(content, m, races, rng, state)
  local sum, before, sp = 0, m.level, content.species[m.id]
  m.raceExp = m.raceExp or {}
  for r, n in pairs(races) do
    m.raceExp[r] = math.min(cfg(content) and cfg(content).maxAll or 99999, (m.raceExp[r] or 0) + n)
    sum = sum + n
  end
  local cap = math.min(99, m.aptitude or sp.base and sp.base.aptitude or 99)
  -- Lost Evolution goes on counting on the last level, and all of it counts once a higher one is allowed (0x020AE1C4).
  local keeps = cfg(content) and cfg(content).keepExp
  if m.level < cap or keeps then m.exp = m.exp + sum end
  while m.level < cap and m.exp >= Rules.expPerLevel(m.level, sp, content.growth) do
    m.exp = m.exp - Rules.expPerLevel(m.level, sp, content.growth)
    rng = rng or love and love.math.random or math.random
    local old, gain = St.baseStats(content, m), Rules.gain(sp, content.growth, rng, m.level + 1, m.personality)
    m.level = m.level + 1
    if content.growth and content.growth.rises and (m.level % 5 == 0 or m.level == 99) then
      m.loyalty = math.min(1000, (m.loyalty or 0) + 1)
    end
    if gain then
      local usual = Rules.stats(sp, m.level, content.growth)
      m.extra = m.extra or {}
      for _, k in ipairs(STATS) do
        m.extra[k] = limit(old[k] + gain[k], LIMIT[k]) - usual[k]
      end
    end
    reach(content, m, state)
  end
  if m.level >= cap and not keeps then m.exp = 0 end
  if m.level > before then
    St.refresh(content, m)
    if not (content.growth and content.growth.rises) then -- a new level fills it up (DS 0x0207F9FC, Dawn 0x02055BD0), but not in these
      m.hp, m.sp = m.stats.hp, m.stats.sp
    end
  end
  return m.level - before
end

-- Does it ignore a tamer of this rank because of its stage?
function E.tooStrong(state, content, m)
  local max = cfg(content) and cfg(content).obeys[state.rank or 0]
  return max ~= nil and E.step(content, m.id) > max
end

return E
