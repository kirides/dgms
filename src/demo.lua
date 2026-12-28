-- Placeholder content for running without a ROM (development and tests only).
-- Same shape as what a ROM reader returns; no game data is included.
local M = {}

-- Two copies of data/areas/demo.lua, joined by an exit, with the interface of src/rom/maps.lua.
function M.maps()
  local A = require("data.areas.demo")
  local T, rows, cols = A.tile, #A.map, #A.map[1]
  local function kind(tx, ty)
    local r = A.map[ty + 1]
    return A.legend[r:sub(tx + 1, tx + 1)] or A.legend["#"]
  end
  local function blocked(x, y)
    x, y = math.floor(x / T), math.floor(y / T)
    if x < 0 or y < 0 or x >= cols or y >= rows then return true end
    return kind(x, y).solid or false
  end
  local function picture()
    local out = {}
    for y = 0, rows * T - 1 do
      for x = 0, cols * T - 1 do
        local k = kind(math.floor(x / T), math.floor(y / T)).kind
        local c = A.colors[k]
        local shade = ((x * 7 + y * 13) % 16 < 2) and 0.85 or 1
        if k == "tall" and (x + 2 * (y % 8)) % 8 == 0 then shade = 0.7 end
        if k == "tree" and (x % T - 8) ^ 2 + (y % T - 7) ^ 2 < 30 then shade = 1.35 end
        out[#out + 1] = string.char(
          math.floor(c[1] * shade * 255),
          math.floor(c[2] * shade * 255),
          math.floor(c[3] * shade * 255),
          255
        )
      end
    end
    return { name = "a", w = cols * T, h = rows * T, rgba = table.concat(out) }
  end
  local e, c = A.exit, T / 8
  local rect =
    { x1 = (e[1] - 1) * c, y1 = (e[2] - 1) * c, x2 = e[3] * c - 1, y2 = e[4] * c - 1, dirs = { down = true } }
  local maps = { count = 2, start = { map = 0, trigger = 0 } }
  local function hex(c, k)
    return ("%02x%02x%02x"):format(math.floor(c[1] * k * 255), math.floor(c[2] * k * 255), math.floor(c[3] * k * 255))
  end
  local lake = { colours = { hex(A.colors.water, 1), hex(A.colors.water, 0.85) }, high = 0 }
  maps.water = { [0] = lake, lake } -- see src/ui/water.lua
  function maps.info(i)
    if i > 1 then return nil end
    return {
      index = i,
      name = A.name .. " " .. (i + 1),
      triggers = { [0] = rect },
      exits = { [0] = { map = 1 - i, trigger = 0 } },
    }
  end
  function maps.arrival() return rect.x2 * 8, rect.y2 * 8 end
  function maps.groups() return { [0] = 0 } end
  function maps.load(i)
    return {
      info = maps.info(i),
      layers = { picture() },
      w = cols * T,
      h = rows * T,
      blocked = blocked,
      zone = function(x, y)
        return not blocked(x, y) and kind(math.floor(x / T), math.floor(y / T)).encounter and 0 or nil
      end,
    }
  end
  function maps.picture() return { layers = { picture() }, w = cols * T, h = rows * T } end
  -- A guide to talk to on the first map; the requests are those of src/rom/mapscript.lua. Nil for all other scripts,
  -- like the talk on the farm: the demo has none.
  function maps.script(i, state, host)
    if i ~= 0 and i ~= 1 then return nil end
    local ask = coroutine.yield
    local function talk()
      ask({ type = "say", name = "Guide", text = "Welcome to the demo field.\nI can show you a few things." })
      local pick = ask({
        type = "choice",
        options = {
          "A battle",
          "A rest",
          "A long list",
          "Your shop",
          "Farm service",
          "Farm goods",
          "The farm",
          "The travel gate",
          "Nothing",
        },
      })
      if pick == 0 then
        local r = ask({ type = "battle", members = { 3, 4 }, places = { 2, 4 } })
        ask({ type = "say", name = "Guide", text = r == "win" and "Well fought!" or "Better luck next time." })
      elseif pick == 1 then
        host:heal()
        ask({ type = "say", text = "The party feels fresh again." })
      elseif pick == 2 then
        local list = {}
        for n = 1, 14 do
          list[n] = "Choice number " .. n
        end
        ask({ type = "choice", options = list })
      elseif pick == 6 then
        ask({ type = "mode", farm = true })
      elseif pick == 7 then
        local areas = {
          { k = 0, name = "Meadow" },
          { k = 1, name = "Sandy Slope" },
          { k = 2, name = "A Place with a Rather Long Name", new = true },
        }
        local to = ask({ type = "choice", options = { "Meadow", "Sandy Slope", "Far", "Back" }, areas = areas })
        ask({
          type = "say",
          name = "Guide",
          text = areas[to + 1] and "The gate to " .. areas[to + 1].name .. " is only a picture." or "Another time.",
        })
      elseif pick <= 5 then
        ask({ type = "mode", mode = 0x13, sub = 2, shop = pick == 3 and 0 or pick })
        ask({ type = "say", name = "Guide", text = "Come again!" })
      end
    end
    local co = coroutine.create(function()
      host:zone(0, 0)
      if i == 0 then host:place(10, { sprite = 1, x = rect.x2 * 8, y = rect.y2 * 8 - 48, dir = 7 }) end
      while true do
        local event = ask({ type = "idle" })
        if event == 0 then
          ask({ type = "map", map = 1 - i, trigger = 0 })
        elseif event == 110 then
          talk()
        end
      end
    end)
    return {
      TALK = 100,
      resume = function(_, answer)
        local ok, request = coroutine.resume(co, answer)
        return ok and request or error(request, 0)
      end,
      follow = function() end, -- no scene goes on from one map to the next
      directs = function() return false end,
    }
  end
  return maps
