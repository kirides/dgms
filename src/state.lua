-- Player state: party, scan data, position. Saved to the LÖVE save folder.
local Rules = require("data.rules")
local Items = require("src.items")
local Lang = require("src.lang")
local Fixes = require("src.fixes")
local Log = require("src.log")
local Mods = require("src.mods")
local Kept = require("src.modding.kept")
local Seed = require("src.seed")
local Play = require("src.playthrough")
local Typed = require("src.typed")
local named
local St = {}
local function Farm() return require("src.farm") end -- it needs this module, too

-- One of the personalities a species can have, 0 to 7.
function St.personality(sp)
  local mask, list = sp.base and sp.base.personalities or 0, {}
  for i = 0, 7 do
    if math.floor(mask / 2 ^ i) % 2 == 1 then list[#list + 1] = i end
  end
  if #list == 0 then return 0 end
  return list[(love and love.math and love.math.random or math.random)(#list)]
end

-- How much of a friend a new one is; in Lost Evolution by chance
function St.friendship(content)
  local f = content.game.friendship
  return f and (love and love.math and love.math.random or math.random)(f[1], f[2]) or Rules.loyalty
end

function St.newMon(content, id, level)
  local sp = content.species[id]
  -- Without a level, use the one the game gives this species when it joins.
  local m = { id = id, level = level or (sp.base and sp.base.level) or 5, exp = 0 }
  m.personality = St.personality(sp)
  St.refresh(content, m)
  m.hp = m.stats.hp
  m.sp = m.stats.sp
  return m
end

local STATS = { "atk", "def", "spirit", "spd" }
local function elements(content) return content.game.elements and #content.game.elements or 7 end
-- The values against each element (500 is usual) with what is added to them
local function resistance(content, own, more)
  if not next(more) then return own end
  local r = {}
  for e = 1, elements(content) do
    r[e] = (own and own[e] or 500) + (more[e] or 0)
  end
  return r
end

-- A wild Digimon: level and stats are fixed per species in the ROM. `levels` is only for demo data.
-- In Dawn and Dusk most have traits, which count like those of the player's own (overlay 2, 0x0222A16C to 0x0222A410).
-- own: a record of its own instead of that of its species, kept as m.wild (src/grown.lua)
function St.newWild(content, id, levels, rng, own)
  local sp = content.species[id]
  if own then sp = setmetatable({ wild = own }, { __index = sp }) end
  if not sp.wild then return St.newMon(content, id, rng(levels[1], levels[2])) end
  local s, traits = Rules.wildStats(sp), sp.wild.traits or {}
  local g = traits[1] and Items.bonus(content, { traits = traits }) or nil
  if g then
    for _, key in ipairs(STATS) do
      s[key] = s[key] + (g[key] or 0)
    end
  end
  if not content.game.law then s.spd = Rules.wildSpeed(s.spd, rng) end
  return {
    id = id,
    level = sp.wild.level,
    exp = 0,
    name = sp.name,
    stats = s,
    hp = s.hp,
    sp = s.sp,
    gear = g,
    affinity = sp.base and sp.base.affinity,
    skills = St.skills(content, sp.wild, 99),
    eva = (sp.wild.eva or 0) + (g and g.eva or 0),
    resist = resistance(content, sp.wild.resist, g and g.resist or {}),
    weights = sp.wild.weights,
    healSkill = content.skills and content.skills[sp.wild.healSkill],
    wild = own,
  }
end

-- Skills of a dat/dm or dat/en record that are known at a level.
function St.skills(content, rec, level)
  local out = {}
  for _, s in ipairs(rec and content.skills and rec.skills or {}) do
    if content.skills[s.id] and (s.level or 0) <= level then out[#out + 1] = content.skills[s.id] end
  end
  return out
end

-- Its own stats, without what it wears or its traits.
function St.baseStats(content, m)
  local s = Rules.stats(content.species[m.id], m.level, content.growth)
  for k, v in pairs(m.extra or {}) do
    s[k] = math.max(1, s[k] + v)
  end
  return s
end

function St.refresh(content, m)
  local base = content.species[m.id].base
  m.affinity = base and base.affinity
  m.eva, m.resist = base and base.eva, base and base.resist
  require("src.evolve").prepare(content, m)
  if m.moves then -- what it has learned, and that of its species last (overlay 2, 0x0222A6AC)
    m.skills = {}
    for _, id in ipairs(m.moves) do
      m.skills[#m.skills + 1] = content.skills[id]
    end
    for _, s in ipairs(base.skills) do
      if s.own then m.skills[#m.skills + 1] = content.skills[s.id] end
    end
  else
    m.skills = St.skills(content, base, m.level)
  end
  if m.resistOwn and base then -- from training on the farm
    m.resist = {}
    for e = 1, elements(content) do
      m.resist[e] = (base.resist and base.resist[e] or 500) + (m.resistOwn[e] or 0)
    end
  end
  m.stats = St.baseStats(content, m)
  m.name = named(content, m)
  -- What it wears and its traits (src/items.lua); m.gear keeps the rest for the battle rules.
  local g = Items.bonus(content, m)
  m.gear = g
  for _, key in ipairs(STATS) do
    m.stats[key] = m.stats[key] + (g[key] or 0)
  end
  if g.eva then m.eva = (m.eva or 0) + g.eva end
  m.resist = resistance(content, m.resist, g.resist)
  for _, id in ipairs(g.skills) do
    m.skills[#m.skills + 1] = content.skills and content.skills[id]
  end
end

-- Flags that only count until the game is started again: maps.passing = { { first, last }, ... }
function St.forget(flags, maps)
  for _, r in ipairs(maps and maps.passing or {}) do
    for f = r[1], r[2] do
      if not (maps.constants and maps.constants[f]) then flags[f] = nil end
    end
  end
end

-- Flags that never change: the scripts of a pair of games ask with one which game it is.
local function constants(s, content)
  for f, on in pairs(content.game.maps and content.game.maps.constants or {}) do
    s.flags[f] = on or nil
  end
end

-- quick: skip the opening and start with the test party, all on `level` if given. Games whose story is not known always
-- do.
function St.new(content, quick, level)
  level = level or content.game.starterLevel
  -- party: fights (at most three, in five places); reserve: comes along (at most three); farm: all the others.
  -- flags, vars and items belong to the map scripts: story flags, script variables, item counts
  local s = {
    party = {},
    reserve = {},
    farm = {},
    scan = {},
    flags = {},
    vars = content.plates and { set = {} } or {}, -- `set`: see src/leworld.lua
    items = {},
    money = 0,
    food = 0,
    rank = 0,
    map = nil,
    pos = nil,
  }
  Seed.of(s)
  constants(s, content)
  local story = not quick and not content.demo and content.game.maps and content.game.maps.story
  if story then
    s.begin = story
    for f, on in pairs(story.flags) do
      s.flags[f] = on
    end
    s.money = story.money or 0
    if content.union then require("src.union").of(content).new(s, content) end
    s.farms = {} -- the story gives the first one
    Farm().prepare(s, content)
    for _, m in ipairs(story.party or {}) do
      St.join(s, content, m[1], m[2])
    end
    return s
  end
  for f, on in pairs(content.game.maps and content.game.maps.startFlags or {}) do
    s.flags[f] = on or nil
  end
  local byName = {}
  for i = 0, content.count - 1 do
    byName[content.species[i].name] = byName[content.species[i].name] or i
  end
  for _, name in ipairs(content.game.starters) do
    local to = #s.party < Rules.partySize.front and s.party or s.reserve
    if byName[name] then to[#to + 1] = St.newMon(content, byName[name], level) end
  end
  for i = 0, 2 do
    if #s.party < 3 and #s.party == i then s.party[#s.party + 1] = St.newMon(content, i) end
  end
  local q = content.demo and content.game.quests
  if q then
    for _, f in ipairs({
      q.flags.known + 2,
      q.flags.known + 5,
      q.flags.accepted + 5,
      0x100,
      q.flags.known + 1,
      q.flags.done + 1,
    }) do
      s.flags[f] = true
    end
  end
  if content.demo then -- the first one can change its form, and has no room for another trait
    s.party[1].traits = { 1, 2, 3, 4 }
    if content.game.evolve then s.flags[content.game.evolve.downFlag] = true end
  end
  if content.demo then
    s.money, s.items = 500, { [0] = 5, [3] = 1, [4] = 1, [10] = 1 }
  end
  if content.demo then
    for i = 6, 7 do
      s.reserve[#s.reserve + 1] = St.newMon(content, i)
    end
  end
  St.arrange(s.party)
  if content.demo and content.farm then
    s.farm, s.food, s.scan = { St.newMon(content, 8), St.newMon(content, 9) }, 50, { [3] = 130, [4] = 60 }
    Farm().prepare(s, content)
    Farm().put(s, content, Farm().gain(s, content, 0), 1)
    Farm().gain(s, content, 1)
    s.dayTime = content.game.farm.day - 240 -- a day is over soon
  end
  Farm().prepare(s, content)
  return s
end

-- Number of the player's field sprite, or nil when the game has none.
function St.hero(s, content)
  local hero = content.game.maps and content.game.maps.hero
  return hero and (s.flags[hero.girlFlag] and hero.girl or hero.boy)
end

-- The party fights in five places, left to right; the player chooses them, gaps allowed. Members without a valid
-- place of their own (new party, old save) are centred. Keeps the party sorted by place.
function St.arrange(party)
  local taken, ok = {}, true
  for _, m in ipairs(party) do
    if not m.place or m.place < 1 or m.place > 5 or taken[m.place] then
      ok = false
      break
    end
    taken[m.place] = true
  end
  if not ok then
    for i, m in ipairs(party) do
      m.place = St.centred(i, #party)
    end
  end
  table.sort(party, function(a, b) return a.place < b.place end)
end

-- A Digimon joins (0x020A10D4): to the first free place while fewer than three fight, else to the reserve, else to the
-- farm. Returns it and where it went ("party", "reserve", "farm"), or nil when the player owns as many as possible.
-- m: one that was made before; without it, a new one of species id
function St.join(s, content, id, level, m)
  local size = Rules.partySize
  if #s.party + #s.reserve + #s.farm >= size.all then return nil end
  if not m then
    m = St.newMon(content, id, level)
    m.loyalty = St.friendship(content)
  end
  if #s.party < size.front then
    local taken = {}
    for _, o in ipairs(s.party) do
      taken[o.place] = true
    end
    m.place = 1
    while taken[m.place] do
      m.place = m.place + 1
    end
    s.party[#s.party + 1] = m
    St.arrange(s.party)
    return m, "party"
  end
  local where = #s.reserve < size.reserve and "reserve" or "farm"
  s[where][#s[where] + 1] = m
  if where == "farm" and s.farms and content.farm then Farm().place(s, content, m) end
  return m, where
end

-- Things worn go back into the bag when a Digimon moves to a farm (not in Lost Evolution).
local function undress(content, m)
  if m.equip and next(m.equip) and content and content.game and content.game.bareFarm then
    m.equip = nil
    St.refresh(content, m)
    m.hp, m.sp = math.min(m.hp, m.stats.hp), math.min(m.sp or m.stats.sp, m.stats.sp)
  end
end

-- Trade places: any two of party, reserve and farm. a or b may be nil to move one to the end of the list `to` ("party",
-- "reserve", "farm"). Returns false when that would leave nobody to fight or the list is full, or when one of them
-- waits for a favour. With content it also looks for room on a farm and refuses when there is none.
function St.swap(s, a, b, to, content)
  local function find(m)
    for _, l in ipairs({ "party", "reserve", "farm" }) do
      for i, o in ipairs(s[l]) do
        if o == m then return l, i end
      end
    end
  end
  a, b = a or b, a and b
  if a.favor or b and b.favor then return false end -- it waits on the farm until its favour is done
  local la, ia = find(a)
  if a.egg and (to == "party" or b and find(b) == "party") or b and b.egg and la == "party" then return false end
  if not b then
    if la == to or la == "party" and #s.party == 1 then return false end
    if
      to == "party" and #s.party >= Rules.partySize.front or to == "reserve" and #s.reserve >= Rules.partySize.reserve
    then
      return false
    end
    if to == "farm" and s.farms and content and content.farm and not Farm().place(s, content, a) then return false end
    table.remove(s[la], ia)
    a.place = nil
    if to ~= "farm" then
      a.farm, a.away, a.job = nil, nil, nil
    else
      undress(content, a)
    end
    if to == "party" then
      local taken = {}
      for _, o in ipairs(s.party) do
        taken[o.place] = true
      end
      a.place = 1
      while taken[a.place] do
        a.place = a.place + 1
      end
    end
    s[to][#s[to] + 1] = a
  else
    local lb, ib = find(b)
    s[la][ia], s[lb][ib] = b, a
    a.place, b.place = b.place, a.place
    a.farm, b.farm = b.farm, a.farm
    a.away, b.away = b.away, a.away
    a.job, b.job = b.job, a.job
    for _, x in ipairs({ { a, la, lb }, { b, lb, la } }) do
      if x[3] == "farm" then undress(content, x[1]) end
      if x[3] == "farm" and x[2] ~= "farm" and x[1].farm and s.farms and content then
        require("src.chat").arrived(s, content, x[1], x[1].farm)
      end
    end
  end
  St.arrange(s.party)
  return true
end

-- Numbers the scripts ask for: "points", "money", "tier" (of game.progress), "farm", "all" (Digimon), "stage" (Digimon
-- of stage `of`), "scan" (of a species), "goodsRoom".
function St.count(s, content, what, of)
  if what == "points" then return s.points or 0 end
  if what == "money" then return s.money or 0 end
  if what == "scan" then return s.scan[of] or 0 end
  if what == "farm" then
    return #s.farm
  elseif what == "all" then
    return #s.party + #s.reserve + #s.farm
  end
  if what == "goodsRoom" then return content.game.farm and content.game.farm.carry - #(s.goods or {}) or 0 end
  if what == "tier" then
    local n, tiers = 0, content.game.progress.tiers
    while tiers[n + 1] and (s.points or 0) >= tiers[n + 1] do
      n = n + 1
    end
    return n
  end
  if what == "stage" then
    local n, E = 0, require("src.evolve")
    for _, l in ipairs({ s.party, s.reserve, s.farm }) do
      for _, m in ipairs(l) do
        if E.step(content, m.id) == (of == 5 and 3 or of) then n = n + 1 end
      end
    end
    return n
  end
end

-- As the originals call it when the fix "names" is off: eight letters at most, and the name of the species it was when
-- it got its name (m.called)
local function short(content, m)
  local name = (content.species[m.called] or content.species[m.id]).name -- the first may be one of a mod that is off
  local past = require("utf8").offset(name, Rules.names.digimon + 1)
  return past and name:sub(1, past - 1) or name
end

-- Those without a nickname are called after their species.
function named(content, m)
  if m.egg and (not m.nick or m.nick == "DigiEgg") then return Lang.text("egg.name") end
  if m.nick then return m.nick end
  local whole = Fixes.on(content.game, "names") or not Fixes.has(content.game, "names")
  return whole and content.species[m.id].name or short(content, m)
end

-- After another language was chosen, or the fix was turned on or off
function St.names(s, content)
  for _, l in ipairs({ s.party, s.reserve or {}, s.farm or {} }) do
    for _, m in ipairs(l) do
      m.name = named(content, m)
    end
  end
end

-- A name of the player's choice; the name of the species takes it away again.
-- kept: how many of its letters were not typed (src/typed.lua)
function St.rename(content, m, name, kept)
  local own = content.species[m.id]
  local same = name == own.name or Typed.has(content) and name == own.short
  m.nick, m.called = not same and name or nil, nil
  m.kept = m.nick and kept or nil
  m.name = named(content, m)
end

-- Everyone but `keep` turns back into the rookie it came from, at the level of that species.
function St.rookies(s, content, keep)
  local Quests = require("src.quests")
  for _, l in ipairs({ s.party, s.reserve, s.farm }) do
    for i, m in ipairs(l) do
      local id = m.id
      while Quests.stage(content, id) > 1 and content.species[id].degeneratesTo do
        id = content.species[id].degeneratesTo
      end
      if id ~= m.id and m.id ~= keep then
        local new = St.newMon(content, id)
        new.place, new.loyalty, new.farm, new.personality = m.place, m.loyalty, m.farm, m.personality
        new.nick, new.kept, new.called = m.nick, m.kept, m.called or m.id
        new.name = named(content, new)
        l[i] = new
      end
    end
  end
end

-- Full HP and SP for everyone.
function St.rest(party)
  for _, m in ipairs(party) do
    m.hp, m.sp = m.stats.hp, m.stats.sp
  end
end

function St.centred(i, n) return i + math.ceil((5 - n) / 2) end

-- Move a member one place left (-1) or right (1), trading with whoever stands there.
function St.shift(party, m, by)
  local to = m.place + by
  if to < 1 or to > 5 then return end
  for _, o in ipairs(party) do
    if o.place == to then
      o.place = m.place
      break
    end
  end
  m.place = to
  St.arrange(party)
end

local function ser(v, ind)
  ind = ind or ""
  if type(v) == "table" then
    local out = { "{\n" }
    for k, x in pairs(v) do
      local key = type(k) == "number" and ("[" .. k .. "]") or ("[" .. string.format("%q", k) .. "]")
      out[#out + 1] = ind .. "  " .. key .. " = " .. ser(x, ind .. "  ") .. ",\n"
    end
    out[#out + 1] = ind .. "}"
    return table.concat(out)
  elseif type(v) == "string" then
    return string.format("%q", v)
  else
    return tostring(v)
  end
end

-- The file of a slot; the slots are looked after by src/saves.lua.
function St.file(id, slot) return "save-" .. id .. ((slot or 1) > 1 and "-" .. slot or "") .. ".lua" end
function St.text(data) return "return " .. ser(data) .. "\n" end
-- Demo runs get their own file, so placeholder species never end up in a real save; so do battles tried with --fresh.
local function saveName(content)
  return content.demo and "demo.lua" or content.trial and "trial.lua" or St.file(content.game.id, content.slot)
end

-- What happened on the farms today, for the report: the original saves it as well (World DS 0x021DF9D0). In a file a deed
-- says who did it by its list and number.
local LISTS = { "party", "reserve", "farm" }
local function deedsOut(s)
  local out = {}
  for _, d in ipairs(s.deeds or {}) do
    for _, l in ipairs(LISTS) do
      for i, m in ipairs(s[l] or {}) do
        if m == d.m then
          local c = { who = { l, i } }
          for k, v in pairs(d) do
            if k ~= "m" then c[k] = v end
          end
          out[#out + 1] = c
        end
      end
    end
  end
  return #out > 0 and out or nil
end

local function deedsIn(data)
  if type(data.deeds) ~= "table" then
    data.deeds = nil
    return
  end
  for _, d in ipairs(data.deeds) do
    local who = type(d) == "table" and type(d.who) == "table" and data[d.who[1]]
    if type(who) == "table" then
      d.m, d.who = who[d.who[2]], nil
    end
  end
end

-- Without those whose Digimon or farm is gone
local function knownDeeds(data, content)
  local here, goods, out = {}, content.farm and content.farm.goods or {}, {}
  for _, l in ipairs(LISTS) do
    for _, m in ipairs(data[l] or {}) do
      here[m] = true
    end
  end
  for _, d in ipairs(data.deeds or {}) do
    if type(d) == "table" and d.m and here[d.m] and type(d.changes) == "table" and (not d.good or goods[d.good]) then
      out[#out + 1] = d
    end
  end
  data.deeds = #out > 0 and out or nil
end

-- What a save holds of the state
function St.copy(s, content)
  local copy = {
    scan = s.scan,
    seen = s.seen, -- how many of each species were met and defeated
    beaten = s.beaten,
    owned = s.owned,
    met = s.met, -- those met without a flag of the original, see src/quests.lua
    map = s.map,
    pos = s.pos,
    behind = s.behind,
    flags = s.flags,
    vars = s.vars,
    items = s.items,
    money = s.money,
    food = s.food,
    points = s.points,
    time = s.time,
    shops = s.shops,
    rank = s.rank,
    name = s.name,
    nameKept = s.nameKept,
    farms = s.farms,
    goods = s.goods,
    matches = s.matches,
    eggs = s.eggs,
    dayTime = s.dayTime,
    farmDays = s.farmDays,
    shown = s.shown,
    newFarm = s.newFarm,
    best = s.best,
    place = s.place,
    seed = s.seed, -- src/seed.lua
    play = s.play, -- src/playthrough.lua
    away = s.away, -- those of a mod that is off (src/mods.lua)
    saved = os.time(),
  } -- for the list of saves: where one is, and when it was written
  for _, l in ipairs({ "party", "reserve", "farm" }) do
    copy[l] = {}
    for i, m in ipairs(s[l] or {}) do
      copy[l][i] = {
        id = m.id,
        level = m.level,
        exp = m.exp,
        hp = m.hp,
        sp = m.sp,
        place = m.place,
        loyalty = m.loyalty,
        equip = m.equip,
        stress = m.stress,
        nick = m.nick,
        kept = m.kept,
        called = m.called,
        name = m.id >= Mods.FIRST and m.name or nil, -- also known while its mod is off
        extra = m.extra,
        aptitude = m.aptitude,
        degree = m.degree,
        degreeMost = m.degreeMost,
        traits = m.traits,
        moves = m.moves,
        wants = m.wants,
        forms = m.forms,
        lost = m.lost,
        waiting = m.waiting, -- what it has of mods that are off (src/modding/kept.lua)
        highest = m.highest,
        sees = m.sees,
        raceExp = m.raceExp,
        personality = m.personality,
        egg = m.egg,
        parents = m.parents,
        favor = m.favor,
        favorQuest = m.favorQuest,
        farm = m.farm,
        away = m.away,
        job = m.job,
        resistOwn = m.resistOwn,
        talked = m.talked,
        trained = m.trained,
        fed = m.fed,
        alone = m.alone,
        gained = m.gained,
        moody = m.moody,
        news = m.news,
        told = m.told,
      }
    end
  end
  copy.deeds = deedsOut(s)
  return Kept.out(copy, s, content)
end

function St.save(s, content)
  if s.vars then s.vars.saves = (s.vars.saves or 0) + 1 end -- the tamer card of Lost Evolution counts them
  if not content.demo and not content.trial then s.play = Play.count(s.play) end
  return love.filesystem.write(saveName(content), St.text(St.copy(s, content)))
end

function St.load(content)
  local name = saveName(content)
  if not love.filesystem.getInfo(name) then return nil end
  local ok, data = pcall(function() return love.filesystem.load(name)() end)
  if not ok or type(data) ~= "table" then error(Lang.text("saves.damaged"), 0) end
  return St.restore(data, content)
end

-- Completes what a save holds, ours or one of the original (src/sav.lua), and gives it back.
function St.restore(data, content)
  data.play = Play.saved(data)
  if data.play.format > Play.FORMAT then error(Lang.text("saves.newer"), 0) end
  data.seed = Seed.saved(data) -- before anything in it changes
  Kept.back(data)
  deedsIn(data)
  Kept.park(data, content, Mods.FIRST)
  local wrong = require("src.heal").state(data, content)
  if #wrong > 0 then Log.warn("save", "%d things could not be: %s", #wrong, table.concat(wrong, " "):sub(1, 400)) end
  Mods.fit(data, content)
  -- Rules may have changed since the save, so keep HP within the current maximum.
  for _, l in ipairs({ "party", "reserve", "farm" }) do
    data[l] = data[l] or {}
    for _, m in ipairs(data[l]) do
      St.refresh(content, m)
      m.personality = m.personality or St.personality(content.species[m.id])
      m.hp = math.min(m.hp, m.stats.hp)
      m.sp = math.min(m.sp or m.stats.sp, m.stats.sp)
    end
  end
  knownDeeds(data, content)
  St.arrange(data.party)
  data.money, data.food = data.money or 0, data.food or 0
  data.scan, data.vars, data.items, data.rank = data.scan or {}, data.vars or {}, data.items or {}, data.rank or 0
  if not data.flags then -- a save from before scripts ran
    data.flags = {}
    for f, on in pairs(content.game.maps and content.game.maps.startFlags or {}) do
      data.flags[f] = on or nil
    end
  end
  St.forget(data.flags, content.game.maps)
  constants(data, content)
  -- The rank was not kept before the scripts could raise it; the story flags know.
  for i, f in ipairs(content.game.progress and content.game.progress.rankFlags or {}) do
    if data.flags[f] then data.rank = math.max(data.rank, i) end
  end
  if content.union then require("src.union").of(content).repair(data, content) end
  Farm().prepare(data, content)
  return data
end

return St
