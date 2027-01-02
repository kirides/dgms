-- Makes the records of the engine from what mods write: mod.skill{ ... } and so on, see docs/modding.md. Here is also
-- what is checked: a wrong kind of value or a name that does not exist raises an error with the entry it is in, a
-- number out of range is cut to the range and noted, a field that is not known is noted.
local Lang = require("src.lang")
local Num = require("src.num")
local Grown = require("src.grown")
local Manifest = require("src.modding.manifest")
local Numbers = require("src.modding.numbers")
local B = {}
B.__index = B

-- What authors call the values, and what the engine does
local STATS = { hp = "hp", mp = "sp", attack = "atk", defense = "def", spirit = "spirit", speed = "spd" }
local WORN = { attack = "atk", defense = "def", spirit = "spirit", speed = "spd", accuracy = "hit", evasion = "eva" }
WORN.critical, WORN.run, WORN.damage, WORN.money, WORN.exp = "crit", "run", "damage", "money", "exp"
local STATUS = { poison = 0, confusion = 1, paralysis = 3, sleep = 4, ko = "ko", stagger = 5 }
-- effects of skills: { number in src/combat.lua, what its value is }
local EFFECTS = {
  damage = { 1, "power" },
  drain_hp = { 2, "percent" },
  drain_mp = { 3, "percent" },
  attack = { 5, "change" },
  defense = { 6, "change" },
  spirit = { 7, "change" },
  speed = { 8, "change" },
  counter = { 9, "percent" },
  ko = { 0x0A, "chance" },
  confusion = { 0x0B, "chance" },
  poison = { 0x0C, "chance" },
  paralysis = { 0x0D, "chance" },
  sleep = { 0x0E, "chance" },
  resistance = { 0x0F, "change" },
  hp = { 0x10, "change" },
  mp = { 0x11, "change" },
  revive = { 0x12, "change" },
  cure_poison = { 0x13 },
  cure = { 0x14 },
}
local REACH = { [1] = 4, [2] = 6, [3] = 14, [5] = 31 } -- how many places side by side
local STAGES = { [0] = "in_training", "rookie", "champion", "ultimate", "mega", "armor" }
local STAGE = {}
for i, name in pairs(STAGES) do
  STAGE[name] = i
end

-- fields: { name = { kind, least, most } }; kinds: words, text, number, whole, flag, table, list, call, amount (a number
-- or "20%"), any. A name with "!" behind its kind has to be there.
local SHAPES = {
  status = {
    name = { "words!" },
    kind = { "text" },
    turns = { "whole", 1, 99 },
    stats = { "table" },
    resist = { "table" },
    deals = { "number", -100, 1000 },
    takes = { "number", -100, 1000 },
    stops = { "number", 0, 100 },
    message = { "words" },
    each_turn = { "table" },
    kills = { "flag" },
    wakes = { "number", 0, 100 },
    stacks = { "whole", 1, 99 },
    on_start = { "call" },
    on_turn = { "call" },
    on_hit = { "call" },
    on_end = { "call" },
  },
  skill = {
    like = { "any" },
    name = { "words" },
    text = { "words" },
    kind = { "text" },
    element = { "any" },
    power = { "whole", 1, 9999 },
    mp = { "whole", 0, 9999 },
    accuracy = { "whole", 1, 999 },
    critical = { "whole", 0, 100 },
    hits = { "whole", 1, 20 },
    turns = { "whole", 1, 99 },
    stagger = { "whole", 0, 100 },
    target = { "text" },
    reach = { "any" },
    effects = { "list" },
    gives = { "list" },
    cures = { "list" },
    look = { "any" },
    level = { "whole", 1, 99 },
    rounds = { "table" },
  },
  item = {
    like = { "any" },
    name = { "words" },
    text = { "words" },
    kind = { "text" },
    price = { "whole", 0, 999999 },
    sell = { "whole", 0, 999999 },
    effect = { "text" },
    value = { "amount" },
    reach = { "any" },
    gives = { "list" },
    cures = { "list" },
    use = { "table" },
    icon = { "any" },
    picture = { "any" },
    look = { "any" },
  },
  equipment = {
    like = { "any" },
    slot = { "text" },
    name = { "words" },
    text = { "words" },
    level = { "whole", 1, 99 },
    race = { "any" },
    price = { "whole", 0, 999999 },
    sell = { "whole", 0, 999999 },
    stats = { "table" },
    resist = { "table" },
    protects = { "table" },
    guards = { "table" },
    skill = { "any" },
    icon = { "any" },
    picture = { "any" },
  },
  trait = {
    name = { "words!" },
    text = { "words" },
    stats = { "table" },
    resist = { "table" },
    protects = { "table" },
    guards = { "table" },
    immune = { "list" },
    less_damage = { "table" },
  },
  digimon = {
    like = { "any!" },
    name = { "words!" },
    text = { "words" },
    stage = { "any" },
    race = { "any" },
    level = { "whole", 1, 99 },
    stats = { "table" },
    evasion = { "whole", 0, 999 },
    aptitude = { "whole", 1, 99 },
    resist = { "table" },
    skills = { "list" },
    traits = { "list" },
    guards = { "table" },
    wild = { "any" },
    picture = { "any" },
    walker = { "any" },
    face = { "any" },
    tint = { "table" },
    look = { "any" },
  },
  sheet = {
    file = { "text!" },
    width = { "whole", 1, 256 },
    height = { "whole", 1, 256 },
    ticks = { "any" },
    stand = { "whole", 1, 100 },
    animations = { "table" },
    feet = { "table" },
    body = { "table" },
    scale = { "whole", 1, 4 },
  },
  model = {
    file = { "text" },
    medium = { "text" },
    low = { "text" },
    lowest = { "text" },
    scale = { "number!", 0.01, 10000 },
    turn = { "number", -360, 360 },
    tilt = { "number", -90, 90 },
    animations = { "table" },
  },
  area = { file = { "text!" }, built = { "table" }, arrows = { "table" }, flat = { "table" } },
  -- resources.lua
  resources = {
    digimon = { "table" },
    people = { "table" },
    portraits = { "table" },
    items = { "table" },
    areas = { "table" },
    things = { "table" },
  },
  thing = {
    model = { "table!" },
    at = { "table" },
    turns = { "table" },
    open = { "table" },
    wait = { "table" },
    shuts = { "table" },
    bare = { "flag" },
    free = { "flag" },
    lies = { "flag" },
    glows = { "flag" },
    flow = { "number", 0.05, 60 },
    across = { "number", 0, 1 },
    up = { "any" },
  },
  looks = { walker = { "any" }, picture = { "any" }, face = { "any" }, model = { "table" } },
  icons = { icon = { "any" }, picture = { "any" } },
  wild = {
    level = { "whole", 1, 99 },
    stats = { "table" },
    evasion = { "whole", 0, 999 },
    resist = { "table" },
    skills = { "list" },
    heal = { "any" },
    exp = { "whole", 0, 999999 },
    money = { "whole", 0, 999999 },
    food = { "whole", 0, 9999 },
    drops = { "list" },
  },
}