end

local COUNT = 12 -- species
local COLORS = {
  { 0.95, 0.55, 0.2 },
  { 0.3, 0.6, 0.95 },
  { 0.95, 0.85, 0.3 },
  { 0.5, 0.85, 0.4 },
  { 0.8, 0.4, 0.9 },
  { 0.9, 0.3, 0.35 },
  { 0.4, 0.9, 0.85 },
  { 0.7, 0.7, 0.7 },
  { 0.95, 0.6, 0.75 },
  { 0.55, 0.4, 0.25 },
  { 0.3, 0.35, 0.8 },
  { 0.85, 0.9, 0.5 },
}

local function speciesList()
  local species = {}
  for i = 0, COUNT - 1 do
    species[i] = {
      walker = 100 + i,
      base = {
        level = 5,
        statType = 0,
        aptitude = 20,
        trait = i % 6,
        skills = { { id = 0, level = 1 }, { id = i % 3 + 1, level = 1 }, { id = 4, level = 1 } },
      },
      id = i,
      name = "Placeholder " .. string.char(65 + i),
      color = COLORS[i + 1],
      evolutions = (i < 6) and {
        {
          target = i + 6,
          level = 5 + i,
          needs = { { type = i == 0 and 17 or 2, value = 5 }, { type = 21, value = 1 } },
        },
        { target = (i + 1) % 6 + 6, level = 9, needs = { { type = 3, value = 40 } } },
        { target = (i + 2) % 6 + 6, level = 12, needs = { { type = 4, value = 60 } } },
      } or i < 9 and {
        { target = i + 3, level = 20, needs = {} },
        { target = (i + 1) % 3 + 9, level = 25, needs = { { type = 3, value = 90 } } },
      } or {},
      dex = "Demo species. Load your own ROM to see the real Digimon, names and dex text.",
    }
  end
  return species
end

-- Invented skills that cover the cases the battle screen has to handle
local function skillList()
  return {
    [0] = {
      id = 0,
      name = "Bump",
      sp = 0,
      element = 0,
      kind = 0,
      effects = { { type = 1, value = 4 } },
      hits = 1,
      targets = 4,
      acc = 95,
      crit = 5,
    },
    {
      id = 1,
      name = "Wide Splash",
      sp = 6,
      element = 6,
      kind = 0,
      effects = { { type = 1, value = 14 } },
      hits = 1,
      targets = 14,
      acc = 90,
      crit = 3,
    },
    {
      id = 2,
      name = "Double Poke",
      sp = 4,
      element = 7,
      kind = 0,
      effects = { { type = 1, value = 6 } },
      hits = 2,
      targets = 4,
      acc = 90,
      crit = 10,
    },
    {
      id = 3,
      name = "Mend",
      sp = 5,
      element = 2,
      kind = 2,
      own = true,
      effects = { { type = 16, percent = true, value = 40 } },
      hits = 1,
      targets = 4,
      acc = 100,
      crit = 0,
    },
    {
      id = 4,
      name = "Big Finish",
      sp = 40,
      element = 4,
      kind = 0,
      all = true,
      effects = { { type = 1, value = 60 } },
      hits = 1,
      targets = 31,
      acc = 80,
      crit = 3,
    },
  }
