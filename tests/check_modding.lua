-- Mods of others with real ROMs (not part of the normal tests): the example mod in World DS, one that borrows pictures
-- from Dawn or Dusk, and that a .sav for the original has nothing of either. ROM paths: DWDS_ROM and DAWN_ROM; SAVE: a save-dwds.lua
-- of a story that has begun.
package.path = "./?.lua;" .. package.path
local function read(path)
  local f = assert(io.open(path, "rb"))
  local s = f:read("*a")
  f:close()
  return s
end
local files = {}
for _, name in ipairs({ "mod.lua", "main.lua", "tea.png", "watcher.png" }) do
  files["mods/frost_pack/" .. name] = read("examples/mods/frost_pack/" .. name)
end
local fs = {}
function fs.getInfo(path)
  if files[path] then return { type = "file" } end
  for name in pairs(files) do
    if name:sub(1, #path + 1) == path .. "/" then return { type = "directory" } end
  end
end
function fs.getDirectoryItems(path) return path == "mods" and { "borrower", "frost_pack" } or {} end
function fs.read(path) return files[path] end
function fs.load(path) return loadstring(files[path]) end
function fs.write(path, text)
  files[path] = text
  return true
end

local Games, Mods = require("src.games"), require("src.mods")
local Numbers, Rules = require("src.modding.numbers"), require("data.rules")
local St, Saves = require("src.state"), require("src.saves")
local ds, dawn = read(assert(os.getenv("DWDS_ROM"))), read(assert(os.getenv("DAWN_ROM")))
local began = read(assert(os.getenv("SAVE"), "set SAVE to a save-dwds.lua"))
local other = Games.find(dawn).id
function Mods.has(id) return id == other end
function Mods.open() return Games.guest(dawn) end
files["mods/borrower/mod.lua"] = ('return { id = "borrower", api = 1, version = "1", game = "dwds", uses = "%s" }'):format(
  other
)
local ICON -- any item there is
for n in pairs(Games.guest(dawn).items) do
  ICON = math.min(ICON or n, n)
end
files["mods/borrower/main.lua"] = ([[
local mod = ...
local there = mod.games.%s
mod.digimon { id = "moon", name = "Moon", like = "Gabumon", look = there.digimon("Lunamon"), wild = {} }
mod.npc { place = 1, x = 300, y = 300, look = there.npc_sprite(3), words = "Hello." }
mod.item { id = "thing", name = "Thing", icon = there.item_icon(%d) }
mod.npc { place = 1, x = 340, y = 300, look = mod.games.dwds.digimon_sprite("Agumon", { hue = 90 }), words = "Hi." }
]]):format(other, ICON)
love = { filesystem = fs }

local content = Games.load(ds)
local plain = {}
local function lines(sp)
  local out = {}
  for i, e in ipairs(sp.evolutions or {}) do
    out[i] = e.target
  end
  return table.concat(out, ",")
end
for k, v in pairs(content.species) do
  plain[k] = lines(v)
end
local start = os.clock()
Mods.scan()
Mods.values = { frost_pack = true, borrower = true }
Games.adjust(content)
for id, why in pairs(content.modErrors) do
  error(id .. ": " .. why)
end
for id, list in pairs(content.modNotes) do
  print(id, table.concat(list, "\n"))
end
print(("both take %.2f s"):format(os.clock() - start))
local frost, moon = Numbers.of("species", "frost_pack:frostgabumon"), Numbers.of("species", "borrower:moon")
local sp = content.species[moon]
assert(content.sprite(moon) and content.fieldSprite(sp.walker) and content.menuSprite(sp.face))
assert(content.sprite(moon) == content.sprite(moon), "the same table each time")
assert(content.sprite(frost).rgba ~= content.sprite(content.species[frost].degeneratesTo).rgba)
assert(content.itemIcon(Numbers.of("items", "borrower:thing")).w)
for _, p in ipairs(content.stories.people) do
  if p.mod == "borrower" then assert(content.fieldSprite(p.look).anims[7], "it stands there") end
end

-- A .sav is the same with a modded Digimon and item in the save and without
local function save(modded)
  local state = St.restore(assert(loadstring(began))(), content)
  if modded then
    state.reserve[#state.reserve + 1] = St.newMon(content, frost, 20)
    state.items[Numbers.of("items", "frost_pack:hot_tea")] = 3
    state.scan[frost], state.seen, state.beaten = 40, state.seen or {}, state.beaten or {}
    state.seen[frost], state.beaten[frost] = 3, 4
    if state.owned then state.owned[frost] = true end
  end
  files["save-dwds.lua"] = St.text(St.copy(state, content))
  math.randomseed(5) -- everything in a .sav has a number, counted on from one by chance
  local bytes, name, left = Saves.exportSav({ id = "dwds", slot = 1, file = "save-dwds.lua", name = "A" }, content)
  assert(bytes, name)
  return bytes, left
end
local without = save(false)
local with, left = save(true)
print(table.concat(left, "\n"))
local other_ = 0
for i = 1, #without do
  if without:byte(i) ~= with:byte(i) then other_ = other_ + 1 end
end
assert(other_ == 0, other_ .. " bytes are other")
assert(content.species[frost], "the mods are on again")
Mods.values = {}
Games.adjust(content)
for k, v in pairs(content.species) do
  assert(plain[k] == lines(v), k)
end
assert(Rules and not content.species[frost])
print("modding checks passed")
