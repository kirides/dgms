-- Reads the saves of the original games: raw .sav files of a flash card or an emulator, also .dsv of DeSmuME (which has
-- more at the end). Where things are is in data/games/<id>/save.lua. No LÖVE here; the file itself is never changed.
--   Sav.find(bytes) -> id of the game; or nil, a sentence
--   Sav.slots(bytes, id) -> { { slot, name, time in seconds, money, ok = its checksum fits }, ... }
--   Sav.read(bytes, slot, content) -> state as St.load gives it, { sentences about what was not taken over }
local T = require("src.lang").text
local bit = require("bit")
local Bytes = require("src.rom.bytes")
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

local function bits(v, n)
  local out = {}
  for i = 0, n do
    if math.floor(v / 2 ^ i) % 2 == 1 then out[i] = true end
  end
  return out
end

function Sav.read(bytes, slot, content)
  local Rules, St = require("data.rules"), require("src.state")
  local game = content.game
  local at = game.save
  local r, ok = copy(bytes, at, slot)
  assert(r and ok, T("sav.damaged"))
  local left, said = {}, {}
  local function skip(what)
    if not said[what] then
      said[what] = true
      left[#left + 1] = what
    end
  end

  local s = {
    party = {},
    reserve = {},
    farm = {},
    scan = {},
    owned = {},
    flags = {},
    vars = {},
    items = {},
    farms = {},
    goods = {},
  }
  s.name = text(r, at.name, 12, game)
  s.money, s.points, s.rank = r:u32(at.money), r:u32(at.points), r:u8(at.rank)
  s.food = at.food and r:u32(at.food) or 0
  s.time, s.dayTime = r:u32(at.time) / 64, r:u32(at.dayTime)
  -- there the number of the running day, here days that are over
  if at.farmDays then s.farmDays = math.max(0, r:u16(at.farmDays) - 1) end
  if at.matches then s.matches = r:u16(at.matches) end
  -- The eggs laid so far, 8 bytes per kind: bits of the forms that hatched, how many, both parents of the biggest, its
  -- size
  for i = 0, at.eggs and content.eggs and #content.eggs.kinds or -1 do
    local p = at.eggs + 8 * i
    local n, bits, one =
      r:u8(p + 1),
      r:u8(p),
      { count = r:u8(p + 1), size = r:u16(p + 6), of = { r:u16(p + 2), r:u16(p + 4) }, forms = {} }
    if n > 0 then
      if not (content.species[one.of[1]] and content.species[one.of[2]]) then one.of = nil end
      for k, h in ipairs(content.eggs.kinds[i].into) do
        if math.floor(bits / 2 ^ (k - 1)) % 2 == 1 then one.forms[h.id] = true end
      end
      s.eggs = s.eggs or {}
      s.eggs[i] = one
    end
  end
  if at.quest then s.vars.quest = r:s16(at.quest) end
  s.map, s.pos = r:u16(at.map) - (at.firstMap or 0), { r:s16(at.pos), r:s16(at.pos + 2) }
  -- The people of the place follow, 96 bytes each, the player first and then the team that walks behind; bit 0 at +12:
  -- there is someone, but a place never used is all 0xFF
  s.behind = {}
  for i = 1, 3 do
    local p = at.pos + 96 * i
    if r:u16(p + 12) % 2 == 1 and r:u16(p + 4) ~= 0xFFFF then s.behind[#s.behind + 1] = { r:s16(p), r:s16(p + 2) } end
  end
  if content.maps and content.maps.info and not content.maps.info(s.map) then
    s.map, s.pos, s.behind = nil, nil, nil
    skip(T("sav.place"))
  end

  for i = 0, at.flags.count - 1 do
    if math.floor(r:u8(at.flags.at + math.floor(i / 8)) / 2 ^ (i % 8)) % 2 == 1 then s.flags[i] = true end
  end
  for i = 0, content.count - 1 do
    if s.flags[at.owned + i] then s.owned[i] = true end
    local scanned = i < at.scan.count and math.floor(r:u32(at.scan.at + 4 * i) / 2 ^ 20) % 1024 or 0
    if scanned > 0 then s.scan[i] = scanned end
  end

  -- Bag. What is worn is counted too.
  local worn = {}
  local function give(number, n)
    if not content.items[number] then return skip(T("sav.things")) end
    s.items[number] = (s.items[number] or 0) + n
    return content.items[number]
  end
  for _, g in ipairs(at.gear) do
    for i = 0, g[2] - 1 do
      local p = g[1] + 12 * i
      local number, who = r:u16(p + 4), r:u32(p + 8)
      local it = number ~= NONE and r:u32(p) ~= 0 and give(number, 1)
      if it and who ~= 0 then
        worn[who] = worn[who] or {}
        worn[who][it.category] = number
      end
    end
  end
  for i = 0, at.use[2] - 1 do
    local p = at.use[1] + 8 * i
    if r:u32(p) ~= 0 and r:u16(p + 4) ~= NONE and r:u16(p + 6) > 0 then give(r:u16(p + 4), r:u16(p + 6)) end
  end
  for _, number in ipairs(list(r, at.keys[1], at.keys[2])) do
    give(number, 1)
  end

  -- Farms and goods
  local home, spot, F = {}, {}, at.farms
  for i = 0, F.count - 1 do
    local p = F.at + F.size * i
    if r:u32(p) ~= 0 then
      local f = {}
      for k, o in pairs(F.bytes) do
        f[k] = r:s8(p + o)
      end
      f.picture = f.picture or 1 -- the islands of Dawn and Dusk have one each
      if F.terrains then
        f.terrains, f.tunes = bits(r:u32(p + F.terrains), 31), bits(r:u32(p + F.tunes), 31)
      end
      local name = text(r, p + F.name, 20, game)
      f.name = name ~= "" and name or nil
      if name ~= "" and F.island then
        for k = 0, 9 do
          if r:u16(p + F.name + 2 * k) == F.island and r:u16(p + F.name + 2 * k + 2) == NONE then
            f.name = T("farm.island", name)
          end
        end
      end
      local t = content.farm and content.farm.types[f.type]
      if not at.farms.terrains then -- what the renovations cost follows from the levels
        f.spent = 0
        for kind, prices in pairs(t and t.renovate or {}) do
          for l = 2, kind == "size" and f.digimon or f[kind] do
            f.spent = f.spent + (prices[l] or 0)
          end
        end
      end
      s.farms[#s.farms + 1] = f
      for k = 0, 7 do
        local id = r:u32(p + F.monIds + 4 * k)
        if id ~= 0 and not home[id] then home[id] = #s.farms end
        id = r:u32(p + F.goodsIds + 4 * k)
        if id ~= 0 then spot[id] = { #s.farms, k + 1 } end
      end
    end
  end
  for i = 0, at.goods.count - 1 do
    local p = at.goods.at + at.goods.size * i
    if r:u32(p) ~= 0 then
      local many = at.goods.levels
      local number, where = r:u16(p + 4), spot[r:u32(p)] or {}
      local g = { kind = math.floor(number / many), level = number % many + 1, farm = where[1], place = where[2] }
      if many > 1 then
        g.age = r:u8(p + 0xE)
        if r:u8(p + 0xF) > 0 then g.left = r:u8(p + 0xF) end
      end
      if content.farm and content.farm.goods[g.kind] then
        s.goods[#s.goods + 1] = g
      else
        skip(T("sav.goods"))
      end
    end
  end

  -- Digimon
  local place, D = {}, at.mons
  for i = 0, Rules.partySize.reserve + 4 do
    local id = r:u32(at.team + 4 * i)
    if id ~= 0 then place[id] = i + 1 end
  end
  for i = 0, D.count - 1 do
    local p = D.at + D.size * i
    local id, species = r:u32(p), s32(r, p + 4)
    local egg = D.egg and math.floor(r:u16(p + D.kind) / D.egg) % 2 == 1
    if egg then species = r:u8(p + D.eggKind) end
    local sp = content.species[species]
    if id ~= 0 and D.friend and math.floor(r:u16(p + D.kind) / D.friend) % 2 == 1 then
      skip(T("sav.friend"))
    elseif id ~= 0 and not (sp and sp.base) then
      skip(T("sav.digimon"))
    elseif id ~= 0 then
      local m = {
        id = species,
        level = r:s16(p + D.level),
        personality = r:u8(p + D.personality),
        aptitude = r:s16(p + D.aptitude),
        loyalty = r:s16(p + D.loyalty),
      }
      m.stress = D.stress and r:s16(p + D.stress) or nil
      m.traits = list(r, p + D.traits, 4)
      m.moves = D.moves and list(r, p + D.moves, 4) or nil
      m.equip = worn[id]
      for k = 1, D.parents and 6 or 0 do -- species and the name of the tamer, 8 bytes each
        local of = r:u16(p + D.parents + 8 * (k - 1))
        if of > 0 and content.species[of] and content.species[of].base then
          m.parents = m.parents or {}
          m.parents[k] = of
        end
      end
      if egg then
        m.egg, m.nick =
          {
            size = r:u16(p + D.eggSize),
            of = m.parents and m.parents[1] and m.parents[2] and { m.parents[1], m.parents[2] },
          }, "DigiEgg"
      else
        local nick = text(r, p + 8, 16, game)
        local own = (sp.name or ""):lower() -- also when it had to be cut off
        if nick ~= "" and nick:lower() ~= own and nick:lower() ~= own:sub(1, 8) then m.nick = nick end
        m.forms = {}
        for k = 0, 4 do
          local f = s32(r, p + D.forms + 4 * k)
          if f >= 0 then m.forms[k] = f end
        end
        if D.unseen then -- bits of the stages whose forms it does not know yet
          local bits = r:u32(p + D.unseen)
          m.highest, m.sees = r:u8(p + D.highest), 4
          for k = 4, 1, -1 do
            if math.floor(bits / 2 ^ k) % 2 == 1 then m.sees = k - 1 end
          end
        end
      end
      m.raceExp = {}
      for k = 0, 7 do
        local v = r:u32(p + D.raceExp + 4 * k)
        if v > 0 then m.raceExp[k] = v end
      end
      -- The original counts down to the next level, the engine up from the last one.
      m.exp = m.level < math.min(99, m.aptitude)
          and math.max(0, Rules.expPerLevel(m.level, sp, content.growth) - r:u32(p + D.left))
        or 0
      local usual = Rules.stats(sp, m.level, content.growth)
      m.extra = {}
      for k, o in pairs(D.stats) do
        m.extra[k] = r:u16(p + o) - usual[k]
      end
      for e = 1, game.elements and #game.elements or 7 do
        local more = r:s16(p + D.resist + 2 * (e - 1)) - (sp.base.resist and sp.base.resist[e] or 500)
        if more ~= 0 then
          m.resistOwn = m.resistOwn or {}
          m.resistOwn[e] = more
        end
      end
      local day = r:u32(p + D.farm)
      m.talked = math.floor(day / 0x400) % 2 == 1 or nil
      if math.floor(day / 2) % 2 == 1 then m.news = { intro = true } end
      if D.trainings then
        m.trained = r:u16(p + D.trainings)
      else
        m.trained = math.floor(day / 0x800) % 2 == 1 or nil
      end
      if m.trained == 0 then m.trained = nil end
      local alone = math.floor(day / 0x4000) % 4
      if alone > 0 then m.alone = alone end
      if D.gained then
        for k = 0, 7 do
          local v = r:u16(p + D.gained + 2 * k)
          if v > 0 then
            m.gained = m.gained or {}
            m.gained[k] = v
          end
        end
      end
      m.hp, m.sp = r:u32(p + D.hp), r:u16(p + D.sp)
      if at.favor and r:u32(at.favor) == id then
        local q = require("src.quests").active(s, content)
        if q then
          m.favor, m.favorQuest = true, q.id
        end
      end
      local n = place[id]
      if n and n <= 5 then
        m.place = n
        s.party[#s.party + 1] = m
      elseif n then
        s.reserve[#s.reserve + 1] = m
        m.order = n
      else
        m.farm = home[id]
        s.farm[#s.farm + 1] = m
      end
    end
  end
  table.sort(s.reserve, function(a, b) return a.order < b.order end)
  for _, m in ipairs(s.reserve) do
    m.order = nil
  end
  if #s.party == 0 then error(T("sav.noteam"), 0) end

  if at.farms.terrains and #s.farms > 1 then skip(T("sav.island")) end
  for _, o in ipairs(at.wireless) do
    if r:u16(o) > 0 then skip(T("sav.wireless")) end
  end
  return St.restore(s, content), left
end

-- The other way round is in src/savout.lua: Sav.write(state, content) -> bytes, { sentences about what the original has
-- no place for }
function Sav.write(...) return require("src.savout")(...) end

return Sav