end

-- Invented things, one for each case the screens have to handle; the form is that of src/rom/items.lua
local function gear(id, name, category, price, bonus, more)
  local it = {
    id = id,
    name = name,
    category = category,
    price = price,
    sell = math.floor(price / 2),
    level = 1,
    tier = 0,
    bonus = bonus,
    resist = {},
    statusResist = {},
    set = {},
  }
  for k, v in pairs(more or {}) do
    it[k] = v
  end
  return it
end
local function use(id, name, price, effect, value, targets)
  return {
    id = id,
    name = name,
    category = "use",
    price = price,
    sell = math.floor(price / 2),
    effect = effect,
    value = value,
    percent = true,
    targets = targets,
    battle = true,
  }
end

local function addItems(content)
  content.items = {
    [0] = use(0, "Snack", 20, "hp", 30, 4),
    use(1, "Picnic", 80, "hp", 50, 31),
    use(2, "Soda", 60, "sp", 30, 4),
    use(3, "Smelling Salts", 120, "revive", 50, 4),
    use(4, "Odd Pebble", 5, nil, 0, 4),
    gear(5, "Stick", "weapon", 90, { atk = 4 }),
    gear(
      6,
      "Fancy Stick",
      "weapon",
      400,
      { atk = 9, crit = 3 },
      { skill = 2, resist = { [4] = 50, [6] = -20 }, set = { atk = 3 } }
    ),
    gear(7, "Cardboard Box", "armor", 70, { def = 5, spd = -1 }, { statusResist = { [0] = 200 } }),
    gear(8, "Heavy Box", "armor", 900, { def = 20 }, { level = 12 }),
    gear(9, "Paper Ring", "ring", 50, { eva = 2, money = 10 }),
    { id = 10, name = "Demo Pass", category = "key" },
  }
  function content.itemName(id) return content.items[id] and content.items[id].name or "item " .. id end
  content.shops = {
    [0] = { type = "items", name = "Demo shop", items = { 0, 1, 2, 3, 5, 6, 7, 8, 9 } },
    [4] = { type = "farm", name = "Demo farm service" },
    [5] = { type = "goods", name = "Demo farm goods" },
  }
  content.sets = { { weapon = 6, armor = 7, ring = 9 } }
end

-- Icons drawn here: one shape for each kind of item, in a colour of its own
local SHAPES = {
  use = { "..aaaa..", "..abba..", ".abbbba.", "abwbbbba", "abwbbbba", "abbbbbba", ".abbbba.", "..aaaa.." },
  weapon = { "......aa", ".....awa", "....awa.", "...awa..", "a.awa...", ".aba....", ".bba....", "b..a...." },
  armor = { "aa....aa", "abaaaaba", "abwbbbba", ".abwbba.", ".abbbba.", ".abbbba.", ".abbbba.", ".aaaaaa." },
  ring = { "..wbb...", "...b....", "..aaaa..", ".a....a.", ".a....a.", ".a....a.", ".a....a.", "..aaaa.." },
  key = { ".aaa....", "a.wba...", "a.w.aaaa", "a.wbabab", ".aaa.a.a", "........", "........", "........" },
}

