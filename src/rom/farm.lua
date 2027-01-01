-- The farm tables of Digimon World DS: content.farm =
-- { types[t] = { id, name, rate = { [race] = growth in percent }, digimon = { places by level }, goods = { places by
-- level },
--     race = whose EXP it gives every day or "all", exp = { EXP by level }, food = { kg by level }, picture = { number
--       of its map by level },
--     good, bad = races it suits or nil, ground = its bit in the conditions of favours, price,
--     renovate = { size = { price by level }, exp, food } },     a missing level does not exist
--   goods[kind] = { id, name, text, category, levels = { { days = until the next level or nil, training = id or nil,
--     effect = EFFECT,
--     price, sell, text, sprites = { field sprites },
--     said = { after a Digimon used it with success, without } or nil }, 2, 3 } },
--   trainings[i] = { id, name, text, stress = what it costs, effect = EFFECT,
--     show = { picture = menu sprite, sound, at = 0 the feet, 1 the middle or 2 the head of the Digimon } or nil },
--   maps[picture] = { digimon = { { x, y } x 8 }, goods = { { x, y } x 8 }, other = { x, y } where they do what needs
--     no goods },
--   scenes = the scripts of what they do, see src/rom/farmscript.lua, or nil,
--   chat = { files = first message file, [personality] = { weights = { of 11 kinds of topics, growing, the last is the
--     sum }, lines = { [topic] = { up to 5 } },
--     gifts = { 5 items }, own = { [k] = species with the topic 0x2C + k } or nil }, trains } or nil, see src/chat.lua
--       and M.chat
--   foodByStage = { [0..5] = kg a day }, packs = { [offer] = { kg, price } }, offers = { [rank] = { type or number of a
--     pack, ... } },
--   pools = { [rank] = { kinds the goods shop can have from then on } } }
-- EFFECT = { what, value, chance = percent, max } where what is hp, sp, atk, def, spirit, spd, aptitude, stress,
-- loyalty, food, money,
--   exp or rate (with race = number or "all"), resist (with element), or "event" (with kind).
local Words = require("src.rom.words")
local M = {}
local PLAIN = {
  [1] = "hp",
  [2] = "sp",
  [12] = "atk",
  [13] = "def",
  [14] = "spirit",
  [15] = "aptitude",
  [16] = "spd",
  [17] = "stress",
  [18] = "loyalty",
  [19] = "food",
  [36] = "money",
}
local ELEMENT = { [29] = 4, [30] = 7, [31] = 5, [32] = 6, [33] = 3, [34] = 2, [35] = 1 }

function M.effect(kind, value, chance, max)
  local e = { value = value, chance = chance, max = max }
  if PLAIN[kind] then
    e.what = PLAIN[kind]
  elseif kind >= 3 and kind <= 11 then
    e.what, e.race = "exp", kind == 11 and "all" or kind - 3
  elseif kind >= 20 and kind <= 28 then
    e.what, e.race = "rate", kind == 28 and "all" or kind - 20
  elseif ELEMENT[kind] then
    e.what, e.element = "resist", ELEMENT[kind]
  else
    e.what, e.kind = "event", kind
  end
  return e
end

-- The chats, by personality: which topic comes how often, the lines of each and what is given away. ov, base: the
-- overlay and its address
function M.chat(ov, base, cfg)
  local out = { files = cfg.files, trains = cfg.trains }
  for p = 0, cfg.count - 1 do
    local at = cfg.address - base + 16 * p
    local l, w, g = ov:u32(at) - base, ov:u32(at + 4) - base, ov:u32(at + 8) - base
    local own = { lines = {}, weights = {}, gifts = {} }
    for k = 0, 10 do
      own.weights[k + 1] = ov:u16(w + 2 * k)
    end
    for k = 0, 4 do
      own.gifts[k + 1] = ov:u16(g + 2 * k)
    end
    for t = 0, cfg.topics - 1 do
      local lines = {}
      for k = 0, 4 do
        local v = ov:s16(l + 10 * t + 2 * k)
        if v < 0 then break end
        lines[k + 1] = v
      end
      own.lines[t] = lines
    end
    if cfg.own then -- species that introduce themselves in words of their own
      own.own = {}
      for k = 0, cfg.own - 1 do
        local id = ov:s16(ov:u32(at + 12) - base + 2 * k)
        if id >= 0 then own.own[k] = id end
      end
    end
    out[p] = own
  end
  return out
end

-- The lines of the chats by the numbers their texts have here: here(file, i), see Words.messages
function M.renumber(chat, here)
  for p, own in pairs(chat) do
    for _, lines in pairs(type(own) == "table" and own.lines or {}) do
      for k, i in ipairs(lines) do
        lines[k] = here(chat.files + p, i)
      end
    end
  end
end