-- The kinds of things by the names authors use, and the tables of the content they are in
B.KINDS = { digimon = "species", skill = "skills", item = "items", equipment = "items", trait = "traits" }
B.KINDS.status = "statuses"

local function copy(t)
  local out = {}
  for k, v in pairs(t) do
    out[k] = v
  end
  return out
end
B.copy = copy

function B.new(add, own)
  return setmetatable({ add = add, content = add.content, game = add.content.game, id = add.mod.id, own = own }, B)
end

function B:fail(where, text, ...) error(where .. ": " .. text:format(...), 0) end
function B:note(where, text, ...) self.add.note(where .. ": " .. text:format(...)) end

local KIND = { table = "table", list = "table", call = "function", flag = "boolean", text = "string" }

-- One value, checked
function B:value(v, kind, least, most, where)
  if kind == "words" then
    if not Manifest.isWords(v) then self:fail(where, "a text expected, or { en = ..., de = ... }") end
    return v
  elseif kind == "amount" then
    local percent = type(v) == "string" and tonumber(v:match("^%s*([%-%+]?%d+%.?%d*)%s*%%%s*$"))
    if percent then return { percent = percent } end
    if type(v) ~= "number" or v ~= v then self:fail(where, 'a number or a share as "20%%" expected') end
    return { value = v }
  elseif kind == "number" or kind == "whole" then
    if type(v) ~= "number" or v ~= v then self:fail(where, "a number expected, not %s", tostring(v)) end
    if kind == "whole" and v ~= math.floor(v) then
      self:note(where, "%s is not a whole number", tostring(v))
      v = math.floor(v)
    end
    if v < (least or -math.huge) or v > (most or math.huge) then
      self:note(where, "%s is out of range, %s to %s", tostring(v), tostring(least), tostring(most))
      v = Num.clamp(v, least or v, most or v)
    end
    return v
  elseif KIND[kind] and type(v) ~= KIND[kind] then
    self:fail(where, "a %s expected, not %s", kind == "call" and "function" or kind, tostring(v))
  end
  return v
end

-- A table of an author after its shape, a new one
function B:read(shape, t, where, partly)
  if type(t) ~= "table" then self:fail(where, "a table expected") end
  local out = {}
  for k, v in pairs(t) do
    local f = SHAPES[shape][k]
    if f then
      out[k] = self:value(v, (f[1]:gsub("!", "")), f[2], f[3], where .. "." .. k)
    elseif k ~= "id" then
      self:note(where, "%s is not known here", tostring(k))
    end
  end
  for k, f in pairs(SHAPES[shape]) do
    if not partly and f[1]:sub(-1) == "!" and out[k] == nil then self:fail(where, "%s is missing", k) end
  end
  return out
end

-- Lua gives the texts of an author in the language that is on: t[key] says so each time it is asked
local function speak(t, words)
  for k, w in pairs(words) do
    if type(w) == "string" then
      t[k], words[k] = w, nil
    end
  end
  if not next(words) then return t end
  return setmetatable(t, { __index = function(_, k) return words[k] and Manifest.words(words[k]) end })
end
B.speak = speak

-- Numbers of what an author names: a number of the game itself, "name" of this mod, "other:name" of another one, or the
-- English name in the game
function B:ref(kind, v, where)
  local key = B.KINDS[kind] or kind
  local list = self.content[key] or {}
  local n
  if type(v) == "number" then
    n = v
    if v >= Numbers.FIRST then self:fail(where, "write the name of what a mod adds, not a number") end
  elseif type(v) == "string" then
    local name = v:match("^[a-z0-9_]+$") and self.id .. ":" .. v or v
    if self.own[key .. "/" .. name] then return Numbers.of(key, name) end
    if Numbers.isName(name) then
      n = Numbers.of(key, name)
    else
      n = self:find(kind, v)
    end
  end
  if not n or list[n] == nil then
    local other = type(v) == "string" and v:match("^([a-z_]+):")
    if other and other ~= self.id then
      self:fail(where, "there is no %s %s; is %s on, and does it come before this mod?", kind, v, other)
    end
    self:fail(where, "there is no %s %s", kind, tostring(v))
  end
  return n
end

-- The first of this name, in English or in the language that is on
function B:find(kind, name)
  local best
  for id, t in pairs(self.content[B.KINDS[kind] or kind] or {}) do
    local same = type(t) == "table" and (Lang.original(t, "name") == name or t.name == name)
    if same and (kind ~= "equipment" or t.category ~= "use") and (not best or id < best) then best = id end
  end
  return best
end

