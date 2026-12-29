-- Saves of the originals, made up here byte by byte from the layouts in data/games/<id>/save.lua: luajit
-- tests/test_sav.lua
package.path = "./?.lua;" .. package.path
local Sav = require("src.sav")
local function hex(s)
  return (s:gsub(".", function(c) return ("%02x"):format(c:byte()) end))
end
assert(
  hex(Sav.md5("")) == "d41d8cd98f00b204e9800998ecf8427e" and hex(Sav.md5("abc")) == "900150983cd24fb0d6963f7d28e17f72"
)
assert(hex(Sav.md5(("1234567890"):rep(8))) == "57edf4a22be3c955ac49da2e2107b67a")
for n = 54, 66 do
  assert(#Sav.md5(("x"):rep(n)) == 16)
end

local function block(at, charset, fill, count)
  local b = {}
  for i = 0, at.size - 1 do
    b[i] = 0
  end
  local function put(o, v, n)
    v = v % 256 ^ n
    for i = 0, n - 1 do
      b[o + i] = math.floor(v / 256 ^ i) % 256
    end
  end
  local code = {}
  for c, letter in pairs(charset) do
    code[letter] = c
  end
  local function name(o, text)
    for i = 1, #text do
      put(o + 2 * i - 2, code[text:sub(i, i)], 2)
    end
    put(o + 2 * #text, 0xFFFF, 2)
  end
  if at.mark then
    for i = 1, #at.mark do
      b[15 + i] = at.mark:byte(i)
    end
  end
  put(at.counter, count, 4)
  fill(put, name)
  local s = {}
  for i = 0, at.size - 1 do
    s[i + 1] = string.char(b[i])
  end
  s = table.concat(s)
  return Sav.md5(s) .. s:sub(17)
end

local function chip(at, blocks)
  local s = ""
  for i, b in pairs(blocks) do
    s = s .. ("\255"):rep(at.copies[i] - #s) .. b
  end
  return s .. ("\255"):rep(0x10000 - #s)
end

local dwds, dawn, dusk =
  require("data.games.dwds.game"), require("data.games.dawn.game"), require("data.games.dusk.game")
assert(dusk.save == dawn.save)
local function save(game, count, money, more)
  local at = game.save
  return block(at, game.charset, function(put, name)
    name(at.name, "Aab")
    put(at.money, money, 4)
    put(at.time, 64 * 7200, 4)
    put(at.rank, 2, 1)
    put(at.points, 77, 4)
    put(at.map, 3 + (at.firstMap or 0), 2)
    put(at.pos, 120, 2)
    put(at.pos + 2, 88, 2)
    for i = 1, 2 do
      put(at.pos + 96 * i, 120 + 20 * i, 2)
      put(at.pos + 96 * i + 2, 88, 2)
      put(at.pos + 96 * i + 12, 0x521, 2)
    end
    if more then more(put, name, at) end
  end, count)
end

-- which game, which copy
local ds = chip(dwds.save, { save(dwds, 8, 100), save(dwds, 9, 200) })
assert(
  Sav.find(ds) == "dwds" and Sav.find(ds .. "|<--Snip above here (DeSmuME)" .. ("\0"):rep(20)) == "dwds",
  "also with something behind it"
)
local list = Sav.slots(ds, "dwds")
assert(
  #list == 1
    and list[1].slot == 2
    and list[1].money == 200
    and list[1].time == 7200
    and list[1].name == "Aab"
    and list[1].ok
)
local at = dwds.save.copies[2] + 0x2000
local hurt = ds:sub(1, at) .. "?" .. ds:sub(at + 2)
assert(
  Sav.find(hurt) == "dwds" and Sav.slots(hurt, "dwds")[1].money == 100,
  "the older copy when the newer one is damaged"
)
local first = Sav.slots(chip(dwds.save, { save(dwds, 12, 5), save(dwds, 11, 6) }), "dwds")[1]
assert(first.slot == 1 and first.money == 5, "the higher counter is newer")
assert(Sav.find(chip(dawn.save, { save(dawn, 1, 3) })) == "dawn")
assert(
  Sav.find(chip(dusk.save, { save(dusk, 1, 3, function(put, _, at) put(at.flags.at + 8, 0x40, 1) end) })) == "dusk",
  "Dusk marks its saves"
)
assert(select(2, Sav.find(("\255"):rep(0x10000))):find("empty"))
assert(select(2, Sav.find("short")):find("small"))
assert(select(2, Sav.find(("ab"):rep(0x8000))):find("no save"))
local broken = chip(dawn.save, { save(dawn, 1, 3) })
broken = broken:sub(1, 0x3000) .. "?" .. broken:sub(0x3002)
assert(select(2, Sav.find(broken)):find("damaged"))

-- what is in it
package.loaded["src.farm"] = { prepare = function() end }
local growth = { gains = { [0] = {} }, exp = { [0] = {} } }
for _, k in ipairs({ "hp", "sp", "atk", "def", "spirit", "spd" }) do
  growth.gains[0][k] = { min = 100, range = 1 }
end
for l = 0, 98 do
  growth.exp[0][l] = 1000
end

local function content(game)
  local species = {}
  for i = 0, 9 do
    local base = {
      level = 1,
      aptitude = 20,
      growth = 0,
      statType = 0,
      race = 0,
      personalities = 1,
      skills = {},
      hp = 100,
      sp = 50,
      atk = 10,
      def = 10,
      spirit = 10,
      spd = 10,
      resist = { 500, 500, 500, 500, 500, 500, 500, 500 },
    }
    species[i] = { id = i, name = i == 4 and "Ba" or "Mon" .. i, base = base }
  end
  local items = {}
  for i = 0, 500 do
    items[i] = {
      id = i,
      name = "thing",
      bonus = {},
      resist = {},
      statusResist = {},
      category = i < 0x90 and "use" or i < 200 and "weapon" or i < 300 and "armor" or i < 400 and "ring" or "key",
    }
  end
  local g = setmetatable({ evolve = false }, { __index = game })
  return {
    game = g,
    species = species,
    count = 10,
    growth = growth,
    items = items,
    traits = { [7] = { bonus = {}, resist = {}, statusResist = {}, reduce = {}, immune = {} } },
    skills = {},
    maps = {
      info = function(m) return m == 3 and { picture = 7 } or nil end,
      sizes = function(n)
        assert(n == 7)
        return { { 512, 384 }, { 512, 384 }, false, over = 3 }
      end,
      script = function(_, state, host)
        local rect = { x1 = 1, y1 = 2, x2 = 3, y2 = 4, bits = 16 }
        return {
          resume = function()
            state.flags[300] = true -- only in its copy
            host:trigger(2, rect)
            host:zone(0, 5)
            host:place(4, { sprite = 70, x = 30, y = 40, slot = 4, dir = 7, palette = 9, bits = 0x100 })
            host:face(4, 5)
            host:show(4, false)
            host:place(6, { sprite = 71, x = 1, y = 2, slot = 6, dir = 7, palette = 6, bits = 0x100 })
            host:remove(6)
            return { type = "idle" }
          end,
        }
      end,
    },
    farm = {
      types = { [0] = { renovate = { size = { [2] = 10, [3] = 20 }, exp = { [2] = 5 }, food = {} } } },
      goods = {
        [0] = {},
        { levels = { { effect = { what = "rate", race = 3, value = 15 } }, {}, {} } },
        {},
        {},
      },
    },
  }
end

local function mon(put, name, at, i, id, species, level)
  local p = at.mons.at + at.mons.size * i
  local d = at.mons
  put(p, id, 4)
  put(p + 4, species, 4)
  name(p + 8, "Ba")
  put(p + d.level, level, 2)
  put(p + d.aptitude, 20, 2)
  for k = 0, 3 do
    put(p + d.traits + 2 * k, 0xFFFF, 2)
    if d.moves then put(p + d.moves + 2 * k, 0xFFFF, 2) end
  end
  for k = 0, 4 do
    put(p + d.forms + 4 * k, 0xFFFFFFFF, 4)
  end
  for e = 0, 7 do
    if d.egg or e < 7 then put(p + d.resist + 2 * e, 500, 2) end
  end
  put(p + d.loyalty, 60, 2)
  put(p + d.left, 400, 4)
  put(p + d.stats.hp, 200, 4)
  put(p + d.stats.sp, 90, 2)
  for _, k in ipairs({ "atk", "def", "spirit", "spd" }) do
    put(p + d.stats[k], 40, 2)
  end
  put(p + d.hp, 33, 4)
  put(p + d.sp, 12, 2)
  return p, d
end

local function fill(put, name, at)
  local p, d = mon(put, name, at, 0, 101, 4, 10)
  put(p + d.traits + 2, 7, 2)
  put(p + d.forms + 8, 4, 4)
  put(p + d.raceExp + 4, 321, 4)
  put(p + d.resist + 4, 530, 2)
  put(p + d.farm, 0x8400, 4)
  put(p + d.unseen, 0x10, 4)
  put(p + d.highest, 2, 1)
  mon(put, name, at, 1, 102, 5, 20)
  mon(put, name, at, 3, 103, 6, 5)
  mon(put, name, at, 4, 104, 7, 5)
  put(at.team + 4, 102, 4)
  put(at.team + 12, 101, 4)
  put(at.team + 20, 104, 4) -- places 2 and 4, one comes along
  put(at.flags.at + 1, 0x81, 1)
  put(at.flags.at + 25, 0x81, 1) -- 8 and 15, gone after a start; 200 and 207
  put(at.flags.at + math.floor((at.owned + 6) / 8), 2 ^ ((at.owned + 6) % 8), 1)
  put(at.scan.at + 16, 85 * 2 ^ 20 + 3 * 1024 + 9, 4)
  local g = at.gear[1][1]
  put(g, 201, 4)
  put(g + 4, 0x95, 2)
  put(g + 8, 102, 4) -- worn
  put(g + 12, 202, 4)
  put(g + 16, 0x95, 2) -- another one, free
  put(at.use[1], 203, 4)
  put(at.use[1] + 4, 9, 2)
  put(at.use[1] + 6, 12, 2)
  for i = 0, at.keys[2] - 1 do
    put(at.keys[1] + 2 * i, i == 3 and 450 or 0xFFFF, 2)
  end
  local f = at.farms.at
  put(f, 301, 4)
  name(f + at.farms.name, "A")
  for k, v in pairs({ digimon = 3, exp = 2, food = 1, memory = 24 }) do
    if at.farms.bytes[k] then put(f + at.farms.bytes[k], v, 1) end
  end
  put(f + at.farms.monIds, 103, 4)
  put(f + at.farms.goodsIds + 4, 401, 4)
  put(at.goods.at, 401, 4)
  put(at.goods.at + 4, at.goods.levels > 1 and 7 or 2, 2)
  if at.goods.levels > 1 then
    put(at.goods.at + 0xE, 6, 1)
    put(at.goods.at + 0xF, 5, 1)
  end
  if at.deeds then -- the one there made the others grow
    put(at.deeds.at, 301, 4)
    put(at.deeds.at + 4, 103, 4)
    put(at.deeds.at + 8, 3, 2)
    put(at.deeds.at + 10, 1, 1)
  end
  if at.quest then put(at.quest, -1, 2) end
  put(at.farmDays, 36, 2)
end
for _, game in ipairs({ dwds, dawn, dusk }) do
  local bytes = chip(game.save, { save(game, 1, 555, fill) })
  local s, left = Sav.read(bytes, 1, content(game))
  assert(
    s.money == 555
      and s.points == 77
      and s.rank == 2
      and s.time == 7200
      and s.map == 3
      and s.pos[1] == 120
      and s.pos[2] == 88
  )
  assert(s.farmDays == 35, "the 36th day is running, the report at its end says 36")
  assert(
    #s.behind == 2 and s.behind[1][1] == 140 and s.behind[2][1] == 160 and s.behind[2][2] == 88,
    "where the team stands"
  )
  assert(
    #s.party == 2 and s.party[1].id == 5 and s.party[1].place == 2 and s.party[2].id == 4 and s.party[2].place == 4
  )
  assert(#s.reserve == 1 and s.reserve[1].id == 7 and #s.farm == 1 and s.farm[1].id == 6 and s.farm[1].farm == 1)
  local m = s.party[2]
  assert(m.nick == nil and not m.called, "the name of its species is no nickname")
  assert(not s.party[1].nick and s.party[1].called == 4, "and that of another species is the one it had before")
  assert(m.level == 10 and m.exp == 600 and m.hp == 33 and m.sp == 12 and m.loyalty == 60 and m.aptitude == 20)
  assert(s.party[1].exp == 0, "at its limit")
  assert(m.stats.hp == 200 and m.stats.sp == 90 and m.stats.atk == 40 and #m.traits == 1 and m.traits[1] == 7)
  assert(m.sees == 3 and m.highest == 2, "how far it got")
  assert(
    m.forms[2] == 4 and m.forms[0] == nil and m.raceExp[1] == 321 and m.resistOwn[3] == 30 and m.resistOwn[1] == nil
  )
  assert(m.talked and not m.trained and m.alone == 2)
  assert(
    s.party[1].equip.weapon == 0x95 and m.equip == nil and s.items[0x95] == 2 and s.items[9] == 12 and s.items[450] == 1
  )
  assert(
    s.flags[200]
      and s.flags[207]
      and not s.flags[201]
      and (s.flags[8] == nil) == (game.maps.passing ~= nil)
      and s.owned[6]
      and not s.owned[5]
      and s.scan[4] == 85
      and s.seen[4] == 9
      and s.beaten[4] == 3
  )
  local f, g = s.farms[1], s.goods[1]
  assert(
    #s.farms == 1 and f.name == "A" and f.digimon == 3 and f.picture and g.kind == 2 and g.farm == 1 and g.place == 2
  )
  if game == dwds then
    assert(f.spent == 35 and g.level == 2 and g.age == 6 and g.left == 5)
    local d = s.deeds[1]
    assert(#s.deeds == 1 and d.m == s.farm[1] and d.good == 1 and d.level == 1 and d.done and f.spurt[3] == 15)
    local St = require("src.state")
    local kept = (loadstring or load)(St.text(St.copy(s)))()
    d = St.restore(kept, content(game)).deeds[1]
    assert(d.m == kept.farm[1] and d.good == 1 and not d.who, "our own save keeps it too")
  else
    assert(g.level == 1 and f.memory == 24 and s.vars.quest == -1)
  end
  assert(#left == 0)
end

-- an egg of Dawn; a place this version does not have; nobody in the team
local egg = chip(dawn.save, {
  save(dawn, 1, 1, function(put, name, at)
    fill(put, name, at)
    local p, d = mon(put, name, at, 6, 105, 156, 1)
    put(p + d.kind, d.egg, 2)
    put(p + d.eggKind, 3, 1)
    put(p + d.eggSize, 700, 2)
    put(p + d.parents, 4, 2)
    put(p + d.parents + 8, 5, 2)
    put(p + d.parents + 16, 0xFFFF, 2)
    put(at.map, 999, 2)
    put(at.wireless[1], 4, 2)
    local e = at.eggs + 8
    put(e, 2, 1)
    put(e + 1, 7, 1)
    put(e + 2, 5, 2)
    put(e + 4, 4, 2)
    put(e + 6, 4720, 2)
  end),
})
local with = content(dawn)
with.eggs = { kinds = { [0] = { into = {} }, { into = { { id = 2 }, { id = 3 } } } } }
local s, left = Sav.read(egg, 1, with)
local e = s.farm[2]
assert(e.egg.of[2] == 5 and e.parents[1] == 4 and not e.parents[3])
local r = s.eggs[1]
assert(
  not s.eggs[0] and r.count == 7 and r.size == 4720 and r.of[1] == 5 and r.forms[3] and not r.forms[2],
  "the list of the eggs"
)
assert(e.id == 3 and e.egg.size == 700 and s.map == nil and left[1]:find("place") and left[2]:find("wireless"))
assert(not pcall(Sav.read, chip(dwds.save, { save(dwds, 1, 1) }), 1, content(dwds)))

-- after a link: one of a friend is on the island, one's own is with the friend; and the letter that ends the name of an
-- island
local link = chip(dawn.save, {
  save(dawn, 1, 1, function(put, name, at)
    fill(put, name, at)
    local p, d = mon(put, name, at, 7, 106, 8, 9)
    put(p + d.kind, d.friend, 2)
    p = mon(put, name, at, 8, 107, 9, 9)
    put(p + d.kind, 4, 2)
    put(at.farms.at + at.farms.name + 2, at.farms.island, 2)
    put(at.farms.at + at.farms.name + 4, 0xFFFF, 2)
  end),
})
local s, left = Sav.read(link, 1, content(dawn))
assert(#s.farm == 2 and s.farm[2].id == 9 and #left == 1 and left[1]:find("friends"))
assert(s.farms[1].name == require("src.lang").text("farm.island", "A"))

-- and the other way round: what was written is read the same
local function same(a, b, path)
  assert(type(a) == type(b), path .. ": " .. tostring(a) .. ", " .. tostring(b))
  if type(a) ~= "table" then
    assert(a == b, path .. ": " .. tostring(a) .. ", " .. tostring(b))
    return
  end
  for k in pairs(a) do
    same(a[k], b[k], path .. "." .. tostring(k))
  end
  for k in pairs(b) do
    assert(a[k] ~= nil, path .. "." .. tostring(k) .. " is new")
  end
end
local Bytes = require("src.rom.bytes")
local function seven() return 7 end
for _, game in ipairs({ dwds, dawn, dusk }) do
  local c, at = content(game), game.save
  c.eggs = game ~= dwds and with.eggs or nil
  local first = Sav.read(chip(at, { save(game, 1, 555, fill) }), 1, c)
  local a = Sav.read(chip(at, { save(game, 1, 555, fill) }), 1, c)
  a.farm[1].nick, a.farm[1].name = "Long", "Long"
  if game ~= dwds then
    a.farms[1].name = require("src.lang").text("farm.island", "A")
    a.farm[2] = {
      id = 3,
      level = 1,
      nick = "DigiEgg",
      hp = 1,
      sp = 1,
      traits = {},
      egg = { size = 700, of = { 4, 5 } },
      parents = { 4, 5 },
      farm = 1,
      aptitude = 20,
      loyalty = 33,
      exp = 0,
      moves = {},
    }
    a.eggs = { [1] = { count = 7, size = 4720, of = { 5, 4 }, forms = { [3] = true } } }
    require("src.state").restore(a, c)
  end
  require("src.quests").met(a, c) -- the team counts as had, as in a save of the original
  require("src.quests").best(a) -- and its levels
  for _, list in ipairs({ a.party, a.reserve, a.farm }) do -- with the fix "names" they go by what they are now
    for _, m in ipairs(list) do
      m.called = nil
    end
  end
  local before = a.flags[300]
  local out, left = Sav.write(a, c, seven)
  assert(
    #out == 0x10000 and Sav.find(out) == game.id and a.flags[300] == before,
    "what the script of the place does is not kept"
  )
  assert(#left == 0, table.concat(left, "; "))
  assert(out:sub(1, at.size) == out:sub(at.copies[2] + 1, at.copies[2] + at.size) and Sav.slots(out, game.id)[1].ok)
  local b, lost = Sav.read(out, 1, c)
  assert(#lost == 0, lost[1])
  for f in pairs(b.flags) do
    if not a.flags[f] then
      assert(game.writer and f == game.writer.flag or at.met and f >= at.met or f >= at.owned and f < at.owned + 10, f)
      b.flags[f] = nil
    end
  end
  if a.farm[2] then
    a.farm[2].forms, a.farm[2].extra, a.farm[2].sees, a.farm[2].highest =
      nil, b.farm[2].extra, b.farm[2].sees, b.farm[2].highest
    a.farm[2].raceExp, a.farm[2].personality = {}, 0
    a.farm[2].name = b.farm[2].name
  end
  b.seed, b.play = a.seed, a.play -- the original has no room for them, so whoever comes back from there gets new ones
  same(a, b, game.id)

  -- the place
  local r, A = Bytes.new(out), at.scene
  assert(r:u16(at.map) == 3 + (at.firstMap or 0) and r:u32(at.pos + 8) == 0 and r:u32(at.pos + 0xC) == 0x2113)
  local p = at.pos + 4 * 96
  assert(
    r:s16(p) == 30
      and r:s16(p + 2) == 40
      and r:u16(p + 4) == 70
      and r:u32(p + 8) == 4
      and r:u32(p + 0xC) == 0x1101
      and r:u16(p + 0x10) == 5
      and r:u16(p + 0x12) == 3
      and r:u16(p + 0x16) == 9
  )
  assert(r:u16(at.pos + 6 * 96 + 4) == 0xFFFF and r:u16(at.pos + 3 * 96 + 4) == 0xFFFF, "nobody there")
  assert(
    r:u32(A.view) == 7
      and r:u32(A.view + 4) == 0
      and r:u32(A.view + 0x20) == 0xFF000000
      and r:u16(A.view + 0x30) == 64
      and r:u16(A.view + 0x34) == 0
      and r:u16(A.view + 0x50) == 5
  )
  assert(r:u16(A.rects) == 0xFFFF and r:u16(A.rects + 20) == 1 and r:u16(A.rects + 28) == 16)

  -- too much, too long, with a letter nobody there can write
  a.name, a.party[1].nick, a.party[1].wants = "Aab\226\130\172deX", "Ba", { 3 }
  for id = 150, 199 do
    a.items[id] = 2
  end
  out, left = Sav.write(a, c, seven)
  assert(#left == 3 and table.concat(left):find("Aab") and #Sav.read(out, 1, c).party == 2, table.concat(left, "; "))
  -- what a mod brought stays out, and one is told
  a.items[10000], c.items[10000] = 2, { id = 10000, name = "Repel", category = "use" }
  out, left = Sav.write(a, c, seven)
  assert(#left == 4 and table.concat(left):find("Repel") and not Sav.read(out, 1, c).items[10000])
  a.map = 999
  assert(not pcall(Sav.write, a, c, seven), "in no place")
end
print("sav ok")
