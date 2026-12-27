-- Items, shops, wearing and using with invented records: luajit tests/test_items.lua
package.path = "./?.lua;" .. package.path
local Items = require("src.items")
local Reader = require("src.rom.items")
local Combat = require("src.combat")
local St = require("src.state")

local function u16(v)
  v = v % 65536
  return string.char(v % 256, math.floor(v / 256))
end

-- a record from { [offset] = u16 }, `size` bytes long
local function rec(size, t)
  local out = {}
  for o = 0, size - 2, 2 do
    out[#out + 1] = u16(t[o] or 0)
  end
  return table.concat(out)
end

-- Reading: heals 30% of the HP of three places, usable in battle
local heal = Reader.use(rec(24, { [4] = 1, [6] = 25, [0xE] = 0x0101, [0x10] = 30, [0x16] = 0x4E00 }), 0, "Heal")
assert(
  heal.effect == "hp" and heal.percent and heal.value == 30 and heal.targets == 14 and heal.battle and not heal.all
)
assert(heal.price == 25 and heal.sell == 12 and heal.tier == 1)
local function gear(id, cat, t)
  t[0xC] = t[0xC] or 0xFFFF
  return Reader.gear(rec(82, t), id, "g" .. id, cat)
end
local sword = gear(50, "weapon", { [2] = 0x0205, [6] = 100, [0xC] = 7, [0x16] = 11, [0x4A] = 4 }) -- level 5, race 2
local coat = gear(60, "armor", { [2] = 0x0A01, [6] = 50, [0x18] = 6, [0x24] = 100, [0x34] = 200 }) -- everybody
local ring = gear(70, "ring", { [2] = 0x0A01, [6] = 40, [0xC] = 0, [0x3C] = 3, [0x3E] = 2 })
assert(sword.level == 5 and sword.race == 2 and sword.skill == 7 and sword.bonus.atk == 11 and sword.set.atk == 4)
assert(
  coat.race == nil
    and coat.skill == nil
    and coat.bonus.def == 6
    and coat.resist[1] == 100
    and coat.statusResist[1] == 200
)
assert(ring.skill == nil and ring.bonus.hit == 3 and ring.bonus.eva == 2)

-- The tighter records of Dawn and Dusk
do
  local cfg = require("data.games.dawn.shops")
  for i, t in pairs({
    [0] = "farm",
    [1] = "farm",
    [2] = "goods",
    [9] = "goods",
    [10] = "gear",
    [17] = "gear",
    [18] = "items",
    [25] = "items",
  }) do
    assert(cfg.shops[i].type == t, "who sells what: the words of the clerks fit")
  end
  local h = Reader.use(rec(20, { [4] = 70, [0xA] = 0x0001, [0xC] = 150, [0x12] = 0x4E00 }), 88, "Heal", cfg.use)
  assert(
    h.effect == "hp"
      and not h.percent
      and h.value == 150
      and h.targets == 14
      and h.battle
      and h.price == 70
      and h.sell == 35
  )
  local r = Reader.gear(
    rec(72, { [2] = 0x0A01, [4] = 1, [6] = 1, [0x16] = 3, [0x20] = 30, [0x32] = 100, [0x3E] = 20 }),
    143,
    "Robe",
    "armor",
    cfg.gearRecord
  )
  assert(r.level == 1 and not r.race and not r.skill and r.price == 65537 and r.sell == 32768 and r.bonus.atk == 3)
  assert(r.resist[2] == 30 and not r.resist[3], "slot by slot like the program, not by the names")
  assert(r.named[3] == 30 and not r.named[2], "and by the names")
  assert(r.statusResist.ko == 100 and r.bonus.run == 20)
  local one = { [1] = { category = "ring" }, [2] = { category = "weapon" } }
  local c = { items = one, game = { shops = { carry = { gear = 5, together = true } } } }
  assert(Items.room({ items = { [1] = 2, [2] = 2 }, party = {} }, c, 1) == 1)
end

local content = {
  items = { [0] = heal, [50] = sword, [60] = coat, [70] = ring, [80] = { id = 80, category = "key" } },
  sets = { { weapon = 50, armor = 60, ring = 70 } },
  skills = { [7] = { id = 7, name = "Cut" } },
  species = { [0] = { id = 0, name = "x", base = nil } },
  game = { id = "test", starters = {} },
  count = 1,
}
local s = { party = {}, reserve = {}, farm = {}, items = {}, flags = {}, money = 210, rank = 0 }

-- buying and selling
assert(Items.buy(s, content, 0, 4) and s.items[0] == 4 and s.money == 110)
local ok, why = Items.buy(s, content, 50, 2)
assert(not ok and why == "money")
assert(Items.buy(s, content, 50) and s.money == 10)
ok, why = Items.sell(s, content, 80)
assert(not ok and why == "price")
assert(Items.sell(s, content, 0, 2) and s.money == 34 and s.items[0] == 2)
s.items[0] = 98
assert(Items.add(s, content, 0, 5) == 1 and s.items[0] == 99)
s.items[60] = 50
assert(Items.room(s, content, 60) == 0)
s.items[60] = 1
s.items[70] = 1

-- wearing (demo stats: no base record, so give the race here)
local m = St.newMon(content, 0, 5)
s.party[1] = m
content.species[0].base = nil
local plain = m.stats.atk
content.species[0] = setmetatable({ id = 0, name = "x" }, { __index = function(_, k) return nil end })
local function refresh(c, x) St.refresh(c, x) end
ok, why = pcall(Items.canWear, content, m, 60)
assert(ok, why)
assert(Items.wear(s, content, m, "armor", 60, refresh) and Items.free(s, 60) == 0)
ok, why = Items.sell(s, content, 60)
assert(not ok and why == "none", "worn things stay")
ok, why = Items.wear(s, content, m, "ring", 60, refresh)
assert(not ok and why == "item")
m.level = 4
ok, why = Items.canWear(content, m, 50)
assert(not ok and why == "level")
m.level = 5
ok, why = Items.canWear(content, m, 50)
assert(not ok and why == "race")
content.species[0].race = 2
assert(Items.wear(s, content, m, "weapon", 50, refresh) and m.stats.atk == plain + 11 and m.skills[1].id == 7)
assert(
  Items.wear(s, content, m, "ring", 70, refresh) and m.stats.atk == plain + 15 and m.gear.set,
  "a full set counts more"
)
assert(m.eva == 2 and m.resist[1] == 600 and m.resist[2] == 500)
assert(Items.wear(s, content, m, "weapon", nil, refresh) and m.stats.atk == plain and not m.gear.set)

-- using: only what helps, and one item for all it covers
local a, b =
  { hp = 10, sp = 5, place = 2, stats = { hp = 100, sp = 5 } },
  { hp = 0, sp = 5, place = 3, stats = { hp = 100, sp = 5 } }
local side = { a, b }
local r = Items.use(s, content, 0, Combat.reach(side, heal, a))
assert(#r == 1 and a.hp == 40 and b.hp == 0 and s.items[0] == 98)
a.hp = 100
assert(Items.use(s, content, 0, { a }) == nil and s.items[0] == 98, "no waste")

-- stock: two tiers for each race, the same until the story clears the flag
local shop = {
  stock = { flag = 9, [false] = { roll = { [0] = 2, 2, 2, 2, 2, 2 }, bands = { { 1, 0 }, { 2, 1 } } } },
  gear = { { category = "weapon", from = 100, to = 115 }, { category = "armor", from = 200, to = 215 } },
}
local c2 = {
  game = { shops = shop },
  items = {},
  shops = {
    [0] = { type = "gear", weapons = { 1 }, armor = { 2 }, rings = { 3 } },
    [2] = { type = "items", items = { 5, 6 } },
  },
}
for race = 0, 7 do
  for tier = 0, 1 do
    c2.items[100 + 2 * race + tier] = { race = race, tier = tier, category = "weapon" }
    c2.items[200 + 2 * race + tier] = { race = race, tier = tier, category = "armor" }
  end
end
local st = { flags = {}, rank = 0 }
local seed = 0
local function rng(n)
  seed = (seed * 5 + 3) % 16
  return math.floor(seed / 16 * n) + 1
end
local stock = Items.stock(st, c2, 0, rng)
assert(
  #stock.weapons == 17
    and stock.weapons[1] == 1
    and stock.weapons[2] == 100
    and stock.weapons[17] == 115
    and #stock.armor == 17
)
assert(st.flags[9] and #Items.stock(st, c2, 2, rng) == 2 and Items.stock(st, c2, 7, rng) == nil)
-- saving keeps money, food, the stock of the shops and what is worn (a file in memory, never the player's save)
do
  local kept, real = nil, love
  love = {
    filesystem = {
      write = function(_, t)
        kept = t
        return true
      end,
      getInfo = function() return kept and {} end,
      load = function() return assert(loadstring(kept)) end,
    },
  }
  s.food, s.shops, m.place = 12, { [0] = { weapons = { 50 }, armor = { 60 } } }, 2
  St.save(s, content)
  local back = St.load(content)
  love = real
  assert(back.money == s.money and back.food == 12 and back.items[0] == s.items[0] and back.shops[0].weapons[1] == 50)
  assert(
    back.party[1].equip.armor == 60 and back.party[1].equip.weapon == nil and back.party[1].stats.def == m.stats.def
  )
end
-- In the menu it reaches neighbours among the fighters and among the three of the reserve and stays inside of them
do
  local a, b, c, d = { place = 1 }, { place = 2 }, { place = 3 }, { place = 5 }
  local x, y, z, away = {}, {}, {}, {}
  local st = { party = { a, b, c, d }, reserve = { x, y, z }, farm = { away } }
  local function same(targets, m, ...)
    local got, want = Items.reach(st, { targets = targets }, m), { ... }
    assert(#got == #want, #got)
    for i, w in ipairs(want) do
      assert(got[i] == w)
    end
  end
  same(4, a, a)
  same(4, z, z)
  same(14, a, a, b, c) -- moved inwards
  same(14, d, c, d)
  same(6, a, a, b) -- itself and the one to the right
  same(6, d, d)
  same(14, x, x, y, z)
  same(6, y, y, z)
  same(6, z, y, z)
  same(31, b, a, b, c, d)
  same(31, z, x, y, z)
  same(14, away, away)
end

-- More EXP: only in a battle, once for the item
do
  local content = { items = { [21] = { category = "use", effect = "exp", value = 500, targets = 31 } } }
  local st = { items = { [21] = 2 }, party = {} }
  local p, q = { hp = 0 }, { hp = 5 }
  assert(Items.use(st, content, 21, { p, q }) == nil and st.items[21] == 2)
  local r = Items.use(st, content, 21, { p, q, q }, true)
  assert(#r == 1 and r[1].exp == 500 and r[1].who == q and st.items[21] == 1)
end

print("item tests passed")
