-- The farm islands of Digimon Story: Lost Evolution, in the form of src/rom/dwfarm.lua. Two things differ: a board has
-- ten levels, here ten boards (number 10 * board + level from 0 on) with `board` and `level`; and a board of music
-- gives EXP itself (exp) instead of a rate. Goods have the numbers they have among the items.
local Lang = require("src.lang")
local Words = require("src.rom.words")
local M = {}

-- What goods raise; 6 to 14 are EXP: the first value for everybody, the second for one race. A game with other numbers
-- has cfg.kinds, for trainings as well: the same with first = the number of EXP for race 0, and most = { what = value }.
local DEEDS = { "hp", "sp", "atk", "def", "spd", [15] = "loyalty", [16] = "money" }
local function deed(a9, at, kinds)
  local kind = a9:s16(at + 8)
  local d = { what = (kinds or DEEDS)[kind], chance = a9:u8(at + 4) }
  if not d.what then
    d.what, d.race = "exp", kind - (kinds and kinds.first or 6)
  end
  d.weights = { 0, a9:u8(at + 5), a9:u8(at + 6), a9:u8(at + 7) }
  d.values = { 0, 0, a9:s16(at + 10), a9:s16(at + 12) }
  d.value = d.values[3]
  d.max = a9:s16(at + 14)
  if d.max < 0 then d.max = kinds and kinds.most[d.what] end
  return d
end

-- What can be done with goods, see `trainings` and `workshops` in data/games/lostevo/farm.lua
local STATS = { "hp", "sp", "atk", "def", "spd", "loyalty" }
local function training(a9, at, id, kinds)
  local kind, max = a9:s16(at + 12), a9:s16(at + 20)
  local bad, usual = a9:u8(at + 24), a9:u8(at + 25)
  local what = (kinds or STATS)[kind]
  local e = { what = what, race = not what and kind - 7 or nil, max = max > 0 and max or 9999 }
  if max < 0 and kinds then e.max = kinds.most[what] end
  e.what = e.what or "exp"
  e.weights, e.values = { 0, bad, usual, 100 - bad - usual }, { 0, 0, a9:s16(at + 16), a9:s16(at + 18) }
  e.value, e.chance = e.values[3], 100 - bad
  -- icon: what it is used with; show: the picture that plays at the Digimon and its sound
  local show = { picture = a9:s16(at + 28), sound = a9:s16(at + 32), at = 0 }
  return { id = id, icon = a9:s16(at + 8), effect = e, show = show }
end

-- needs: three qualities, the best first, each with two things asked for: { what, how much }
local NEEDS = { "hp", "sp", "atk", "def", "spd", "loyalty", "level", "luck" }
local function workshop(a9, at)
  local w =
    { chance = a9:s8(at + 20), stat = NEEDS[a9:s8(at + 21)], max = a9:s16(at + 28), needs = {}, gain = {}, makes = {} }
  for q = 1, 3 do
    local k = q - 1
    w.gain[q], w.needs[q], w.makes[q] = a9:s16(at + 22 + 2 * k), {}, {}
    w.needs[q][1] = { NEEDS[a9:s8(at + 30 + k)], a9:s16(at + 36 + 2 * k) }
    w.needs[q][2] = { NEEDS[a9:s8(at + 33 + k)], a9:s16(at + 42 + 2 * k) }
    for race = 0, 8 do
      w.makes[q][race] = a9:s16(at + 48 + 18 * k + 2 * race)
    end
  end
  return w
end