-- r: the ROM, a9(address) -> offset in it; ov: the overlay (Bytes) and its address; names(table, i), row(i), text(file,
-- i), said(i) -> strings
function M.load(r, a9, ov, base, cfg, names, row, text, said)
  local function s16(at) return ov:s16(at) end
  local function levels(read)
    local out = {}
    for l = 1, 5 do
      local v = read(l - 1)
      if v < 0 then break end
      out[l] = v
    end
    return out
  end
  local farm =
    { types = {}, goods = {}, trainings = {}, maps = {}, foodByStage = {}, packs = {}, offers = {}, pools = {} }

  for t = 0, cfg.types.count - 1 do
    local p = cfg.types.address - base + 58 * t
    local function race(at)
      local v = s16(at)
      return v < 8 and v or nil
    end
    local who = ov:s8(p + 0x1A)
    local f = { id = t, rate = {}, race = who == 9 and "all" or who - 1, good = race(p + 0x36), bad = race(p + 0x38) }
    f.ground = who == 9 and 4 or who - 1 -- 0x0208B23C
    for i = 0, 7 do
      f.rate[i] = s16(p + 2 * i)
    end
    f.digimon = levels(function(i) return ov:s8(p + 0x10 + i) end)
    f.goods = levels(function(i) return ov:s8(p + 0x15 + i) end)
    f.exp = levels(function(i) return s16(p + 0x1C + 2 * i) end)
    f.food = levels(function(i) return s16(p + 0x26 + 2 * i) end)
    f.picture = levels(function(i) return ov:s8(p + 0x30 + i) end)
    if t < 9 then
      Words.put(f, "name", row(cfg.types.names + t))
      f.price, f.renovate = r:u32(a9(cfg.prices) + 4 * t), {}
      for kind, address in pairs(cfg.renovate) do
        local n = #(kind == "size" and f.digimon or f[kind])
        f.renovate[kind] = {}
        for l = 2, n do
          f.renovate[kind][l] = r:u32(a9(address) + 20 * t + 4 * (l - 1))
        end
      end
    end
    farm.types[t] = f
  end

  for k = 0, cfg.goods.count - 1 do
    local g = Words.put({ id = k, levels = {} }, "name", names(cfg.goods.names, k), "good/" .. k .. "/name")
    Words.put(g, "text", text(cfg.goods.text, k))
    for l = 0, 2 do
      local p = cfg.goods.address - base + 72 * k + 24 * l
      local function v(i) return s16(p + 2 * i) end
      g.category = v(8)
      g.levels[l + 1] = {
        days = v(0) > 0 and v(0) or nil,
        training = v(1) ~= cfg.goods.none and v(1) - cfg.goods.first or nil,
        effect = M.effect(v(2), v(3), v(4), v(5)),
        price = v(6),
        sell = v(7),
        said = said and {} or nil,
        sprites = { v(9) >= 0 and v(9) or nil, v(10) >= 0 and v(10) or nil },
      }
      Words.put(g.levels[l + 1], "text", text(cfg.goods.effect, 3 * k + l))
      for n = 1, said and 2 or 0 do
        Words.put(g.levels[l + 1].said, n, said(6 * k + 2 * l + n - 1), "good/" .. k .. "/said/" .. 2 * l + n - 1)
      end
    end
    farm.goods[k] = g
  end

  for i = 0, cfg.trainings.count - 1 do
    local p = cfg.trainings.address - base + 12 * i
    farm.trainings[i] =
      { id = i, stress = ov:s8(p), effect = M.effect(ov:s8(p + 2), s16(p + 4), ov:s8(p + 6), s16(p + 8)) }
    if cfg.trainings.show then
      local q = cfg.trainings.show - base + 4 * i
      farm.trainings[i].show = { picture = s16(q), sound = s16(q + 2), at = ov:s8(p + 10) }
    end
    Words.put(farm.trainings[i], "name", names(cfg.trainings.names, i), "training/" .. i .. "/name")
    Words.put(farm.trainings[i], "text", text(cfg.trainings.text, i))
  end

  for i = 0, cfg.maps.count - 1 do
    local p = cfg.maps.address - base + 72 * i
    local m = { digimon = {}, goods = {} }
    for k = 0, 7 do
      m.digimon[k + 1] = { s16(p + 4 + 4 * k), s16(p + 6 + 4 * k) }
      m.goods[k + 1] = { s16(p + 0x24 + 4 * k), s16(p + 0x26 + 4 * k) }
    end
    m.other = { s16(p + 0x44), s16(p + 0x46) }
    farm.maps[s16(p)] = m
  end

  if cfg.chat then farm.chat = M.chat(ov, base, cfg.chat) end

  local sc = cfg.scenes
  if sc then
    farm.scenes = { use = {}, walk = {}, speech = sc.speech }
    for k = 0, cfg.goods.count - 1 do
      local p = sc.use - base + 4 * k
      if s16(p) > 0 then farm.scenes.use[k] = { s16(p), s16(p + 2) + 1 } end
    end
    for t = 0, 8 do
      farm.scenes.walk[t] = {}
      for i = 0, 7 do
        local p = sc.walk - base + 36 * t + 4 * i
        if s16(p) > 0 then farm.scenes.walk[t][i + 1] = { s16(p), s16(p + 2) } end
      end
    end
  end

  for i = 0, 5 do
    farm.foodByStage[i] = s16(cfg.foodByStage - base + 2 * i)
  end
  for id, kg in pairs(cfg.packs) do
    farm.packs[id] = { kg = kg, price = r:u32(a9(cfg.prices) + 4 * id) }
  end
  for rank = 0, 5 do
    local list, pool = {}, {}
    for i = 0, 11 do
      local v = r:s8(a9(cfg.offers) + 12 * rank + i)
      if v < 0 then break end
      list[#list + 1] = v
    end
    for i = 0, cfg.pools[rank][2] - 1 do
      pool[i + 1] = r:u16(a9(cfg.pools[rank][1]) + 2 * i) / 3
    end
    farm.offers[rank], farm.pools[rank] = list, pool
  end
  return farm
end

return M
