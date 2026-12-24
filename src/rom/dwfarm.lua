-- The farm islands of Digimon World Dawn and Dusk. content.farm has the form of src/rom/farm.lua where both are alike:
-- { types[t] = terrain board { id, name, digimon = { most }, goods = { places }, exp = { [race] = EXP a day }, picture
-- = { number }, price },
--   maps[picture] = { digimon = { { x, y }, ... }, goods = { { x, y }, ... } },
--   music[n] = { id, name, rate = { [race] = what it adds to the growth in percent }, price, tune },
--   goods[kind] = { id, name, size = memory it takes, levels = { { effect = DEED, training = number or nil, price,
--     sell, sprites } } },
--   trainings[i] = { id, name, icon = number of its menu sprite, effect = DEED,
--     show = { picture = menu sprite, sound, at = 0 the feet, 1 the middle or 2 the head of the Digimon } },
--   needs = { [stage] = food a day }, asItems = last number of goods that things to carry are numbered on from,
--   prices = { island = { by number of islands }, digimon = { ... }, memory = { ... } } }
-- DEED = { what, race, element, value = that of a success, values = { bad, nothing, success, great success }, weights =
-- percent for
--   each, max, chance = percent that it is tried at all }; what as in src/rom/farm.lua, or "money", "event", "anger".
local Bytes = require("src.rom.bytes")
local Words = require("src.rom.words")
local M = {}

local OWN = { "hp", "sp", "atk", "def", "spirit", "aptitude", "spd", "loyalty" } -- 0x101 and on (0x02287C10)

function M.deed(kind)
  local class, n = math.floor(kind / 256), kind % 256
  if class == 1 and OWN[n] then return { what = OWN[n] } end
  if class == 2 then return { what = "resist", element = n == 0x11 and "all" or n - 8 } end
  if class == 3 then return { what = "exp", race = n == 0x1A and "all" or n - 0x12 } end
  if kind == 0x41B then return { what = "food" } end
  if kind == 0x51C then return { what = "money" } end
  if kind == 0x51F then return { what = "anger" } end
  return { what = "event", kind = kind }
end

local function deed(r, at, chance)
  local d = M.deed(r:u16(at))
  d.values = { r:s16(at + 2), r:s16(at + 4), r:s16(at + 6), r:s16(at + 8) }
  d.max, d.value = r:s16(at + 10), d.values[3]
  d.chance, d.weights = r:s16(chance), { r:u8(chance + 2), r:u8(chance + 3), r:u8(chance + 4), r:u8(chance + 5) }
  return d
end

-- r: the ROM; a9(address) -> offset in it; overlay(id) -> code, address; name(table, i); itemName(id)
function M.load(r, a9, overlay, cfg, name, itemName)
  local farm = {
    types = {},
    maps = {},
    music = {},
    goods = {},
    trainings = {},
    needs = {},
    prices = {},
    asItems = cfg.events.goods.bond - 1,
  }
  local code, base = overlay(cfg.shop.overlay)
  code = Bytes.new(code)
  local function price(at) return code:u32(at - base) end

  for t = 0, cfg.terrains.count - 1 do
    local p = a9(cfg.terrains.address) + 92 * t
    local places = { digimon = {}, goods = {} }
    for k = 0, 7 do
      places.digimon[k + 1] = { r:s16(p + 6 + 4 * k), r:s16(p + 8 + 4 * k) }
      if k < r:s16(p + 0x26) then places.goods[k + 1] = { r:s16(p + 0x28 + 4 * k), r:s16(p + 0x2A + 4 * k) } end
    end
    local b = { id = t, digimon = { r:s16(p + 4) }, goods = { r:s16(p + 0x26) }, exp = {}, picture = { r:s16(p + 2) } }
    Words.put(b, "name", name(cfg.boards.names, t), "board/" .. t .. "/name")
    for i = 0, 7 do
      b.exp[i] = r:s16(p + 0x4C + 2 * i)
    end
    farm.types[t], farm.maps[b.picture[1]] = b, places
  end
  for n = 0, cfg.music.count - 1 do
    local b = Words.put(
      { id = n, rate = {} },
      "name",
      name(cfg.boards.names, cfg.boards.music + n),
      "board/" .. cfg.boards.music + n .. "/name"
    )
    for i = 0, 7 do
      b.rate[i] = r:s8(a9(cfg.music.address) + 8 * n + i)
    end
    if cfg.music.tunes then b.tune = r:u8(a9(cfg.music.tunes) + n) end
    farm.music[n] = b
  end
  for _, l in ipairs({ { cfg.shop.music, farm.music }, { cfg.shop.terrain, farm.types } }) do
    for i = 0, l[1][2] - 1 do
      local id = price(l[1][1] + 4 * i)
      if l[2][id] then l[2][id].price = price(l[1][3] + 4 * id) end
    end
  end

  for k = 0, cfg.goods.count - 1 do
    local p = a9(cfg.goods.address) + 48 * k
    local training = r:s16(p + 4)
    local a, b = r:s16(p + 0x18), r:s16(p + 0x1A)
    farm.goods[k] = {
      id = k,
      size = r:s8(p + 2),
      levels = {
        {
          effect = deed(r, p + 6, p + 0x12),
          training = training < cfg.trainings.count and training or nil,
          price = r:u32(p + 0x1C),
          sell = r:u32(p + 0x20),
          sprites = { a >= 0 and a or nil, b >= 0 and b or nil },
        },
      },
    }
    Words.put(farm.goods[k], "name", itemName(k), "item/" .. k .. "/name")
  end
  for i = 0, cfg.trainings.count - 1 do
    local p = a9(cfg.trainings.address) + 28 * i
    farm.trainings[i] = Words.put({
      id = i,
      icon = r:s16(p + 2),
      effect = deed(r, p + 4, p + 0x10),
      show = { picture = r:s16(p + 0x16), sound = r:s16(p + 0x18), at = r:u8(p + 0x1A) },
    }, "name", name(cfg.trainings.names, i), "training/" .. i .. "/name")
  end

  local w = a9(cfg.needs)
  for stage = 0, 5 do
    farm.needs[stage] = r:u8(w + r:u8(w + 5 + stage))
  end
  local function prices(at, n)
    local out = {}
    for i = 1, n do
      out[i] = price(at + 4 * i - 4)
    end
    return out
  end
  farm.prices = {
    island = prices(cfg.shop.island, cfg.max),
    digimon = prices(cfg.shop.dpu, 4),
    memory = prices(cfg.shop.memory, 3),
  }
  if cfg.chat then
    local own, at = overlay(cfg.chat.overlay)
    farm.chat = require("src.rom.farm").chat(Bytes.new(own), at, cfg.chat)
  end
  return farm
end

return M