local function jobs(a9, cfg, farm)
  local t, w, e = cfg.trainings, cfg.workshops, cfg.expedition
  for id = 0, t.count - 1 do
    farm.trainings[id] = training(a9, t.address + 40 * id, id, cfg.kinds)
  end
  if not w.stages then -- src/rom/sxfarm.lua
    farm.workshops = {}
    return
  end
  farm.workshops = { stages = {}, levels = {} }
  for i = 0, w.count - 1 do
    farm.workshops[i] = workshop(a9, w.address + 104 * i)
  end
  for i = 0, 6 do
    farm.workshops.stages[i] = a9:s8(w.stages + i)
  end
  for i = 0, 10 do
    farm.workshops.levels[i] = a9:s8(w.levels + i)
  end
  farm.finds = {}
  for i = 0, e.count - 1 do
    local at, row = e.address + 28 * i, { exp = 0 }
    for s = 1, e.stages do
      row[s] = a9:u32(at + 4 * (s - 1))
    end
    row.exp = a9:u32(at + 24)
    farm.finds[i] = row
  end
end

-- a9: the program, code: its overlay 0 from address base on, cfg: game.farm, name(i) -> text, id; items: content.items;
-- spriteOf(i): what the character i looks like
function M.load(a9, code, base, cfg, name, items, spriteOf)
  local first = cfg.goods.first
  local farm = {
    types = {},
    maps = {},
    music = {},
    goods = {},
    trainings = {},
    needs = {}, -- they need no food
    foodless = true,
    asItems = first + cfg.goods.count - 1,
  }
  if cfg.trainings then jobs(a9, cfg, farm) end
  for i = 0, cfg.turns and cfg.turns.most or -1 do
    local at, step = cfg.turns.address + i, cfg.turns.most + 1
    farm.turns = farm.turns or {}
    farm.turns[i] = { goods = a9:u8(at), bond = a9:u8(at + step), find = a9:u8(at + 2 * step) }
  end
  local places = { digimon = {}, goods = {} }
  local function spot(i)
    local at = cfg.spots.address - base + 4 * i
    return { code:s16(at), code:s16(at + 2) }
  end
  for i = 1, cfg.spots.digimon do
    places.digimon[i] = spot(i - 1)
  end
  for i = 1, cfg.spots.goods do
    places.goods[i] = spot(cfg.spots.firstGood + cfg.spots.goods - i)
  end

  local function boards(c, size, put)
    for b = 0, cfg.boards - 1 do
      local at = c.list - base + size * b
      for l = 0, cfg.levels - 1 do
        local n = cfg.levels * b + l
        local o = { id = n, board = b, level = l + 1, exp = {}, price = code:u32(c.prices - base + 4 * n) }
        for r = 0, 8 do
          o.exp[r] = code:s16(c.exp - base + 18 * n + 2 * r)
        end
        put(o, at)
      end
    end
  end
  boards(cfg.terrain, 6, function(o, at)
    o.digimon, o.goods, o.picture = { cfg.spots.digimon }, { cfg.spots.goods }, { code:s16(at) }
    farm.types[o.id] = Words.put(o, "name", name(code:s16(at + 4)))
    farm.maps[o.picture[1]] = places
  end)
  boards(cfg.music, 8, function(o, at)
    o.tune = code:s16(at)
    farm.music[o.id] = Words.put(o, "name", name(code:s16(at + 4)))
  end)

  for k = 0, cfg.goods.count - 1 do
    local at, item = cfg.goods.address + (cfg.goods.size or 22) * k, items[first + k]
    local use, n = a9:s16(at), a9:s16(at + 2)
    local t = use == 0 and farm.trainings[n]
    if t then
      Lang.follow(t, "name", item, "name")
      -- The program gives twice the EXP of "machine" goods to water Digimon and the other way round; its texts and the
      -- same goods left alone say what is meant: `race`, and `asked` is what it does (src/fixes.lua "training").
      if t.effect.race then
        t.effect.race, t.effect.asked = deed(a9, at, cfg.kinds).race, t.effect.race
      end
    end
    farm.goods[item.id] = {
      workshop = use == 1 and farm.workshops and n or nil,
      id = item.id,
      levels = {
        {
          effect = deed(a9, at, cfg.kinds),
          training = t and n or nil,
          price = item.price or 0,
          sell = item.sell or 0,
          sprites = { spriteOf(a9:s16(at + 16)) },
        },
      },
    }
    Lang.follow(farm.goods[item.id], "name", item, "name")
  end
  return farm
end

return M
