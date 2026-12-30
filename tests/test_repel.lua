-- The mod "repel" with a made-up game: luajit tests/test_repel.lua
package.path = "./?.lua;" .. package.path
local Mods, Lang, Items = require("src.mods"), require("src.lang"), require("src.items")
local Heal = require("src.heal")
local mod = require("data.mods.repel.mod")
local ID = require("src.modding.numbers").of("items", "repel:repel")
Mods.all = { mod }

local use, wear = { 1, 2 }, { 3 }
local content = {
  game = { id = "dwds" },
  species = {},
  items = {
    { id = 1, name = "Chip", category = "use", effect = "hp", price = 40, sell = 20 },
    { id = 2, name = "Pass", category = "key" },
    { id = 3, name = "Sword", category = "weapon", price = 9, sell = 4 },
  },
  shops = {
    [0] = { type = "gear", weapons = wear, armor = {} },
    { type = "items", items = use },
    { type = "items", items = { 2 } },
  },
}
local function apply(on)
  Mods.values = { repel = on }
  Mods.undo(content)
  Mods.apply(content)
  assert(not content.modError, content.modError)
end
local function left(state) return state.modded.repel.data.left end
local function with(n) return { modded = { repel = { data = { left = n } } } } end
local function walk(state, field) return Mods.tell(content, "walk", state, content, field) end

apply(false)
assert(not content.items[ID] and content.shops[1].items == use, "off at first")
assert(walk(with(5), {}) == false, "without the mod nothing keeps them away")

apply(true)
for _, id in ipairs({ "dwds", "dawn", "dusk", "lostevo" }) do
  assert(#Mods.list({ id = id }) == 1, id)
end

-- the shops: those with things to use, and their own lists stay as they are
assert(#use == 2 and #content.shops[1].items == 3 and content.shops[1].items[3] == ID)
assert(#content.shops[2].items == 1 and not content.shops[0].items)

-- its words follow the language
local it = content.items[ID]
assert(it.name == "Repel" and it.text:find("wild Digimon") and it.effect == nil)
Lang.use("de")
assert(it.name == "Schutz")
Lang.use("en")

-- buying one, and using it
local state = { money = 500, items = {}, flags = {}, party = {} }
assert(Items.buy(state, content, ID, 2) and state.items[ID] == 2 and state.money == 500 - 2 * mod.price)
assert(it.deed.can(state) and it.deed.go(state) == Lang.text("mod.repel.begins"))
local can, why = it.deed.can(state)
assert(not can and why == Lang.text("mod.repel.still"), "one at a time")
local function calm() return Mods.tell(content, "calm", state, content, {}) end
assert(calm(), "it works at once, not only after a step")
local field, steps = {}, 0
while walk(state, field) do
  steps = steps + 1
  assert((field.toast ~= nil) == (steps == mod.steps), "it says so when it is over, not before")
end
assert(steps == mod.steps and left(state) == nil and it.deed.can(state) and not calm(), "over")

-- all hooks are called, whichever says no
local called = 0
local before = content.hooks
content.hooks = { walk = { before.walk[1], function() called = called + 1 end } }
state.modded.repel.data.left = 2
assert(walk(state, field) == true and called == 1 and walk({}, field) == false and called == 2)
content.hooks = before

-- a save keeps those in the bag while the mod is off, but no nonsense
apply(false)
assert(not content.items[ID] and content.shops[1].items == use, "nothing of it stays")
local save = { items = { [1] = 1, [ID] = 2, [77] = 3 }, party = {}, reserve = {}, farm = {} }
pcall(Heal.state, save, content) -- nobody is in the team: that is another matter
assert(save.items[ID] == 2 and save.items[1] == 1 and save.items[77] == nil)
apply(true)
assert(walk(with("x"), {}) == false and walk(with(-1), {}) == false and walk({ modded = 3 }, {}) == false)
print("repel ok")
