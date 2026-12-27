-- Reads the saves of the original games: raw .sav files of a flash card or an emulator, also .dsv of DeSmuME (which has
-- more at the end). Where things are is in data/games/<id>/save.lua. No LÖVE here; the file itself is never changed.
--   Sav.find(bytes) -> id of the game; or nil, a sentence
--   Sav.slots(bytes, id) -> { { slot, name, time in seconds, money, ok = its checksum fits }, ... }
--   Sav.read(bytes, slot, content) -> state as St.load gives it, { sentences about what was not taken over }
local T = require("src.lang").text
local bit = require("bit")
local Bytes = require("src.rom.bytes")
local Rules = require("data.rules")
local decodeText = require("src.rom.text")
local Sav = {}
local NONE = 0xFFFF
local SMALL = 0x2000 -- the smallest chip there is

-- MD5, as the originals check their saves with
local SHIFT, SINE = { { 7, 12, 17, 22 }, { 5, 9, 14, 20 }, { 4, 11, 16, 23 }, { 6, 10, 15, 21 } }, {}
for i = 1, 64 do
  SINE[i] = bit.tobit(math.floor(math.abs(math.sin(i)) * 2 ^ 32))
end

function Sav.md5(s)
  local band, bor, bxor, bnot, rol, tobit = bit.band, bit.bor, bit.bxor, bit.bnot, bit.rol, bit.tobit
  local n = #s
  s = s .. "\128" .. ("\0"):rep((55 - n) % 64)
  local r = Bytes.new(
    s
      .. string.char(
        n * 8 % 256,
        math.floor(n / 32) % 256,
        math.floor(n / 8192) % 256,
        math.floor(n / 2097152) % 256,
        0,
        0,
        0,
        0
      )
  )
  local a0, b0, c0, d0, w = 0x67452301, tobit(0xEFCDAB89), tobit(0x98BADCFE), 0x10325476, {}
  for at = 0, r.n - 64, 64 do
    for i = 0, 15 do
      w[i] = r:u32(at + 4 * i)
    end
    local a, b, c, d = a0, b0, c0, d0
    for i = 0, 63 do
      local k = math.floor(i / 16)
      local f, g
      if k == 0 then
        f, g = bor(band(b, c), band(bnot(b), d)), i
      elseif k == 1 then
        f, g = bor(band(d, b), band(bnot(d), c)), (5 * i + 1) % 16
      elseif k == 2 then
        f, g = bxor(b, c, d), (3 * i + 5) % 16
      else
        f, g = bxor(c, bor(b, bnot(d))), 7 * i % 16
      end
      a, d, c, b = d, c, b, tobit(b + rol(tobit(tobit(a + f) + tobit(SINE[i + 1] + w[g])), SHIFT[k + 1][i % 4 + 1]))
    end
    a0, b0, c0, d0 = tobit(a0 + a), tobit(b0 + b), tobit(c0 + c), tobit(d0 + d)
  end
  local out = {}
  for _, v in ipairs({ a0, b0, c0, d0 }) do
    for k = 0, 24, 8 do
      out[#out + 1] = string.char(band(bit.rshift(v, k), 255))
    end
  end
  return table.concat(out)
end

local function games()
  local out = {}
  for _, path in ipairs(require("data.games.init")) do
    local g = require(path)
    if g.save then out[#out + 1] = g end
  end
  return out
end

local function byId(id)
  for _, g in ipairs(games()) do
    if g.id == id then return g end
  end
end

-- One of the copies: a reader over it and whether its checksum fits; nil when nothing like it is there.
local function copy(bytes, at, i)
  local from = at.copies[i]
  if #bytes < from + at.size then return nil end
  local s = bytes:sub(from + 1, from + at.size)
  if at.mark and s:sub(0x11, 0x10 + #at.mark) ~= at.mark then return nil end
  local head = s:sub(1, 16)
  if head == ("\255"):rep(16) or head == ("\0"):rep(16) then return nil end
  return Bytes.new(s), Sav.md5(("\0"):rep(16) .. s:sub(17)) == head
end

function Sav.find(bytes)
  if #bytes < SMALL then return nil, T("sav.small") end
  local bad
  for _, g in ipairs(games()) do
    local at, w = g.save, g.writer -- writer: a story flag that tells which of two games wrote it
    for i = 1, #at.copies do
      local r, ok = copy(bytes, at, i)
      if ok and (not w or (bit.band(r:u8(at.flags.at + math.floor(w.flag / 8)), 2 ^ (w.flag % 8)) ~= 0) == w.set) then
        return g.id
      end
      bad = bad or r and at.mark
    end
  end
  if not bytes:sub(1, 0x10000):find("[^\255]") then return nil, T("sav.empty") end
  if bad then return nil, T("sav.checksum") end
  return nil, T("sav.unknown")
end

local function text(r, at, stop, game) return (decodeText(r, at, at + stop, game.charset)) end

-- The originals have one saved game, kept twice in case the power goes while saving. The newest good copy counts.
function Sav.slots(bytes, id)
  local game, best = byId(id), nil
  local at = game.save
  for i = 1, #at.copies do
    local r, ok = copy(bytes, at, i)
    if r then
      local s = {
        slot = i,
        name = text(r, at.name, 12, game),
        time = math.floor(r:u32(at.time) / 64),
        money = r:u32(at.money),
        ok = ok,
        count = r:u32(at.counter),
      }
      if not best or s.ok and not best.ok or s.ok == best.ok and s.count > best.count then best = s end
    end
  end
  if best then best.count = nil end
  return { best }
end

-- Numbers of n fields of 16 bits, without the empty ones
local function list(r, at, n)
  local out = {}
  for i = 0, n - 1 do
    local v = r:u16(at + 2 * i)
    if v ~= NONE then out[#out + 1] = v end
  end
  return out
end

local function s32(r, o)
  local v = r:u32(o)
  return v >= 2 ^ 31 and v - 2 ^ 32 or v
end

local function isSet(v, n) return math.floor(v / 2 ^ n) % 2 == 1 end

-- The bits 0 to n that are set in a number, as { [bit] = true }
local function bits(v, n)
  local out = {}
  for i = 0, n do
    if isSet(v, i) then out[i] = true end
  end
  return out
end

-- The parts of a save, one after the other. Each takes `f`: { r = the bytes of one copy, at = data/games/<id>/save.lua,
-- game, content, s = the state that it fills, skip(sentence): something this version has no place for, said once,
-- worn = { [number of a Digimon] = { [category] = thing } }, home = { [number of a Digimon] = farm } }

-- Money, time and the rest that is one number each
local function readPlayer(f)
  local r, at, s = f.r, f.at, f.s
  s.name = text(r, at.name, 12, f.game)
  s.money, s.points, s.rank = r:u32(at.money), r:u32(at.points), r:u8(at.rank)
  s.food = at.food and r:u32(at.food) or 0
  s.time, s.dayTime = r:u32(at.time) / 64, r:u32(at.dayTime)
  -- there the number of the running day, here days that are over
  if at.farmDays then s.farmDays = math.max(0, r:u16(at.farmDays) - 1) end
  if at.matches then s.matches = r:u16(at.matches) end
  if at.quest then s.vars.quest = r:s16(at.quest) end
  s.best = { level = r:s16(at.best), owned = r:s16(at.best + 2), damage = r:s16(at.best + 4) }
end

-- The eggs laid so far, 8 bytes per kind: bits of the forms that hatched, how many, both parents of the biggest, its
-- size
local function readEggs(f)
  local r, at, content, s = f.r, f.at, f.content, f.s
  for i = 0, at.eggs and content.eggs and #content.eggs.kinds or -1 do
    local p = at.eggs + 8 * i
    local count, forms, of = r:u8(p + 1), r:u8(p), { r:u16(p + 2), r:u16(p + 4) }
    if count > 0 then
      local one = { count = count, size = r:u16(p + 6), forms = {} }
      if content.species[of[1]] and content.species[of[2]] then one.of = of end
      for k, h in ipairs(content.eggs.kinds[i].into) do
        if isSet(forms, k - 1) then one.forms[h.id] = true end
      end
      s.eggs = s.eggs or {}
      s.eggs[i] = one
    end
  end
end

-- Where the player stands. The people of the place follow, 96 bytes each, the player first and then the team that walks
-- behind; bit 0 at +12: there is someone, but a place never used is all 0xFF.
local function readPlace(f)
  local r, at, maps, s = f.r, f.at, f.content.maps, f.s
  s.map, s.pos = r:u16(at.map) - (at.firstMap or 0), { r:s16(at.pos), r:s16(at.pos + 2) }
  s.behind = {}
  for i = 1, 3 do
    local p = at.pos + 96 * i
    if isSet(r:u16(p + 12), 0) and r:u16(p + 4) ~= NONE then s.behind[#s.behind + 1] = { r:s16(p), r:s16(p + 2) } end
  end
  if maps and maps.info and not maps.info(s.map) then
    s.map, s.pos, s.behind = nil, nil, nil
    f.skip(T("sav.place"))
  end
end

-- Story flags, the species one had, and how far each is scanned
local function readFlags(f)
  local r, at, s = f.r, f.at, f.s
  for i = 0, at.flags.count - 1 do
    if isSet(r:u8(at.flags.at + math.floor(i / 8)), i % 8) then s.flags[i] = true end
  end
  for i = 0, f.content.count - 1 do
    if s.flags[at.owned + i] then s.owned[i] = true end
    local known = i < at.scan.count and r:u32(at.scan.at + 4 * i) or 0 -- met, defeated and scanned, ten bits each
    local scanned = math.floor(known / 2 ^ 20) % 1024
    if scanned > 0 then s.scan[i] = scanned end
    if known % 1024 > 0 then s.seen[i] = known % 1024 end
    if math.floor(known / 1024) % 1024 > 0 then s.beaten[i] = math.floor(known / 1024) % 1024 end
  end
end

-- Bag. What is worn is counted too.
local function readBag(f)
  local r, at, s = f.r, f.at, f.s
  local function give(number, n)
    local it = f.content.items[number]
    if not it then return f.skip(T("sav.things")) end
    s.items[number] = (s.items[number] or 0) + n
    return it
  end
  for _, g in ipairs(at.gear) do
    for i = 0, g[2] - 1 do
      local p = g[1] + 12 * i
      local number, who = r:u16(p + 4), r:u32(p + 8)
      local it = number ~= NONE and r:u32(p) ~= 0 and give(number, 1)
      if it and who ~= 0 then
        f.worn[who] = f.worn[who] or {}
        f.worn[who][it.category] = number
      end
    end
  end
  for i = 0, at.use[2] - 1 do
    local p = at.use[1] + 8 * i
    local number, n = r:u16(p + 4), r:u16(p + 6)
    if r:u32(p) ~= 0 and number ~= NONE and n > 0 then give(number, n) end
  end
  for _, number in ipairs(list(r, at.keys[1], at.keys[2])) do
    give(number, 1)
  end
end

-- The farm at p
local function readFarm(f, p)
  local r, F, farm = f.r, f.at.farms, {}
  for k, o in pairs(F.bytes) do
    farm[k] = r:s8(p + o)
  end
  farm.picture = farm.picture or 1 -- the islands of Dawn and Dusk have one each
  if F.terrains then
    farm.terrains, farm.tunes = bits(r:u32(p + F.terrains), 31), bits(r:u32(p + F.tunes), 31)
  end
  local name = text(r, p + F.name, 20, f.game)
  farm.name = name ~= "" and name or nil
  for k = 0, name ~= "" and F.island and 9 or -1 do -- a letter "Is." at the end
    local letter = p + F.name + 2 * k
    if r:u16(letter) == F.island and r:u16(letter + 2) == NONE then farm.name = T("farm.island", name) end
  end
  if not F.terrains then -- what the renovations cost follows from the levels
    local t = f.content.farm and f.content.farm.types[farm.type]
    farm.spent = 0
    for kind, prices in pairs(t and t.renovate or {}) do
      for l = 2, kind == "size" and farm.digimon or farm[kind] do
        farm.spent = farm.spent + (prices[l] or 0)
      end
    end
  end
  return farm
end

-- Farms, who lives there, and the goods that stand there or lie in the bag
local function readFarms(f)
  local r, s, F, G = f.r, f.s, f.at.farms, f.at.goods
  local spot = {} -- [number of a good] = { farm, place }
  for i = 0, F.count - 1 do
    local p = F.at + F.size * i
    if r:u32(p) ~= 0 then
      s.farms[#s.farms + 1] = readFarm(f, p)
      f.farmOf[r:u32(p)] = #s.farms
      for k = 0, 7 do
        local id = r:u32(p + F.monIds + 4 * k)
        if id ~= 0 and not f.home[id] then f.home[id] = #s.farms end
        id = r:u32(p + F.goodsIds + 4 * k)
        if id ~= 0 then spot[id] = { #s.farms, k + 1 } end
      end
    end
  end
  for i = 0, G.count - 1 do
    local p = G.at + G.size * i
    if r:u32(p) ~= 0 then
      local number, where = r:u16(p + 4), spot[r:u32(p)] or {}
      local g = {
        kind = math.floor(number / G.levels),
        level = number % G.levels + 1,
        farm = where[1],
        place = where[2],
      }
      if G.levels > 1 then
        g.age = r:u8(p + 0xE)
        if r:u8(p + 0xF) > 0 then g.left = r:u8(p + 0xF) end
      end
      if f.content.farm and f.content.farm.goods[g.kind] then
        s.goods[#s.goods + 1] = g
      else
        f.skip(T("sav.goods"))
      end
    end
  end
end

-- What a hatched one has and an egg not: a name, the forms it had and how far it sees
local function readForms(f, p, m, sp)
  local r, D = f.r, f.at.mons
  local nick, own = text(r, p + 8, 16, f.game), (sp.name or ""):lower()
  -- the name of its species is no nickname, also when it had to be cut off
  if nick ~= "" and nick:lower() ~= own and nick:lower() ~= own:sub(1, 8) then
    m.called = f.names()[nick:lower()] -- the species it was when it got its name
    m.nick = not m.called and nick or nil
  end
  m.forms = {}
  for k = 0, 4 do
    local form = s32(r, p + D.forms + 4 * k)
    if form >= 0 then m.forms[k] = form end
  end
  if D.unseen then -- bits of the stages whose forms it does not know yet
    local unseen = r:u32(p + D.unseen)
    m.highest, m.sees = r:u8(p + D.highest), 4
    for k = 4, 1, -1 do
      if isSet(unseen, k) then m.sees = k - 1 end
    end
  end
end

-- What it is worth: EXP, and how far its stats and what it withstands are from what is usual on its level
local function readStats(f, p, m, sp)
  local r, D, growth = f.r, f.at.mons, f.content.growth
  m.raceExp = {}
  for k = 0, 7 do
    local v = r:u32(p + D.raceExp + 4 * k)
    if v > 0 then m.raceExp[k] = v end
  end
  -- The original counts down to the next level, the engine up from the last one.
  m.exp = 0
  if m.level < math.min(99, m.aptitude) then
    m.exp = math.max(0, Rules.expPerLevel(m.level, sp, growth) - r:u32(p + D.left))
  end
  local usual = Rules.stats(sp, m.level, growth)
  m.extra = {}
  for k, o in pairs(D.stats) do
    m.extra[k] = r:u16(p + o) - usual[k]
  end
  for e = 1, f.game.elements and #f.game.elements or 7 do
    local more = r:s16(p + D.resist + 2 * (e - 1)) - (sp.base.resist and sp.base.resist[e] or 500)
    if more ~= 0 then
      m.resistOwn = m.resistOwn or {}
      m.resistOwn[e] = more
    end
  end
  for k = 0, D.gained and 7 or -1 do
    local v = r:u16(p + D.gained + 2 * k)
    if v > 0 then
      m.gained = m.gained or {}
      m.gained[k] = v
    end
  end
  m.hp, m.sp = r:u32(p + D.hp), r:u16(p + D.sp)
end

-- Its day on the farm: news, talk, training, and how long nobody came
local function readDay(f, p, m)
  local D = f.at.mons
  local day = f.r:u32(p + D.farm)
  if isSet(day, 1) then m.news = { intro = true } end
  m.talked = isSet(day, 10) or nil
  if D.trainings then
    m.trained = f.r:u16(p + D.trainings)
    if m.trained == 0 then m.trained = nil end
  else
    m.trained = isSet(day, 11) or nil
  end
  local alone = math.floor(day / 0x4000) % 4
  if alone > 0 then m.alone = alone end
end

-- The Digimon at p, nil when there is none
local function readDigimon(f, p)
  local r, at, D, species = f.r, f.at, f.at.mons, f.content.species
  local id, kind = r:u32(p), s32(r, p + 4)
  if id == 0 then return nil end
  local function marked(flag) return flag and math.floor(r:u16(p + D.kind) / flag) % 2 == 1 end
  if marked(D.friend) then return f.skip(T("sav.friend")) end
  local egg = marked(D.egg)
  if egg then kind = r:u8(p + D.eggKind) end
  local sp = species[kind]
  if not (sp and sp.base) then return f.skip(T("sav.digimon")) end

  local m = {
    id = kind,
    level = r:s16(p + D.level),
    personality = r:u8(p + D.personality),
    aptitude = r:s16(p + D.aptitude),
    loyalty = r:s16(p + D.loyalty),
    stress = D.stress and r:s16(p + D.stress) or nil,
    traits = list(r, p + D.traits, 4),
    moves = D.moves and list(r, p + D.moves, 4) or nil,
    equip = f.worn[id],
  }
  for k = 1, D.parents and 6 or 0 do -- species and the name of the tamer, 8 bytes each
    local of = r:u16(p + D.parents + 8 * (k - 1))
    if of > 0 and species[of] and species[of].base then
      m.parents = m.parents or {}
      m.parents[k] = of
    end
  end
  if egg then
    local a, b = m.parents and m.parents[1], m.parents and m.parents[2]
    m.egg, m.nick = { size = r:u16(p + D.eggSize), of = a and b and { a, b } }, "DigiEgg"
  else
    readForms(f, p, m, sp)
  end
  readStats(f, p, m, sp)
  readDay(f, p, m)
  if at.favor and r:u32(at.favor) == id then
    local q = require("src.quests").active(f.s, f.content)
    if q then
      m.favor, m.favorQuest = true, q.id
    end
  end
  f.byId[id] = m
  return m, id
end

-- What was done on the farms today. A growth counts until the end of the day, the rest is for the report.
local function readDeeds(f)
  local r, at, s, goods = f.r, f.at.deeds, f.s, f.content.farm and f.content.farm.goods
  if not (at and goods) then return end
  for i = 0, at.count - 1 do
    local p = at.at + 12 * i
    local number, went = r:u16(p + 8), r:u8(p + 10)
    local kind, level = math.floor(number / f.at.goods.levels), number % f.at.goods.levels + 1
    local farm, m = f.farmOf[r:u32(p)], f.byId[r:u32(p + 4)]
    local good = farm and m and goods[kind]
    local e = good and (good.levels[level] or {}).effect
    if e then
      local d = { m = m, farm = farm, good = kind, level = level, kind = e.what, outcome = 2, changes = {} }
      d.done = went ~= 0
      if e.what == "rate" and d.done then
        local today = s.farms[farm].spurt or {}
        for k = 0, 7 do
          if e.race == "all" or e.race == k then today[k] = (today[k] or 0) + e.value end
        end
        s.farms[farm].spurt = today
        d.changes[1] = { what = "rate", race = e.race, value = e.value }
      end
      if d.done and e.what ~= "event" then d.outcome = 3 end
      s.deeds = s.deeds or {}
      s.deeds[#s.deeds + 1] = d
    end
  end
end

-- All Digimon, each into the team, behind it or on its farm
local function readAllDigimon(f)
  local r, at, s, D = f.r, f.at, f.s, f.at.mons
  local place, reserve = {}, {} -- [number of a Digimon] = where it is; { Digimon, place } of those behind the team
  for i = 0, Rules.partySize.reserve + 4 do
    local id = r:u32(at.team + 4 * i)
    if id ~= 0 then place[id] = i + 1 end
  end
  for i = 0, D.count - 1 do
    local m, id = readDigimon(f, D.at + D.size * i)
    local n = m and place[id]
    if n and n <= 5 then
      m.place = n
      s.party[#s.party + 1] = m
    elseif n then
      reserve[#reserve + 1] = { m, n }
    elseif m then
      m.farm = f.home[id]
      s.farm[#s.farm + 1] = m
    end
  end
  table.sort(reserve, function(a, b) return a[2] < b[2] end)
  for i, behind in ipairs(reserve) do
    s.reserve[i] = behind[1]
  end
end

-- Copy `slot` of a save as a state, and sentences about what this version has no place for
function Sav.read(bytes, slot, content)
  local game = content.game
  local at = game.save
  local r, ok = copy(bytes, at, slot)
  assert(r and ok, T("sav.damaged"))
  local s = { vars = {} }
  for _, k in ipairs({
    "party",
    "reserve",
    "farm",
    "scan",
    "seen",
    "beaten",
    "owned",
    "flags",
    "items",
    "farms",
    "goods",
  }) do
    s[k] = {}
  end
  local left, said = {}, {}
  local function skip(what)
    if not said[what] then
      said[what] = true
      left[#left + 1] = what
    end
  end

  local f =
    { r = r, at = at, game = game, content = content, s = s, skip = skip, worn = {}, home = {}, farmOf = {}, byId = {} }
  local names
  function f.names() -- { [name of a species, as a Digimon can have it] = its number }
    if names then return names end
    names = {}
    for id = content.count - 1, 0, -1 do
      local sp = content.species[id]
      if sp and sp.name and sp.name ~= "" and sp.listed ~= false then names[sp.name:lower():sub(1, 8)] = id end
    end
    return names
  end
  readPlayer(f)
  readEggs(f)
  readPlace(f)
  readFlags(f)
  readBag(f)
  readFarms(f)
  readAllDigimon(f) -- late: it asks who wears what and who lives where
  readDeeds(f)
  if #s.party == 0 then error(T("sav.noteam"), 0) end

  if at.farms.terrains and #s.farms > 1 then skip(T("sav.island")) end
  for _, o in ipairs(at.wireless) do
    if r:u16(o) > 0 then skip(T("sav.wireless")) end
  end
  return require("src.state").restore(s, content), left
end

-- The other way round is in src/savout.lua: Sav.write(state, content) -> bytes, { sentences about what the original has
-- no place for }
function Sav.write(...) return require("src.savout")(...) end

return Sav