local function shape(name, n)
  local out, r, g, b = {}, 90 + n * 67 % 160, 90 + n * 101 % 160, 90 + n * 43 % 160
  local colors = {
    ["."] = "\0\0\0\0",
    w = "\255\255\255\255",
    a = string.char(r / 2, g / 2, b / 2, 255),
    b = string.char(r, g, b, 255),
  }
  for y = 0, 15 do
    for x = 0, 15 do
      local k = math.floor(x / 2) + 1
      out[#out + 1] = colors[SHAPES[name][math.floor(y / 2) + 1]:sub(k, k)]
    end
  end
  return { w = 16, h = 16, rgba = table.concat(out) }
end

local function addIcons(content)
  local icons = {}
  function content.itemIcon(id)
    local it = content.items[id]
    icons[id] = icons[id] or it and shape(it.category, id + 1)
    return icons[id]
  end
  function content.goodIcon(kind)
    icons["good" .. kind] = icons["good" .. kind] or shape("armor", kind + 20)
    return icons["good" .. kind]
  end
end

-- What digivolving does to the values, and the traits
local function addRules(content)
  local function percent(n) return { [0] = { atk = n, def = n, spirit = n, spd = n, hp = n, sp = n, aptitude = 20 } } end
  content.evolve = { up = percent(115), down = percent(80), scan = percent(40), aptitude = {} }
  for i = 0, 4 do
    content.evolve.aptitude[i] = { [0] = 8, 5, 3, 2, 0 }
  end
  content.traits = {}
  for i = 0, 5 do
    content.traits[i] = {
      id = i,
      name = "Trait " .. i + 1,
      text = "Invented for the demo: a little more of something.",
      bonus = { atk = i },
      resist = {},
      statusResist = {},
      immune = {},
      reduce = {},
    }
  end
end

local function effect(what, value, chance, race)
  return { what = what, value = value, chance = chance or 100, max = 999, race = race }
end

local function levels(e, training)
  local out = {}
  for l = 1, 3 do
    out[l] = {
      days = l < 3 and 2 * l or nil,
      training = training,
      effect = effect(e[1], e[2] * l, e[3], e[4]),
      price = 60 * l,
      sell = 30 * l,
      sprites = {},
      text = "Invented for the demo.",
    }
  end
  return out
end

local function addFarm(content, game)
  local rate, spots = { [0] = 100, 120, 80, 100, 100, 90, 100, 110 }, { digimon = {}, goods = {} }
  for i = 0, 7 do
    spots.digimon[i + 1], spots.goods[i + 1] =
      { 200 + 50 * (i % 4), 200 + 60 * math.floor(i / 4) }, { 220 + 50 * (i % 4), 230 + 60 * math.floor(i / 4) }
  end
  content.farm = {
    foodByStage = { [0] = 5, 10, 20, 30, 50, 30 },
    packs = { [9] = { kg = 10, price = 40 } },
    offers = {},
    pools = { [0] = { 0, 1, 2 }, {}, {}, {}, {}, {} },
    maps = { [0] = spots },
    goods = {
      [0] = { id = 0, name = "Sandbag", levels = levels({ "atk", 1, 70 }, 0) },
      { id = 1, name = "Flower Bed", levels = levels({ "stress", -2 }) },
      { id = 2, name = "Vegetable Patch", levels = levels({ "food", 15 }, 1) },
    },
    trainings = {
      [0] = { id = 0, name = "Punching", text = "Hit the bag.", stress = 20, effect = effect("atk", 2, 80) },
      { id = 1, name = "Digging", text = "Dig up a row.", stress = 35, effect = effect("exp", 30, 100, "all") },
    },
    types = {
      [0] = {
        id = 0,
        name = "Demo Farm",
        rate = rate,
        race = "all",
        digimon = { 3, 6 },
        goods = { 2, 4 },
        exp = { 2, 5 },
        food = { 20, 60 },
        picture = { 0, 0 },
        price = 500,
        renovate = { size = { [2] = 150 }, exp = { [2] = 200 }, food = { [2] = 90 } },
      },
      {
        id = 1,
        name = "Quiet Farm",
        rate = rate,
        race = 1,
        digimon = { 2 },
        goods = { 1 },
        exp = { 10 },
        food = { 0 },
        picture = { 0 },
        price = 300,
        renovate = { size = {}, exp = {}, food = {} },
      },
    },
  }
  for rank = 0, 5 do
    content.farm.offers[rank] = { 9, 1 }
  end
  -- What the Digimon do of their own accord counts as goods, too: three kinds of finds from `find` on (src/farm.lua,
  -- F.turn)
  local events = game.farm and game.farm.events
  for name, kind in pairs(events and events.goods or {}) do
    for k = kind, kind + (name == "find" and 2 or 0) do
      content.farm.goods[k] = content.farm.goods[k] or { id = k, name = "Pastime", levels = levels({ "stress", -1 }) }
    end
  end
end

local function addQuests(content, game)
  content.quests = {}
  for id = 0, game.quests and game.quests.count - 1 or -1 do
    content.quests[id] = {
      id = id,
      title = "Favour " .. id + 1,
      conditions = "Someone on the farm is in the mood for it.",
      text = "Invented for the demo. A Digimon has lost its hat and would like you to look for it in the forest.",
      ready = 0x100,
      needs = {
        rank = math.floor(id / 12),
        points = 0,
        level = 0,
        most = 0,
        seen = 0,
        done = 0,
        hours = 0,
        personalities = 255,
        flags = {},
      },
      reward = { points = 100 + 10 * id, money = 0, friendship = 50 },
    }
  end
end

-- The Digimon in the field: a small ball for each species, without eyes when it looks away
local function addWalkers(content, species)
  local balls = {}
  function content.walker(id)
    if balls[id] then return balls[id] end
    local c, out, anims = species[id].color, {}, {}
    for frame = 0, 1 do
      for y = 0, 31 do
        for x = 0, 31 do
          local d = ((x - 15.5) / 11) ^ 2 + ((y - 20) / 10) ^ 2
          local eye = frame == 0 and math.abs(y - 17) < 3 and (math.abs(x - 11) < 2 or math.abs(x - 20) < 2)
          local k = (1.15 - 0.35 * d) * 255
          out[#out + 1] = d > 1 and string.char(0, 0, 0, 0)
            or eye and string.char(30, 30, 40, 255)
            or string.char(math.min(255, c[1] * k), math.min(255, c[2] * k), math.min(255, c[3] * k), 255)
        end
      end
    end
    for i = 0, 15 do
      local dir, list = i % 8, {}
      for n = 0, i > 7 and 1 or 0 do
        list[n + 1] = {
          ax = 16,
          ay = 30 + 2 * n,
          bw = 22,
          bh = 20,
          flip = false,
          frame = (dir < 2 or dir == 4) and 1 or 0,
          ticks = 6,
        }
      end
      anims[i] = list
    end
    balls[id] = { w = 32, h = 32, count = 2, rgba = table.concat(out), anims = anims }
    return balls[id]
  end
end

-- Two standing figures, the boy and the girl, in the form of src/rom/fieldsprites.lua
local function addFigures(content, species)
  local figures = {}
  function content.fieldSprite(id)
    if species[id - 100] then return content.walker(id - 100) end
    if id ~= 0 and id ~= 1 then return nil end
    if not figures[id] then
      local out = {}
      for y = 0, 31 do
        for x = 0, 15 do
          local head, body = (x - 7.5) ^ 2 + (y - 8) ^ 2 < 36, y > 13 and math.abs(x - 7.5) < 3 + (y - 13) / 5
          local eye = y > 6 and y < 10 and (x == 5 or x == 10)
          out[#out + 1] = eye and string.char(30, 30, 40, 255)
            or head and string.char(240, 200, 165, 255)
            or body and (id == 1 and string.char(150, 70, 160, 255) or string.char(60, 110, 200, 255))
            or string.char(0, 0, 0, 0)
        end
      end
      figures[id] = {
        w = 16,
        h = 32,
        count = 1,
        rgba = table.concat(out),
        anims = { [0] = { { ax = 8, ay = 31, bw = 12, bh = 8, flip = false, frame = 0, ticks = 1 } } },
      }
    end
    return figures[id]
  end
end

-- The Digimon in battle: a larger ball
local function addSprites(content, species)
  local cache = {}
  function content.sprite(id)
    if cache[id] then return cache[id] end
    local c = species[id].color
    local w, h, px = 40, 40, {}
    for y = 0, h - 1 do
      for x = 0, w - 1 do
        local dx, dy = (x - 19.5) / 18, (y - 22) / 16
        local inside = dx * dx + dy * dy <= 1
        if inside then
          local eye = (math.abs(x - 13) < 2 or math.abs(x - 26) < 2) and math.abs(y - 18) < 3
          local shade = 0.75 + 0.25 * (1 - dy)
          px[y * w + x + 1] = eye and { 0.1, 0.1, 0.15 } or { c[1] * shade, c[2] * shade, c[3] * shade }
        end
      end
    end
    cache[id] = { w = w, h = h, px = px }
    return cache[id]
  end
end

function M.load(game)
  require("src.lang").begin(game)
  -- A copy of the game with stages for the demo's twelve species: 0 to 5 can become 6 to 11.
  local quests = {}
  for k, v in pairs(game.quests or {}) do
    quests[k] = v
  end
  quests.stages = { { 6, 1 }, { 12, 2 } }
  game = setmetatable({ quests = game.quests and quests }, { __index = game })
  local species = speciesList()
  local content = {
    game = game,
    count = COUNT,
    species = species,
    demo = true,
    groups = {
      [0] = {
        step = { 200, 500 },
        slots = {
          { rate = 400, species = 3 },
          { rate = 300, species = 4 },
          { rate = 200, species = 5 },
          { rate = 100, species = 9 },
        },
      },
    },
    maps = M.maps(),
    skills = skillList(),
  }
  addItems(content)
  addIcons(content)
  addRules(content)
  addFarm(content, game)
  addQuests(content, game)
  addWalkers(content, species)
  addFigures(content, species)
  addSprites(content, species)
  return content
end

return M
