-- The corrected mistakes of the originals: luajit tests/test_fixes.lua
package.path = "./?.lua;" .. package.path
local wrote
love = {
  filesystem = {
    write = function(_, s) wrote = s end,
    getInfo = function() return wrote end,
    load = function() return load(wrote) end,
  },
  window = { getFullscreen = function() return false end },
}
local Fixes, Items, C = require("src.fixes"), require("src.items"), require("src.combat")
local ds, dawn, dusk = require("data.games.dwds.game"), require("data.games.dawn.game"), require("data.games.dusk.game")
for _, g in ipairs({ ds, dawn, dusk }) do
  assert(Fixes.on(g, "wild") and Fixes.on(g, "routes") == (g == ds) and Fixes.on(g, "gates") == (g ~= ds))
end
assert(
  Fixes.on(ds, "heal")
    and not Fixes.on(ds, "gear")
    and Fixes.on(dawn, "gear")
    and not Fixes.on(dusk, "heal")
    and not Fixes.on({}, "gear"),
  "on at first, where there is such a mistake"
)

-- kept by the settings, for each game by itself
local ok, Settings = pcall(require, "src.settings")
assert(ok, Settings)
Settings.fix(dawn, "gear", false)
assert(not Fixes.on(dawn, "gear") and Fixes.on(dusk, "gear") and Fixes.on(ds, "heal"))
Fixes.off = {}
Settings.load()
assert(not Fixes.on(dawn, "gear") and Fixes.on(dusk, "gear"), "read again")

-- a robe that says Water and raises Fire
local robe = {
  id = 191,
  category = "armor",
  name = "Robe",
  bonus = {},
  resist = { [3] = 30 },
  named = { [7] = 30 },
  statusResist = {},
  set = {},
}
local content = { game = dawn, items = { [191] = robe }, species = {} }
local m = { equip = { armor = 191 } }
assert(Items.bonus(content, m).resist[3] == 30 and not Items.bonus(content, m).resist[7], "as in the original")
Settings.fix(dawn, "gear", true)
assert(Items.bonus(content, m).resist[7] == 30 and not Items.bonus(content, m).resist[3], "as its text says")
assert(Items.resist({ game = ds }, { resist = robe.resist }) == robe.resist, "World DS has them right")
local named = setmetatable({}, { __index = function(_, id) return { name = "Kind" .. id } end })
local function like(ids, text) return ids and text:find("Kind" .. ids[1] .. " .-Kind" .. ids[2]) end
for _, g in ipairs({ ds, dawn, dusk }) do
  for _, f in ipairs(g.fixes) do
    local text = Fixes.describe({ game = g, items = content.items, species = named, skills = named }, f)
    assert(
      #Fixes.title(f) > 5
        and not text:find("[{?]")
        and (f.pads or like(f.species or f.skills, text) or text:find("Water %+30") and text:find("to Fire")),
      text
    )
  end
end

-- the middle of a transfer pad: the pad itself, in Training Peak only while it leads home
local late = { [0x7D] = true, [0x7F] = true, [0x94] = true }
assert(Fixes.pad(ds, 25, 0, {}) == 12 and Fixes.pad(ds, 25, 12, {}) == 12 and Fixes.pad(ds, 14, 0, {}) == 0)
assert(Fixes.pad(ds, 24, 3, {}) == 3 and Fixes.pad(ds, 24, 3, late) == 4)
late[0x8D] = true
assert(Fixes.pad(ds, 24, 3, late) == 3 and Fixes.pad(dawn, 25, 0, {}) == 0)
Settings.fix(ds, "pads", false)
assert(Fixes.pad(ds, 25, 0, {}) == 0, "as in the original")
Settings.fix(ds, "pads", true)

-- a heal among the usual skills
local function mon(place, hp, enemy) return { hp = hp, stats = { hp = 100 }, place = place, enemy = enemy, level = 5 } end
local heal = { id = 1, kind = 2, own = true, targets = 4, effects = { { type = 0x10, value = 30 } } }
local hit = { id = 2, kind = 0, targets = 4, effects = { { type = 1, value = 3 } } }
local a, b, foe = mon(2, 100, true), mon(4, 100, true), mon(3, 100)
a.skills, a.weights = { heal, hit }, { 99, 1 }
local function choose(on) return C.choose(a, { a, b }, { foe }, hit, math.random, on) end
for _ = 1, 50 do
  assert(choose(true) == hit, "nobody needs it")
end
b.hp = 60
a.hp = 90
local healed = 0
for _ = 1, 100 do
  local s, t = choose(true)
  if s == heal then
    healed = healed + 1
    assert(t == b, "the weaker one")
  end
end
assert(healed > 80)
a.weights = { 100 }
assert(choose(false) == nil and choose() == nil, "as in the original")
local s, t = choose(true)
C.use(a, s, C.reach({ a, b }, s, t), math.random, { a, b })
assert(b.hp == 90)
local wide = { id = 1, kind = 2, own = true, targets = 14, effects = heal.effects }
a.skills, a.hp, b.hp = { wide }, 50, 40
s, t = choose(true)
C.use(a, s, C.reach({ a, b }, s, t), math.random, { a, b })
assert(b.hp == 70)
local raise = {
  id = 1,
  kind = 2,
  own = true,
  targets = 4,
  effects = { { type = 0x12, value = 999 }, { type = 0x10, value = 80, percent = true } },
}
a.skills = { raise }
assert(choose(true) == hit, "nobody is down")
b.hp = 0
s, t = choose(true)
assert(s == raise and t == b)
C.use(a, s, C.reach({ a, b }, s, t), math.random, { a, b })
assert(b.hp == 80)
local cure = { id = 1, kind = 2, own = true, targets = 4, effects = { { type = 0x14, value = 999 } } }
a.skills = { cure }
assert(choose(true) == hit)
b.status = { id = C.POISON }
assert(select(2, choose(true)) == b)
print("fixes ok")