-- One of a list of names of the game (elements, races): its number
function B:among(list, v, what, where)
  if type(v) == "number" and list and list[v] ~= nil then return v end
  local names = {}
  for i, name in pairs(list or {}) do
    local own = Lang.original(list, i)
    if type(v) == "string" and (own:lower() == v:lower() or name:lower() == v:lower()) then return i end
    names[#names + 1] = own
  end
  table.sort(names)
  self:fail(where, "there is no %s %s here; there are %s", what, tostring(v), table.concat(names, ", "))
end

function B:element(v, where)
  if v == 0 or type(v) == "string" and v:lower() == "none" then return 0 end
  return self:among(self.game.elements, v, "element", where)
end
function B:race(v, where) return self:among(self.game.races, v, "race", where) end

-- { [element] = n, all = n } -> by number; all stays when `all` is true, else it is spread
function B:resist(t, where, all)
  local out = {}
  for k, v in pairs(t) do
    v = self:value(v, "number", -1000, 1000, where)
    if k == "all" and all then
      out.all = v
    elseif k == "all" then
      for e in pairs(self.game.elements or {}) do
        if e > 0 then out[e] = out[e] or v end
      end
    end
  end
  for k, v in pairs(t) do
    if k ~= "all" then out[self:element(k, where)] = v end
  end
  return out
end

function B:stats(t, names, where, each)
  local out = {}
  for k, v in pairs(t) do
    if names[k] then
      out[names[k]] = each(v, where .. "." .. k)
    else
      self:note(where, "%s is not known here", tostring(k))
    end
  end
  return out
end

-- { [effect of a mod] = percent it is less likely }, true: never
function B:guards(t, where)
  local out = {}
  for name, v in pairs(t or {}) do
    if v == true then v = 100 end
    out[self:ref("status", name, where)] = self:value(v, "number", -100, 100, where)
  end
  return out
end

-- { poison = percent, ... } -> { [status] = out of 1000 }
function B:protects(t, where)
  local out = {}
  for name, v in pairs(t) do
    local s = STATUS[name]
    if s == nil then
      self:fail(where, "there is no %s; there are poison, confusion, paralysis, sleep, ko", tostring(name))
    end
    out[s] = 10 * self:value(v, "number", -100, 100, where)
  end
  return out
end

function B:gives(t, where)
  local out = {}
  for i, g in ipairs(t) do
    if type(g) ~= "table" then g = { g } end
    local one = {
      def = nil,
      chance = self:value(g.chance or 100, "number", 0, 100, where),
      turns = g.turns and self:value(g.turns, "whole", 1, 99, where),
      itself = g.to_self == true,
    }
    one.def = self.content.statuses[self:ref("status", g[1] or g.status, where)]
    out[i] = one
  end
  return out
end

function B:refs(kind, t, where)
  local out = {}
  for i, v in ipairs(t) do
    out[i] = self:ref(kind, v, where)
  end
  return out
end

-- status ---------------------------------------------------------------------------------------------------------------

function B:status(number, def, where, guard)
  local d = self:read("status", def, where)
  local kind = d.kind or "status"
  if kind ~= "status" and kind ~= "buff" and kind ~= "debuff" then
    self:fail(where, "kind is status, buff or debuff, not %s", kind)
  end
  local function amount(v, at)
    local a = self:value(v, "amount", nil, nil, at)
    return { add = a.value, percent = a.percent }
  end
  local turn
  if d.each_turn then
    turn = {}
    for k, v in pairs(d.each_turn) do
      if k ~= "hp" and k ~= "mp" then self:fail(where, "each_turn has hp and mp, not %s", tostring(k)) end
      turn[k] = self:value(v, "amount", nil, nil, where .. ".each_turn")
    end
  end
  return speak({
    id = number,
    kind = kind,
    turns = d.turns,
    stats = d.stats and self:stats(d.stats, STATS, where .. ".stats", amount),
    resist = d.resist and self:resist(d.resist, where .. ".resist", true),
    deals = d.deals,
    takes = d.takes,
    stops = d.stops,
    turn = turn,
    kills = d.kills,
    wakes = d.wakes,
    most = d.stacks,
    began = d.on_start and guard(d.on_start, where .. ".on_start"),
    turned = d.on_turn and guard(d.on_turn, where .. ".on_turn"),
    struck = d.on_hit and guard(d.on_hit, where .. ".on_hit"),
    ended = d.on_end and guard(d.on_end, where .. ".on_end"),
  }, { name = d.name, says = d.message })
end

-- skills ---------------------------------------------------------------------------------------------------------------

local function effects(self, list, power, where)
  local out = {}
  if power then out[1] = { type = 1, percent = false, value = power } end
  for i, e in ipairs(list or {}) do
    local at = ("%s.effects[%d]"):format(where, i)
    if type(e) ~= "table" then self:fail(at, "a table expected") end
    local name = e[1] or e.type
    local kind = EFFECTS[name]
    if not kind then
      local names = {}
      for n in pairs(EFFECTS) do
        names[#names + 1] = n
      end
      table.sort(names)
      self:fail(at, "there is no effect %s; there are %s", tostring(name), table.concat(names, ", "))
    end
    local new = { type = kind[1], percent = false, value = 0 }
    if kind[2] == "chance" then
      new.value = math.floor(10 * self:value(e.chance or e.value, "number", 0, 100, at) + 0.5)
    elseif kind[2] == "percent" or kind[2] == "power" then
      new.value, new.percent = self:value(e.value, "whole", 1, 9999, at), kind[2] == "percent"
    elseif kind[2] == "change" then
      local a = self:value(e.value, "amount", nil, nil, at)
      new.value, new.percent = math.floor(a.percent or a.value), a.percent ~= nil
    end
    if e.element then new.element = self:element(e.element, at) end
    out[#out + 1] = new
    if name == "revive" then out[#out + 1] = { type = 0x10, percent = new.percent, value = new.value } end
  end
  return out
end

function B:reach(v, where)
  if v == "all" then return 31, true end
  if not REACH[v] then self:fail(where, 'reach is 1, 2, 3, 5 or "all", not %s', tostring(v)) end
  return REACH[v], false
end

local KINDS = { attack = 0, support = 1, heal = 2 }

-- base: the one that is changed or copied, or nil. Answers a new record with what def says about it; the rest of the
-- values is that of base.
function B:skill(number, def, where, partly)
  local d = self:read("skill", def, where, partly)
  local base = d.like and self.content.skills[self:ref("skill", d.like, where .. ".like")]
  local s = base and copy(base) or {}
  s.from = nil
  if not partly and not base then
    if not d.name then self:fail(where, "name is missing") end
    s = { sp = 0, element = 0, kind = 0, hits = 1, targets = 4, all = false, own = false, turns = 3, acc = 95 }
    s.crit, s.stagger, s.throws, s.effects = 3, 0, 0, {}
  end
  if d.kind then s.kind = KINDS[d.kind] or self:fail(where, "kind is attack, support or heal, not %s", d.kind) end
  if d.element then s.element = self:element(d.element, where .. ".element") end
  if d.power or d.effects then
    local power = d.power
    local old = base or partly and self.content.skills[number]
    for _, e in ipairs(not power and old and s.kind ~= 1 and old.effects or {}) do
      if e.type == 1 then power = e.value end
    end
    local list = d.effects and effects(self, d.effects, power, where) or old and copy(old.effects) or {}
    if not d.effects then
      local had = false
      for i, e in ipairs(list) do
        if e.type == 1 then
          list[i], had = copy(e), true
          list[i].value = power
        end
      end
      if not had then table.insert(list, 1, { type = 1, percent = false, value = power }) end
    end
    s.effects = list
  end
  for from, to in pairs({ mp = "sp", accuracy = "acc", critical = "crit", hits = "hits", turns = "turns" }) do
    if d[from] then s[to] = d[from] end
  end
  s.stagger, s.level = d.stagger or s.stagger, d.level or s.level
  if d.target then
    if d.target ~= "enemies" and d.target ~= "team" and d.target ~= "self" then
      self:fail(where, "target is enemies, team or self, not %s", d.target)
    end
    s.own, s.itself = d.target ~= "enemies", d.target == "self" or nil
  elseif d.kind == "heal" then
    s.own = true
  end
  if d.reach then
    s.targets, s.all = self:reach(d.reach, where)
  end
  if d.gives then s.gives = self:gives(d.gives, where .. ".gives") end
  if d.cures then s.cures = self:refs("status", d.cures, where .. ".cures") end
  if d.rounds then
    local r = {}
    for k, v in pairs(d.rounds) do
      if k ~= "charge" and k ~= "times" and k ~= "rest" and k ~= "grows" then
        self:fail(where, "rounds has charge, times, rest and grows, not %s", tostring(k))
      end
      r[k] = self:value(v, "whole", k == "times" and 1 or 0, k == "grows" and 1000 or 20, where .. ".rounds." .. k)
    end
    s.rounds = r
  end
  if not partly and s.kind == 0 and not s.effects[1] then self:fail(where, "an attack needs power or effects") end
  local look = d.look and self:ref("skill", d.look, where .. ".look") or d.like and self:ref("skill", d.like, where)
  if look then self.add.art("looks", number, look) end
  s.id = number
  return s, { name = d.name or base and base.name, text = d.text }
end

-- items ----------------------------------------------------------------------------------------------------------------

local USES = { hp = 1, mp = 1, revive = 1, cure = 1, full = 1, poison = 1, paralysis = 1, confusion = 1, sleep = 1 }
USES.stress, USES.exp, USES.none = 1, 1, 1

-- A file of the mod: "x.png", or { file = "x.png", width, height, animations, ... } for a sheet; nil when v is not one
-- kind: of art, as in src/modding/art.lua. One of a game (src/modding/borrow.lua) comes back as it is.
function B:file(v, where, kind)
  if type(v) == "string" and v:find("%.png$") then return { file = v } end
  if type(v) ~= "table" then return nil end
  if v.borrowed then
    if v.borrowed ~= kind and not (kind == "pictures" and v.borrowed == "icons") then
      local WHAT = { figures = "a battle sprite", walkers = "a sprite for the map", faces = "a portrait" }
      self:fail(where, "%s expected, not %s", WHAT[kind] or "an icon", WHAT[v.borrowed] or "an icon")
    end
    return v
  end
  local out = self:read("sheet", v, where)
  if not out.file:find("%.png$") then self:fail(where, "%s is not a .png file", out.file) end
  if type(out.ticks) == "table" then
    local ticks = {}
    for name, t in pairs(out.ticks) do
      ticks[name] = self:value(t, "whole", 1, 3600, where .. ".ticks." .. tostring(name))
    end
    out.ticks = ticks
  elseif out.ticks ~= nil then
    out.ticks = self:value(out.ticks, "whole", 1, 3600, where .. ".ticks")
  end
  return out
end

-- The 3D model of a battle figure, for src/model.lua
local TURNS = math.pi / 180
local POSES = { stand = true, attack = true, hurt = true, special = true, walk = true, cheer = true }
-- more: animations it may have besides those
function B:model(v, where, more)
  local d = self:read("model", v, where)
  local out = { high = d.file, medium = d.medium, low = d.low, lowest = d.lowest, scale = d.scale, animations = {} }
  if not (d.file or d.medium or d.low or d.lowest) then self:fail(where, "file is missing") end
  out.turn, out.tilt = (d.turn or 0) * TURNS, (d.tilt or 0) * TURNS
  for pose, name in pairs(d.animations or { stand = "stand", attack = "attack", hurt = "hurt" }) do
    if not (POSES[pose] or more and more[pose]) or type(name) ~= "string" then
      self:fail(where, "animations has the names of stand, attack, hurt, special, walk and cheer")
    end
    out.animations[pose] = name
  end
  if not out.animations.stand then self:fail(where, "animations.stand is missing") end
  return out
end

-- A thing on the map, see "Things" in docs/modding.md; src/ui/figures.lua draws it
local MOVES = 199 -- directions, and from 100 on the poses a script gives
function B:thing(v, where)
  local d = self:read("thing", v, where)
  local out = { model = self:model(d.model, where .. ".model", { open = true }), turns = {}, open = {}, wait = {}, shuts = {}, up = 0, on = {} }
  for dir, turn in pairs(d.turns or {}) do
    dir = self:value(dir, "whole", 0, MOVES, where .. ".turns")
    out.turns[dir] = self:value(turn, "number", -360, 360, where .. ".turns")
  end
  for _, dir in ipairs(d.open or {}) do
    out.open[self:value(dir, "whole", 0, MOVES, where .. ".open")] = true
  end
  for _, dir in ipairs(d.shuts or {}) do
    out.shuts[self:value(dir, "whole", 0, MOVES, where .. ".shuts")] = true
  end
  for dir, seconds in pairs(d.wait or {}) do
    out.wait[self:value(dir, "whole", 0, MOVES, where .. ".wait")] = self:value(seconds, "number", 0, 60, where .. ".wait")
  end
  for place, px in pairs(type(d.up) == "table" and d.up or {}) do
    out.on[self:value(place, "whole", 0, 65535, where .. ".up")] = self:value(px, "number", -99, 999, where .. ".up")
  end
  if type(d.up) ~= "table" then out.up = self:value(d.up or 0, "number", -99, 999, where .. ".up") end
  if next(out.open) and not out.model.animations.open then self:fail(where, "model.animations.open is missing") end
  if d.at then
    out.at = {}
    for i = 1, 2 do
      out.at[i] = self:value(d.at[i], "number", -999, 999, where .. ".at")
    end
  end
  out.lies, out.glows, out.bare, out.free, out.flow, out.across = d.lies, d.glows, d.bare, d.free, d.flow, d.across
  return out
end

-- Pictures that take the place of those of the game: resources.lua of a resource pack, or mod.resources. What a game does
-- not have is passed over, so that one pack can be for all games. Returns how many things of this game it was about.
--   { digimon = { [name] = { walker, picture, face, model } }, people, portraits = { [game] = { [number] = picture } }, for people also
--     { model = ... },
--     items = { [name] = { icon, picture } }, areas = { [game] = { { file, built, arrows, flat } } },
--     things = { [game] = { [number] = { model, ... } } } }
-- A pack replaces a Digimon, a person or an item as a whole: what an earlier pack had for it goes, also where this one
-- has nothing. Else the portrait or the 3D model of one pack would be seen with the sprites of another.
function B:resources(v, where)
  local d, n, content, add = self:read("resources", v, where), 0, self.content, self.add
  if not content.modLooks then add.set(content, "modLooks", {}) end
  local looks = content.modLooks -- all that packs have set, in this order: { mod, what, id, t, key, value, was }
  local function put(what, id, t, key, change)
    local was = rawget(t, key)
    change()
    add.set(looks, #looks + 1, { mod = self.id, what = what, id = id, t = t, key = key, value = t[key], was = was })
  end
  -- Takes back what earlier packs have set for these: { [id] = true }
  local function drop(what, ids)
    for i = #looks, 1, -1 do
      local o = looks[i]
      if o.mod ~= self.id and o.what == what and ids[o.id] and rawget(o.t, o.key) == o.value then
        add.set(o.t, o.key, o.was)
      end
    end
  end
  local function art(what, id, kind, number, file)
    local one = copy(file)
    one.over, one.number = true, number
    if not content.modArt then add.art(kind, number, nil) end -- makes the lists
    put(what, id, content.modArt[kind], number, function() add.art(kind, number, one) end)
  end
  local function given(file, at, kind)
    return file ~= nil and (self:file(file, at, kind) or self:fail(at, "a .png file expected")) or nil
  end
  -- What there is by its name, and by the number of its pictures: a pack can be for hundreds
  local function index(list)
    local by = {}
    for id, t in pairs(list or {}) do
      if type(t) == "table" then
        local a, b2 = Lang.original(t, "name"), t.name
        for _, name in ipairs({ a or false, b2 ~= a and b2 or nil }) do
          if name then
            by[name] = by[name] or {}
            table.insert(by[name], id)
          end
        end
      end
    end
    for _, ids in pairs(by) do
      table.sort(ids)
    end
    return by
  end
  local species, users = d.digimon and index(content.species) or {}, { walker = {}, face = {} }
  local mine = {}
  for name in pairs(d.digimon or {}) do
    for _, id in ipairs(species[name] or {}) do
      mine[id] = true
    end
  end
  drop("digimon", mine) -- before the numbers of the pictures are looked at: these change with it
  for id, sp in pairs(d.digimon and content.species or {}) do
    for key, by in pairs(users) do
      if sp[key] then
        by[sp[key]] = by[sp[key]] or {}
        table.insert(by[sp[key]], id)
      end
    end
  end
  local names = {}
  for name in pairs(d.digimon or {}) do
    names[#names + 1] = name
  end
  table.sort(names, function(a, b) return tostring(a) < tostring(b) end)
  for _, name in ipairs(names) do
    local at = ("%s.digimon.%s"):format(where, tostring(name))
    local one, ids = self:read("looks", d.digimon[name], at), species[name] or {}
    local picture = given(one.picture, at .. ".picture", "figures")
    if one.model then
      if not picture then
        self:fail(at, "a model needs a picture, too: it is shown in menus, and where there is no 3D")
      end
      picture.model = self:model(one.model, at .. ".model")
    end
    local files =
      { walker = given(one.walker, at .. ".walker", "walkers"), face = given(one.face, at .. ".face", "faces") }
    local same = {}
    for _, id in ipairs(ids) do
      same[id], n = true, n + 1
      if picture then art("digimon", id, "figures", id, picture) end
    end
    for key, kind in pairs({ walker = "walkers", face = "faces" }) do
      for _, id in ipairs(files[key] and ids or {}) do
        local number = content.species[id][key]
        local shared = false -- others have this picture, too: those keep it
        for _, other in ipairs(users[key][number] or {}) do
          shared = shared or not same[other]
        end
        if number and not shared then
          art("digimon", id, kind, number, files[key])
        elseif number then
          local new = Numbers.of("pictures", ("%s:%s_%d"):format(self.id, key, id))
          local file = copy(files[key])
          file.over, file.number = true, number
          add.art(kind, new, file)
          put("digimon", id, content.species[id], key, function() add.set(content.species[id], key, new) end)
        end
      end
    end
  end
  for key, kind in pairs({ people = "walkers", portraits = "faces" }) do
    for game, list in pairs(d[key] or {}) do
      local at = ("%s.%s.%s"):format(where, key, tostring(game))
      if type(list) ~= "table" then self:fail(at, "a list for each game expected: { dwds = { [31] = ... } }") end
      local own = game == self.game.id and list or {}
      drop(key, own)
      for number, file in pairs(own) do
        local here = ("%s[%s]"):format(at, tostring(number))
        number = self:value(number, "whole", 0, 9999, at)
        local model = key == "people" and type(file) == "table" and file.model
        if model then art(key, number, "bodies", number, { model = self:model(model, here .. ".model") }) end
        if not model or file.file then
          if model then
            file = copy(file)
            file.model = nil
          end
          art(key, number, kind, number, given(file, here, kind))
        end
        n = n + 1
      end
    end
  end
  for game, list in pairs(d.things or {}) do
    local at = ("%s.things.%s"):format(where, tostring(game))
    if type(list) ~= "table" then self:fail(at, "a list for each game expected: { dwds = { [461] = ... } }") end
    local own = game == self.game.id and list or {}
    drop("things", own)
    for number, one in pairs(own) do
      local here = ("%s[%s]"):format(at, tostring(number))
      number = self:value(number, "whole", 0, 9999, at)
      art("things", number, "things", number, self:thing(one, here))
      n = n + 1
    end
  end
  for game, list in pairs(d.areas or {}) do
    local at = ("%s.areas.%s"):format(where, tostring(game))
    if type(list) ~= "table" then self:fail(at, "a list for each game expected: { dwds = { { file = ... } } }") end
    for i, area in ipairs(game == self.game.id and list or {}) do
      add.land(self:read("area", area, ("%s[%d]"):format(at, i)))
      n = n + 1
    end
  end
  local items = d.items and index(content.items) or {}
  mine = {}
  for name in pairs(d.items or {}) do
    for _, id in ipairs(items[name] or {}) do
      mine[id] = true
    end
  end
  drop("items", mine)
  for name, v2 in pairs(d.items or {}) do
    local at = ("%s.items.%s"):format(where, tostring(name))
    local one = self:read("icons", v2, at)
    for _, id in ipairs(items[name] or {}) do
      n = n + 1
      for key, kind in pairs({ icon = "icons", picture = "pictures" }) do
        local file = given(one[key], at .. "." .. key, kind)
        if file then art("items", id, kind, id, file) end
      end
    end
  end
  return n
end

-- v: the small picture in lists, large: the one beside the description
local function icon(self, number, v, large, where)
  for kind, what in pairs({ icons = { v, ".icon" }, pictures = { large, ".picture" } }) do
    if what[1] ~= nil then
      local file = self:file(what[1], where .. what[2], kind)
      self.add.art(kind, number, file or { like = self:ref("item", what[1], where .. what[2]) })
    end
  end
end

function B:item(number, def, where, partly, guard)
  local d = self:read("item", def, where, partly)
  local base = d.like and self.content.items[self:ref("item", d.like, where .. ".like")]
  local it = base and copy(base) or {}
  if not partly and not base then
    if not d.name then self:fail(where, "name is missing") end
    it = { category = "use", targets = 4, all = false, battle = true, percent = false, value = 0, picture = 0xFFFF }
  end
  if d.kind == "key" then
    it = { category = "key" }
  elseif d.kind and d.kind ~= "use" then
    self:fail(where, "kind is use or key; weapons and the like are made with mod.equipment")
  end
  if d.effect then
    if not USES[d.effect] then self:fail(where, "there is no effect %s for items", d.effect) end
    it.effect = d.effect == "mp" and "sp" or d.effect ~= "none" and d.effect or nil
  end
  if d.value then
    it.value, it.percent = math.floor(d.value.percent or d.value.value), d.value.percent ~= nil
  elseif (it.effect == "hp" or it.effect == "sp" or it.effect == "revive") and not it.value then
    self:fail(where, "value is missing")
  end
  if it.effect == "full" and (it.value or 0) == 0 then
    it.value, it.percent = 100, true
  end
  if d.reach then
    it.targets, it.all = self:reach(d.reach, where)
  end
  if d.price then
    it.price, it.sell = d.price, math.floor(d.price / 2)
  end
  it.sell = d.sell or it.sell
  if d.gives then it.gives = self:gives(d.gives, where .. ".gives") end
  if d.cures then it.cures = self:refs("status", d.cures, where .. ".cures") end
  if d.look then it.picture = self:ref("skill", d.look, where .. ".look") end
  if d.use then
    local u = d.use
    if type(u.go) ~= "function" then self:fail(where, "use.go has to be a function") end
    local go, can = guard(u.go, where .. ".use.go"), u.can and guard(u.can, where .. ".use.can")
    it.targets, it.deed =
      0, speak({
        can = function(state)
          if not can then return true end
          return can(state) == true, Lang.text("bag.useless")
        end,
        go = function(state)
          local said = go(state)
          return Manifest.isWords(said) and Manifest.words(said) or nil
        end,
      }, { ask = u.ask or d.name or "?" })
  end
  if not partly then it.id = number end
  icon(self, number, d.icon or not partly and d.like or nil, d.picture, where)
  return it, { name = d.name or base and base.name, text = d.text or base and base.text }
end

local SLOTS = { weapon = true, armor = true, ring = true }
function B:equipment(number, def, where, partly)
  local d = self:read("equipment", def, where, partly)
  local base = d.like and self.content.items[self:ref("item", d.like, where .. ".like")]
  local it = base and copy(base) or {}
  if not partly and not base then
    if not d.name then self:fail(where, "name is missing") end
    it = { category = d.slot, level = 1, price = nil, bonus = {}, resist = {}, statusResist = {}, set = {} }
  end
  it.category = d.slot or it.category
  if not partly and not SLOTS[it.category] then self:fail(where, "slot is weapon, armor or ring") end
  local worn = self.content.game.slots
  if worn and SLOTS[it.category] and not table.concat(worn, " "):find(it.category, 1, true) then
    self:fail(where, "nobody wears a %s in this game", it.category)
  end
  it.level = d.level or it.level
  if d.race then
    it.race, it.races = self:race(d.race, where .. ".race"), nil
  end
  if d.price then
    it.price, it.sell = d.price, math.floor(d.price / 2)
  end
  it.sell = d.sell or it.sell
  if d.stats then
    it.bonus = self:stats(
      d.stats,
      WORN,
      where .. ".stats",
      function(v, at) return self:value(v, "whole", -9999, 9999, at) end
    )
  end
  if d.resist then
    it.resist, it.named = self:resist(d.resist, where .. ".resist"), nil
  end
  if d.protects then it.statusResist = self:protects(d.protects, where .. ".protects") end
  if d.guards then it.guards = self:guards(d.guards, where .. ".guards") end
  if d.skill then it.skill = self:ref("skill", d.skill, where .. ".skill") end
  if not partly then it.id = number end
  icon(self, number, d.icon or not partly and d.like or nil, d.picture, where)
  return it, { name = d.name or base and base.name, text = d.text }
end

function B:trait(number, def, where)
  local d = self:read("trait", def, where)
  local immune, less = {}, {}
  for _, name in ipairs(d.immune or {}) do
    immune[STATUS[name] or self:fail(where, "immune: there is no %s", tostring(name))] = true
  end
  for k, v in pairs(d.less_damage or {}) do
    less[k == "all" and "all" or self:element(k, where)] = self:value(v, "number", 0, 100, where)
  end
  local function each(v, at) return self:value(v, "whole", -9999, 9999, at) end
  return speak({
    id = number,
    bonus = self:stats(d.stats or {}, WORN, where .. ".stats", each),
    resist = self:resist(d.resist or {}, where .. ".resist"),
    statusResist = self:protects(d.protects or {}, where .. ".protects"),
    guards = d.guards and self:guards(d.guards, where .. ".guards"),
    immune = immune,
    reduce = less,
  }, { name = d.name, text = d.text or "" })
end

-- Digimon --------------------------------------------------------------------------------------------------------------

-- Resistances of a Digimon: 500 is usual, below it is weak
local function resistances(self, old, t, where)
  local out = copy(old or {})
  for e, v in pairs(self:resist(t, where)) do
    out[e] = v
  end
  return out
end

local function learned(self, list, where)
  local out, named = {}, false
  for i, s in ipairs(list) do
    if type(s) ~= "table" then s = { s } end
    local at = ("%s.skills[%d]"):format(where, i)
    local id = self:ref("skill", s[1] or s.skill, at)
    named = named or s.own == true
    out[i] = { id = id, level = self:value(s.level or 1, "whole", 0, 99, at), own = s.own == true or nil }
  end
  -- Dawn and Dusk: the first is what the species can do by itself, the others are learned
  if self.game.evolve and self.game.evolve.maxMoves and not named and out[1] and not self.game.law then
    out[1].own = true
  end
  return out
end

-- A record of a wild one from the values of its species, for games in which only enemies have such
local function wildOf(self, like, base)
  for id = 0, self.content.count - 1 do
    local sp = self.content.species[id]
    if sp and sp.wild and sp.of == like then return copy(sp.wild) end
  end
  for _, sp in pairs(self.content.species) do
    if sp.of == like and sp.wild then return copy(sp.wild) end
  end
  local w = { level = base.level, race = base.race, sp = -1, eva = base.eva, resist = base.resist, skills = {} }
  for _, k in ipairs({ "hp", "atk", "def", "spirit", "spd" }) do
    w[k] = base[k] or 10
  end
  w.weights, w.exp, w.drops, w.traits = {}, { [0] = 1 }, {}, {}
  w.expTotal, w.money, w.food = 1, 0, 0
  return w
end

local function wild(self, number, sp, like, def, base, where)
  local d = self:read("wild", def or {}, where .. ".wild")
  local w = sp.wild and copy(sp.wild) or wildOf(self, like, base)
  if d.level then w = Grown.level(self.content, w, d.level, true) end
  w.level, w.species, w.race = d.level or w.level, number, base.race
  for k, v in
    pairs(
      d.stats
          and self:stats(
            d.stats,
            STATS,
            where .. ".wild.stats",
            function(v, at) return self:value(v, "whole", -1, 999999, at) end
          )
        or {}
    )
  do
    w[k] = v
  end
  w.eva = d.evasion or w.eva
  w.resist = d.resist and resistances(self, w.resist, d.resist, where .. ".wild.resist") or base.resist
  local list = d.skills or base.changed and base.skills or nil
  if list then
    w.skills, w.weights, w.healSkill = {}, {}, nil
    for i, s in ipairs(list) do
      if type(s) ~= "table" then s = { s } end
      local id = s.id or self:ref("skill", s[1] or s.skill, where .. ".wild.skills")
      w.skills[i] = { id = id }
      w.weights[id] = self:value(s.weight or math.floor(100 / #list), "whole", 1, 100, where .. ".wild.skills")
    end
  end
  if d.heal then w.healSkill = self:ref("skill", d.heal, where .. ".wild.heal") end
  if d.exp then
    w.exp, w.expTotal = { [base.race or 0] = d.exp }, d.exp
  end
  w.money, w.food = d.money or w.money, d.food or w.food
  if d.drops then
    w.drops = {}
    for i, drop in ipairs(d.drops) do
      local at = where .. ".wild.drops"
      if type(drop) ~= "table" then self:fail(at, "{ item, percent = n } expected") end
      local percent = self:value(drop.percent or 100, "number", 0, 100, at)
      w.drops[i] = { item = self:ref("item", drop[1] or drop.item, at), rate = percent / 100 }
    end
  end
  return w
end

function B:digimon(number, def, where)
  local d = self:read("digimon", def, where)
  local like = self:ref("digimon", d.like, where .. ".like")
  local old = self.content.species[like]
  if not old.base then self:fail(where, "like: %s has no values to begin with", tostring(d.like)) end
  local sp, base = copy(old), copy(old.base)
  base.listed = true
  base.level, base.aptitude = d.level or base.level, d.aptitude or base.aptitude
  for k, v in
    pairs(
      d.stats
          and self:stats(
            d.stats,
            STATS,
            where .. ".stats",
            function(v, at) return self:value(v, "whole", 1, 9999, at) end
          )
        or {}
    )
  do
    base[k] = v
  end
  if d.race then base.race = self:race(d.race, where .. ".race") end
  if d.stage then
    local s = STAGE[d.stage] or d.stage
    if type(s) ~= "number" then self:fail(where, "stage: in_training, rookie, champion, ultimate, mega or armor") end
    sp.stage = self:value(s, "whole", 0, 6, where .. ".stage")
    if base.stage then base.stage = sp.stage end
  else
    sp.stage = require("src.quests").stage(self.content, like)
  end
  base.eva = d.evasion or base.eva
  if d.resist then base.resist = resistances(self, base.resist, d.resist, where .. ".resist") end
  if d.skills then
    base.skills, base.changed = learned(self, d.skills, where), true
  end
  if d.traits then
    local list = self:refs("trait", d.traits, where .. ".traits")
    if base.traits then
      base.traits = list
    else
      base.trait = list[1]
    end
  end
  if d.wild and type(d.wild) ~= "table" then
    self:fail(where, "wild is a table, or false for one that is never an enemy")
  end
  sp.wild = d.wild ~= false and wild(self, number, old, like, d.wild, base, where) or nil
  base.changed = nil
  sp.id, sp.base, sp.race, sp.evolutions = number, base, base.race, {}
  sp.degeneratesTo, sp.degenerateNeeds, sp.of, sp.boss, sp.partOf, sp.from, sp.kind = nil, nil, nil, nil, nil, nil, nil
  sp.before, sp.asks, sp.listed = nil, nil, nil
  sp.guards = d.guards and self:guards(d.guards, where .. ".guards")
  sp.name, sp.dex, sp.short = nil, nil, nil
  self:pictures(number, sp, like, d, where)
  return speak(sp, { name = d.name, dex = d.text or "" })
end

-- What it looks like: files of the mod, others of the game, or those of `like` in other colours
function B:pictures(number, sp, like, d, where)
  local old, add = self.content.species[like], self.add
  local tint, KIND_OF = d.tint, { picture = "figures", walker = "walkers", face = "faces" }
  if type(d.look) == "table" and d.look.bundle then
    for key in pairs(KIND_OF) do
      if d[key] == nil then d[key] = d.look[key] end
    end
  elseif d.look ~= nil then
    self:fail(where, 'look: what mod.games.<game>.digimon("...") returns expected')
  end
  local function given(v, key)
    local file = v ~= nil and self:file(v, where .. "." .. key, KIND_OF[key])
    if file then return file end
    if v ~= nil then
      local id = self:ref("digimon", v, where .. "." .. key)
      return { like = id }
    end
    return { like = like, tint = tint }
  end
  add.art("figures", number, given(d.picture, "picture"))
  for key, kind in pairs({ walker = "walkers", face = "faces" }) do
    local g = given(d[key], key)
    local from = g.like and not g.borrowed and self.content.species[g.like][key]
    if g.like and not g.tint and not g.borrowed then
      sp[key] = from
    elseif g.file or g.borrowed or from then
      g.like = g.like and from
      sp[key] = Numbers.of("pictures", self.id .. ":" .. key .. "_" .. number)
      add.art(kind, sp[key], g)
    else
      sp[key] = nil
    end
  end
end

-- Digivolutions --------------------------------------------------------------------------------------------------------

local NEEDS = { attack = "atk", defense = "def", speed = "spd", friendship = "loyalty", mp = "sp" }
local BIG = 5000 -- kinds of conditions that a mod had to add; the games have less than 100

-- One condition of an author -> { type, value }
function B:need(n, where)
  if type(n) ~= "table" then self:fail(where, "a table expected") end
  local kinds = self.game.conditions
  local function added(c)
    local k = BIG
    while kinds[k] do
      k = k + 1
    end
    self.add.set(kinds, k, c)
    return k
  end
  if type(n.test) == "function" then
    if not Manifest.isWords(n.text) then self:fail(where, "a condition with a test needs a text") end
    local words = n.text
    local c = { what = "test", test = self.guard(n.test, where) }
    return { type = added(speak(c, { say = words })), value = 0 }
  end
  local name, value = next(n)
  for _, k in ipairs({ "race", "most" }) do
    if name == k then
      name, value = next(n, k)
    end
  end
  for k in pairs(n) do
    if k ~= "race" and k ~= "most" then
      name, value = k, n[k]
    end
  end
  local what = NEEDS[name] or name
  if what == "level" then return { type = 1, value = self:value(value, "whole", 1, 99, where) } end
  local WHATS =
    { exp = 1, atk = 1, def = 1, spirit = 1, spd = 1, hp = 1, sp = 1, aptitude = 1, stress = 1, loyalty = 1 }
  WHATS.time, WHATS.item, WHATS.owned, WHATS.known = 1, 1, 1, 1
  if not WHATS[what] then self:fail(where, "there is no condition %s", tostring(name)) end
  if what == "spirit" and self.content.game.id == "lostevo" then
    self:fail(where, "no Digimon has spirit in this game")
  end
  if what == "item" then
    value = self:ref("item", value, where)
  elseif what == "owned" or what == "known" then
    value = self:ref("digimon", value, where)
  else
    value = self:value(value, "whole", 0, 9999999, where)
  end
  local race, best = n.race and self:race(n.race, where) or nil, nil
  for t, c in pairs(kinds) do
    if c.what == what and c.race == race and (c.most or false) == (n.most or false) and not (best and best < t) then
      best = t
    end
  end
  if best then
    local scale = kinds[best].scale or 1
    return { type = best, value = math.ceil(value / scale) }
  end
  local ref = what == "item" and "item" or (what == "owned" or what == "known") and "species" or nil
  return {
    type = added({ what = what, race = race, most = n.most, ref = ref, say = ("mods.need.%s"):format(what) }),
    value = value,
  }
end

return B
