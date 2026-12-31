-- What a mod of others can do: its main.lua gets an object `mod` as its only argument and nothing else of the engine.
-- For authors: docs/modding.md. The file runs in a box without files, network and the insides of LÖVE, and first only
-- says what it wants; when all of it has been read it is built and checked, all or nothing (src/mods.lua takes back
-- what a mod that fails has done). What it gives to be called later is called safely: an error switches off that one
-- function and is shown at the mod, the game goes on. The box keeps mistakes and simple mischief away. It is no
-- guarantee against somebody who really wants out, and players are told to install only what they trust.
local Ails = require("src.ails")
local Borrow = require("src.modding.borrow")
local Build = require("src.modding.build")
local Glb = require("src.glb")
local Items = require("src.items")
local Log = require("src.log")
local Manifest = require("src.modding.manifest")
local Numbers = require("src.modding.numbers")
local Packs = require("src.modding.packs")
local Points = require("src.modding.points")
local Stories = require("src.modding.stories")
local T = require("src.lang").text

local EVENTS = { battle = "enemies", day = "day", place = "place", step = "walk", used = "used", defeated = "defeated" }
local ORDER = { "status", "trait", "skill", "item", "equipment", "digimon" }
local LONGEST = 2 ^ 20 -- bytes of a Lua file

local function copyOf(t)
  local out = {}
  for k, v in pairs(t) do
    out[k] = v
  end
  return out
end

-- A copy of a record for a mod to look at: what it changes there changes nothing
local function deep(t, depth)
  if type(t) ~= "table" then return t end
  local out = {}
  for k, v in pairs(t) do
    if type(v) ~= "function" and (type(v) ~= "table" or depth < 6) then out[k] = deep(v, depth + 1) end
  end
  for _, k in ipairs({ "name", "text", "dex" }) do -- those may only be given when asked
    if out[k] == nil and depth == 0 and type(t[k]) == "string" then out[k] = t[k] end
  end
  return out
end

-- The box ---------------------------------------------------------------------------------------------------------------

local function box(note)
  local env = {
    assert = assert,
    error = error,
    ipairs = ipairs,
    next = next,
    pairs = pairs,
    pcall = pcall,
    select = select,
    tonumber = tonumber,
    tostring = tostring,
    type = type,
    unpack = unpack or table.unpack,
    _VERSION = _VERSION,
  }
  for name, lib in pairs({ math = math, table = table }) do
    env[name] = copyOf(lib)
  end
  env.math.randomseed = nil
  if love and love.math then env.math.random = love.math.random end
  env.string = copyOf(string)
  env.string.dump = nil
  env.string.rep = function(s, n, ...)
    if type(n) == "number" and #tostring(s) * n > 2 ^ 24 then error("string.rep: too long", 2) end
    return string.rep(s, n, ...)
  end
  function env.setmetatable(t, m)
    if type(t) ~= "table" then error("setmetatable: a table expected", 2) end
    if type(m) == "table" and m.__gc ~= nil then error("setmetatable: __gc cannot be used", 2) end
    return setmetatable(t, m)
  end
  function env.print(...)
    local out = {}
    for i = 1, select("#", ...) do
      out[i] = tostring((select(i, ...)))
    end
    note(table.concat(out, "\t"))
  end
  env._G = env
  return env
end

-- Runs a file of the mod in the box
local function run(env, id, file, ...)
  local text = Packs.read(id, file)
  if not text then error(file .. " is missing", 0) end
  if #text > LONGEST or text:sub(1, 1) == "\27" then error(file .. ": only Lua as text, at most 1 MB", 0) end
  local name = "@" .. id .. "/" .. file
  local chunk, why
  if setfenv then
    chunk, why = loadstring(text, name)
    if chunk then setfenv(chunk, env) end
  else
    chunk, why = load(text, name, "t", env)
  end
  if not chunk then error(why, 0) end
  return chunk(...)
end

-- What a mod says -------------------------------------------------------------------------------------------------------

return function(add)
  local content, id, set = add.content, add.mod.id, add.set
  local own, wanted, ready = {}, {}, false -- own: { ["skills/my_mod:bite"] = true }; wanted: what is to be built
  local build = Build.new(add, own)
  local mod = { id = id, game = content.game.id, version = add.mod.version, api = Manifest.API }
  mod.games = Borrow.new(content, add.mod.uses, add.guest)
  mod.flags = setmetatable({}, {
    __index = function(_, name)
      local list = content.game.flags
      if not list then error("mod.flags: the flags of this game have no names yet", 0) end
      return list[name] or error("mod.flags: there is no flag " .. tostring(name), 0)
    end,
    __newindex = function() error("mod.flags cannot be changed", 0) end,
    __metatable = false,
  })
  build.guard = function(f, what) return Points.guard(f, what, add.note) end

  -- Files that were looked at already. To read them all takes long where there are many, so a resource pack is only looked
  -- at while somebody works on it: in a folder, and the first ones. Later a file that is no good is noted in the log, and
  -- the game keeps its own picture.
  local small = love and (love._os == "Vita" or love._os == "Android") -- nobody works on packs there, and 40 models take 10 s
  local checked, left = {}, (small or Packs.isPacked(id)) and 0 or 40
  local function look(key)
    if checked[key] or left == 0 then return false end
    checked[key], left = true, left - 1
    return true
  end
  -- An area in 3D, see src/land.lua: a table in a file beside its meshes
  function add.land(d)
    local folder = d.file:match("^(.*/)") or ""
    local ok, area = pcall(Manifest.data, Packs.read(id, d.file) or error("there is no file " .. d.file, 0))
    if not ok then error(d.file .. ": " .. tostring(area), 0) end
    local wrong = require("src.land").check(area)
    if wrong then error(d.file .. ": " .. wrong, 0) end
    area.arrows = d.arrows
    for _, kind in ipairs({ "built", "flat" }) do
      area[kind] = {}
      for _, sprite in ipairs(d[kind] or {}) do
        area[kind][sprite] = true
      end
    end
    area.read = function(name) return Packs.read(id, folder .. name) end
    area.source = function(name) return Packs.source(id, folder .. name) end
    for _, level in ipairs(require("src.land").LEVELS) do -- a pack for a small device has only some of them
      if area[level] and not Packs.has(id, folder .. area[level][1].file) then area[level] = nil end
    end
    if not require("src.land").files(area, "high") then error(d.file .. ": its meshes are missing", 0) end
    local list = {}
    for i, l in ipairs(content.lands or {}) do
      list[i] = l
    end
    -- Thousands of numbers that never change and are read for each frame: they are no state, so the native engine leaves a
    -- table with this in Lua (docs/native.md)
    setmetatable(area, { constant = true })
    table.insert(list, 1, area) -- the later mod counts
    set(content, "lands", list)
  end
  function add.art(kind, number, art)
    if not content.modArt then
      set(
        content,
        "modArt",
        {
          figures = {},
          walkers = {},
          faces = {},
          icons = {},
          pictures = {},
          looks = {},
          items = {},
          bodies = {},
          things = {},
        }
      )
    end
    if type(art) == "table" and (art.file or kind == "bodies" or kind == "things") then
      if art.file and not Packs.has(id, art.file) then error("there is no file " .. art.file, 0) end
      art.read = function(name) return Packs.read(id, name) end
      local levels, there = { "high", "medium", "low", "lowest" }, false
      for _, name in ipairs(levels) do
        there = there or art.model and art.model[name] and Packs.has(id, art.model[name])
      end
      for _, name in ipairs(levels) do
        -- a pack for a device with little room has only one of the levels
        if there and art.model[name] and not Packs.has(id, art.model[name]) then
          if look(art.model[name]) then
            add.note("there is no file " .. art.model[name] .. ", another level is shown")
          end
          art.model[name] = nil
        end
        local file = art.model and art.model[name]
        if file and not Packs.has(id, file) then error("there is no file " .. file, 0) end
        if file and not file:find("%.glb$") then error(file .. " is not a .glb file", 0) end
        if file and look(file) then
          local fine, m = pcall(Glb.read, Packs.read(id, file), {})
          if not fine then error(file .. ": " .. tostring(m), 0) end
          for _, anim in pairs(art.model.animations) do
            if not m.names[anim] then error(("%s: there is no animation %s"):format(file, anim), 0) end
          end
        end
      end
      if art.model then art.model.read = art.read end
      local key = art.file and kind .. " " .. art.file
      if key and love and love.image and (not art.over or look(key)) then
        local ok, why = require("src.modding.art").make(kind, art)
        if not ok then error(art.file .. ": " .. why, 0) end
      end
    end
    set(content.modArt[kind], number, art)
  end

  local function where(kind, def, i) -- how a message names it
    local d = type(def) == "table" and def or {}
    return ("%s %s"):format(kind, tostring(d.id or d.digimon or d.item or d.to or i))
  end
  local function want(kind, def, name)
    if ready then error("mod." .. kind .. " only works while main.lua runs", 0) end
    wanted[#wanted + 1] = { kind = kind, def = def, name = name, where = where(kind, def, #wanted + 1) }
  end

  -- Everything that gets a name: returns its full one, for other places
  for _, kind in ipairs(ORDER) do
    mod[kind] = function(def)
      if type(def) ~= "table" then error("mod." .. kind .. ": a table expected", 0) end
      local short = def.id
      if type(short) ~= "string" or not short:match("^[a-z0-9_]+$") then
        error(("mod.%s: the id %s has to be made of a to z, 0 to 9 and _"):format(kind, tostring(short)), 0)
      end
      local name = id .. ":" .. short
      local key = Build.KINDS[kind] .. "/" .. name
      if own[key] then error(("%s %s is there twice"):format(kind, short), 0) end
      own[key] = true
      want(kind, def, name)
      return name
    end
  end
  for _, kind in ipairs({ "evolution", "encounter", "boss", "quest", "npc", "drop", "sell" }) do
    mod[kind] = function(def)
      if type(def) ~= "table" then error("mod." .. kind .. ": a table expected", 0) end
      want(kind, def)
    end
  end
  function mod.change(kind, what, def)
    if type(def) ~= "table" or not Build.KINDS[kind] then error("mod.change(kind, which, { ... }) expected", 0) end
    want("change", { of = kind, what = what, def = def, id = tostring(what) })
  end
  -- As resources.lua of a resource pack
  function mod.resources(def) want("resources", { id = "of the mod", def = def }) end
  function mod.override(point, f)
    local why = Points.wrong(point, f)
    if why then error(why, 0) end
    want("override", { point = point, f = f, id = point })
  end
  function mod.on(event, f)
    if not EVENTS[event] or type(f) ~= "function" then
      error("mod.on(event, function): battle, day, place, step, used and defeated are known", 0)
    end
    want("on", { event = event, f = f, id = event })
  end

  -- Looking at the game
  function mod.option(name) return add.option(name) end
  function mod.find(kind, name)
    local n = build:find(kind, name)
    return n and (Numbers.isOurs(n) and Numbers.name(n) or n) or nil
  end
  function mod.get(kind, what)
    local list = content[Build.KINDS[kind] or ""] or {}
    return deep(list[build:ref(kind, what, "mod.get()")], 0)
  end
  -- The number that something has now, to compare with what events and overrides are given. Never keep it anywhere.
  function mod.number(kind, what) return build:ref(kind, what, "mod.number()") end
  function mod.element(name) return build:element(name, "mod.element()") end
  function mod.name(number) return Numbers.isOurs(number) and Numbers.name(number) or number end
  function mod.log(...)
    local out = {}
    for i = 1, select("#", ...) do
      out[i] = tostring((select(i, ...)))
    end
    Log.info("mod", "%s: %s", id, table.concat(out, " "))
  end
  function mod.file(name) return Packs.read(id, name) end

  -- For the game that runs
  function mod.data(state) return Stories.data(state, id).data end
  -- How far one is with a quest of a mod: nil, "accepted" or "done"
  function mod.quest_state(state, name)
    local other, short = tostring(name):match("^([a-z_]+):([a-z0-9_]+)$")
    local r = Stories.quest(state, { mod = other or id, id = short or name })
    return r and (r.done and "done" or "accepted") or nil
  end
  function mod.give(state, what, n) return Items.add(state, content, build:ref("item", what, "mod.give()"), n or 1) end
  function mod.take(state, what, n) return Items.remove(state, build:ref("item", what, "mod.take()"), n or 1) end
  function mod.has(state, what) return Items.count(state, build:ref("item", what, "mod.has()")) end
  function mod.afflict(unit, what, turns)
    return Ails.give(unit, content.statuses[build:ref("status", what, "mod.afflict()")], turns) ~= nil
  end
  function mod.afflicted(unit, what) return Ails.find(unit, build:ref("status", what, "mod.afflicted()")) ~= nil end
  function mod.cure(unit, what) return Ails.drop(unit, build:ref("status", what, "mod.cure()")) end
  function mod.say(text)
    local field = require("src.core.scenes").stack[1]
    if field and field.events then field.toast = { text = Manifest.words(text), t = 5 } end
  end

  local env, depth = box(function(text) mod.log(text) end), 0
  function mod.include(file, ...)
    if not Packs.safe(file) then error("mod.include: " .. tostring(file) .. " is no file of this mod", 0) end
    depth = depth + 1
    if depth > 20 then error("mod.include: files include each other", 0) end
    local out = { run(env, id, file, mod, ...) }
    depth = depth - 1
    return (unpack or table.unpack)(out)
  end

  -- building ------------------------------------------------------------------------------------------------------------
  local make = {}

  local function record(kind, w, builder)
    local key = Build.KINDS[kind]
    if not content[key] then error(w.where .. ": this game has no such things", 0) end
    local number = Numbers.of(key, w.name)
    local rec, words = builder(build, number, w.def, w.where, false, build.guard)
    if words then
      local text = words.text -- without one the engine says itself what it does
      Build.speak(rec, words)
      if text and key == "items" then add.art("items", number, true) end
    end
    set(content[key], number, rec)
  end
  function make.status(w)
    local number = Numbers.of("statuses", w.name)
    set(content.statuses, number, build:status(number, w.def, w.where, build.guard))
  end
  function make.trait(w) record("trait", w, Build.trait) end
  function make.skill(w) record("skill", w, Build.skill) end
  function make.item(w) record("item", w, Build.item) end
  function make.equipment(w) record("equipment", w, Build.equipment) end
  function make.digimon(w) record("digimon", w, Build.digimon) end

  function make.evolution(w)
    local d, at = w.def, w.where
    local from, to = build:ref("digimon", d.from, at), build:ref("digimon", d.to, at)
    if from == to then build:fail(at, "from and to are the same") end
    local needs, level = {}, build:value(d.level or 1, "whole", 1, 99, at .. ".level")
    for i, n in ipairs(d.needs or {}) do
      local need = build:need(n, ("%s.needs[%d]"):format(at, i))
      if need.type == 1 then
        level = need.value
      else
        needs[#needs + 1] = need
      end
    end
    if #needs == 0 then needs[1] = { type = 0, value = 0 } end
    if not add.evolution(from, { target = to, level = level, needs = needs }) then
      build:note(at, "%s already digivolves into %s", tostring(d.from), tostring(d.to))
    end
    local target = content.species[to]
    if not target.degeneratesTo and Numbers.isOurs(to) then set(target, "degeneratesTo", from) end
    if content.game.evolve and content.game.evolve.near then -- Lost Evolution lists the ways back on their own
      local before = copyOf(target.before or {})
      before[#before + 1] = { id = from, level = build:value(d.back_level or 1, "whole", 1, 99, at), needs = {} }
      set(target, "before", before)
    end
  end

  -- In Lost Evolution the wild ones have records of their own, which point to the one a player has. All that are meant
  -- by a Digimon: { [number] = true }, itself among them.
  local function kinds(id)
    local out = { [id] = true }
    for n, sp in pairs(content.species) do
      if sp.of == id and sp.wild then out[n] = true end
    end
    return out
  end
  -- The one that fights: itself, or one that lives somewhere, or else one of the story
  local function fighter(id)
    if content.species[id].wild then return id end
    local lives, first, any = {}, nil, nil
    for _, g in pairs(content.groups) do
      for _, s in ipairs(g.pick or {}) do
        lives[s.species] = true
      end
    end
    for n in pairs(kinds(id)) do
      if n ~= id then
        if lives[n] then first = math.min(first or n, n) end
        any = math.min(any or n, n)
      end
    end
    return first or any
  end

  -- Which groups of wild Digimon are meant: { [number] = group }, and { [number of a Digimon] = true } for `with`
  local function groups(d, at)
    local out, any = {}, false
    local with = d.with and kinds(build:ref("digimon", d.with, at .. ".with"))
    local lists = { groups = {}, areas = {} }
    for _, key in ipairs({ "groups", "areas" }) do
      for _, n in ipairs(d[key] or {}) do
        lists[key][n] = true
      end
    end
    if not with and not d.groups and not d.areas then build:fail(at, "with, groups or areas is needed") end
    for n, g in pairs(content.groups) do
      local fits = lists.groups[n] or g.area and type(g.area) == "number" and lists.areas[g.area]
      for _, s in ipairs(with and (g.pick or g.slots) or {}) do
        fits = fits or with[s.species]
        for _, m in ipairs(s.members or {}) do
          fits = fits or with[m]
        end
      end
      if fits then
        out[n], any = g, true
      end
    end
    if not any then build:fail(at, "no wild Digimon are there") end
    return out, with
  end

  function make.encounter(w)
    local d, at = w.def, w.where
    local kind = fighter(build:ref("digimon", d.digimon, at))
    if not kind then build:fail(at, "it has no values for a wild one (wild = { ... })") end
    local percent = build:value(d.percent or 10, "number", 1, 90, at .. ".percent")
    local n = build:value(d.count or 1, "whole", 1, 5, at .. ".count")
    local list, with = groups(d, at)
    for _, g in pairs(list) do
      if g.pick then -- drawn one by one: Dawn, Dusk and Lost Evolution
        local pick, sum, loot = copyOf(g.pick), 0, nil
        for _, p in ipairs(g.pick) do
          sum = sum + p.percent
          loot = loot or (not with or with[p.species]) and p.loot or nil
        end
        local one = { species = kind, percent = math.floor(percent + 0.5), loot = loot }
        if type(g.area) == "table" then -- Lost Evolution: a weight among the others
          one.percent = math.max(1, math.floor(sum * percent / (100 - percent)))
        end
        pick[#pick + 1] = one
        set(g, "pick", pick)
      else -- whole formations: all others become rarer by the same share
        local slots, sum, members = {}, 0, {}
        for i, s in ipairs(g.slots) do
          slots[i], sum = copyOf(s), sum + s.rate
        end
        for i = 1, n do
          members[i] = kind
        end
        slots[#slots + 1] = { rate = sum * percent / (100 - percent), members = members, species = kind }
        set(g, "slots", slots)
      end
    end
  end

  function make.drop(w)
    local d, at = w.def, w.where
    local item, any = build:ref("item", d.item, at), false
    local percent = build:value(d.percent or 5, "number", 0, 100, at .. ".percent")
    for id in pairs(kinds(build:ref("digimon", d.digimon, at))) do
      local wild = content.species[id].wild
      if wild then
        any = true
        local drops = copyOf(wild.drops or {})
        -- of several things that come the last one counts, so new ones stand before those of the game
        table.insert(drops, 1, { item = item, rate = percent / 100 })
        set(wild, "drops", drops)
      end
    end
    if not any then build:fail(at, "it is never met in the wild") end
  end

  local LISTS = { use = "items", weapon = "weapons", armor = "armor", ring = "rings" }
  function make.sell(w)
    local d, at = w.def, w.where
    local item = build:ref("item", d.item, at)
    local it, any = content.items[item], false
    if not it.price then build:fail(at, "an item needs a price to be sold") end
    local key, shops = LISTS[it.category], nil
    if d.shops then
      shops = {}
      for _, k in ipairs(d.shops) do
        shops[k] = true
      end
    end
    for k, shop in pairs(content.shops or {}) do
      local has = key and shop[key]
      if it.category == "use" then
        has = false
        for _, other in ipairs(shop.items or {}) do
          has = has or content.items[other] ~= nil and content.items[other].category == "use"
        end
      end
      if has and (not shops or shops[k]) then
        local list = copyOf(shop[key])
        list[#list + 1], any = item, true
        set(shop, key, list)
      end
    end
    if not any then build:note(at, "no shop sells such things") end
  end

  function make.resources(w)
    if build:resources(w.def.def, "resources") == 0 then add.note(T("mods.nothinghere")) end
  end

  local FIELDS = { skill = Build.skill, item = Build.item, equipment = Build.equipment }
  function make.change(w)
    local d, at = w.def, w.where
    local key = Build.KINDS[d.of]
    local number = build:ref(d.of, d.what, at)
    local old, new, words = content[key][number], nil, nil
    if d.of == "digimon" then
      -- through the same checks as a new one, with itself as the pattern
      local def = copyOf(d.def)
      if def.id or def.like then build:fail(at, "id and like cannot be changed") end
      def.like, def.name = d.what, def.name or old.name
      local art, shown = add.art, def.picture or def.walker or def.face or def.tint or def.look
      if not shown then add.art = function() end end -- its pictures stay
      new = build:digimon(number, def, at)
      add.art = art
      if shown then
        set(old, "walker", new.walker)
        set(old, "face", new.face)
      end
      for k, v in pairs({ stats = "base", skills = "base", resist = "base", level = "base", race = "base" }) do
        if d.def[k] then set(old, v, new[v]) end
      end
      for _, k in ipairs({ "aptitude", "traits", "evasion" }) do
        if d.def[k] then set(old, "base", new.base) end
      end
      if d.def.wild then set(old, "wild", new.wild) end
      if d.def.race then set(old, "race", new.race) end
      if d.def.guards then set(old, "guards", new.guards) end
      words = { name = d.def.name, dex = d.def.text }
    elseif FIELDS[d.of] then
      new, words = FIELDS[d.of](build, number, d.def, at, true, build.guard)
      if d.def.like then build:fail(at, "like cannot be changed") end
      for k, v in pairs(new) do
        if k ~= "id" then set(old, k, v) end
      end
      words = { name = d.def.name, text = d.def.text }
      if d.def.text and key == "items" then add.art("items", number, true) end
      if d.def.name and key == "items" then add.art("items", number, true) end
    else
      build:fail(at, "only digimon, skill, item and equipment can be changed")
    end
    for k, text in pairs(words) do
      if text then set(old, k, Manifest.words(text)) end
    end
    -- Two mods that say something about the same: the later one has the last word
    content.modTouched = content.modTouched or {} -- gone again after the last mod
    for k in pairs(d.def) do
      local field = key .. "/" .. number .. "/" .. k
      local other = content.modTouched[field]
      if other and other ~= id then add.note(T("mods.twice", other, d.of, old.name or number, k)) end
      content.modTouched[field] = id
    end
  end

  function make.override(w)
    add.override(w.def.point, w.def.f)
    local list = content.overrides[w.def.point]
    local below = list[#list - 1]
    if below and below.mod ~= id then add.note(T("mods.sameoverride", below.mod, w.def.point)) end
  end

  function make.on(w)
    local f = build.guard(w.def.f, w.where)
    -- the engine gives (state, content, ...); the content stays inside
    add.hook(EVENTS[w.def.event], function(state, _, ...) return f(state, ...) end)
  end

  -- stories
  local function conditions(list, at)
    local out = {}
    for i, n in ipairs(list or {}) do
      local where_ = ("%s[%d]"):format(at, i)
      if type(n) ~= "table" then build:fail(where_, "a table expected") end
      local g = { mod = id, text = n.text, no = n.is == false }
      g.count = build:value(n.count or 1, "whole", 1, 999, where_)
      if n.defeat then
        g.defeat = build:ref("digimon", n.defeat, where_)
      elseif n.bring or n.item then
        g.item, g.keep = build:ref("item", n.bring or n.item, where_), n.bring == nil
      elseif n.have then
        g.have = build:ref("digimon", n.have, where_)
      elseif n.boss or n.quest or n.accepted then
        local which = n.boss or n.quest or n.accepted
        local other, short = tostring(which):match("^([a-z_]+):([a-z0-9_]+)$")
        g.mod = other or id
        g[n.boss and "boss" or n.quest and "quest" or "accepted"] = short or which
      elseif n.level or n.rank then
        g.level, g.rank = n.level and build:value(n.level, "whole", 1, 99, where_), n.rank
      elseif n.flag then
        g.flag = build:value(n.flag, "whole", 0, 65535, where_)
      elseif type(n.test) == "function" then
        g.test = build.guard(n.test, where_)
      else
        build:fail(where_, "defeat, bring, item, have, boss, quest, accepted, level, rank, flag or test is needed")
      end
      out[i] = g
    end
    return out
  end

  local function reward(r, at)
    if not r then return nil end
    local out = { items = {} }
    out.money = r.money and build:value(r.money, "whole", 0, 999999, at)
    out.points = r.points and build:value(r.points, "whole", 0, 999999, at)
    for i, x in ipairs(r.items or {}) do
      if type(x) ~= "table" then x = { x } end
      out.items[i] = { id = build:ref("item", x[1], at), n = build:value(x.count or 1, "whole", 1, 99, at) }
    end
    if r.digimon then
      local x = type(r.digimon) == "table" and r.digimon or { r.digimon }
      out.digimon =
        { id = build:ref("digimon", x[1], at), level = x.level and build:value(x.level, "whole", 1, 99, at) }
    end
    return out
  end

  local function words(t, at)
    for k, w in pairs(t or {}) do
      if not Manifest.isWords(w) then build:fail(at, "words.%s: a text expected", tostring(k)) end
    end
    return t or {}
  end

  local DIR = { up = 0, right = 2, left = 5, down = 7 }
  local function stand(d, at, more)
    local p = {
      key = id .. ":" .. at,
      mod = id,
      map = build:value(d.place, "whole", 0, 65535, at .. ".place"),
      x = build:value(d.x, "number", 0, 65535, at .. ".x"),
      y = build:value(d.y, "number", 0, 65535, at .. ".y"),
      dir = d.facing and (DIR[d.facing] or build:fail(at, "facing: up, down, left or right")),
      reach = d.distance and build:value(d.distance, "whole", 0, 64, at .. ".distance"),
      name = d.name,
    }
    local look, portrait = d.look, d.face
    if type(look) == "table" and look.bundle then
      look, portrait = look.walker, portrait or look.face
    end
    local sheet = look and build:file(look, at .. ".look", "walkers")
    if sheet then
      p.look, p.kind = Numbers.of("pictures", p.key .. " look"), nil
      add.art("walkers", p.look, sheet)
    elseif type(look) == "number" then
      p.look = look -- a person of the game
    elseif look then
      p.kind = build:ref("digimon", look, at .. ".look")
    end
    for k, v in pairs(more) do
      p[k] = v
    end
    local face = portrait and build:file(portrait, at .. ".face", "faces")
    if face then
      p.face = Numbers.of("pictures", p.key .. " face")
      add.art("faces", p.face, face)
    elseif portrait then
      p.face = content.species[build:ref("digimon", portrait, at .. ".face")].face
    end
    if not p.look and not p.kind then build:fail(at, "look: a file, the number of a figure, or a Digimon") end
    if d.name and not Manifest.isWords(d.name) then build:fail(at, "name: a text expected") end
    local people = copyOf(content.stories.people)
    people[#people + 1] = p
    set(content.stories, "people", people)
  end

  local function entry(d, at)
    if type(d.id) ~= "string" or not d.id:match("^[a-z0-9_]+$") then build:fail(at, "it needs an id") end
    return d.id
  end

  function make.npc(w)
    local d, at = w.def, w.where
    stand(d, at, {
      needs = conditions(d.needs, at .. ".needs"),
      words = d.words and words(type(d.words) == "table" and d.words[1] and d.words or { d.words }, at),
      talk = d.talk and build.guard(d.talk, at .. ".talk"),
    })
  end

  function make.boss(w)
    local d, at = w.def, w.where
    local first = type(d.members) == "table" and d.members[1]
    local kind = build:ref("digimon", d.digimon or type(first) == "table" and first[1] or first, at)
    local members = {}
    for i, m in ipairs(d.members or { { d.digimon, level = d.level, strength = d.strength } }) do
      if type(m) ~= "table" then m = { m } end
      members[i] = {
        id = fighter(build:ref("digimon", m[1], at .. ".members")),
        level = m.level and build:value(m.level, "whole", 1, 99, at),
        strength = m.strength and build:value(m.strength, "number", 0.1, 100, at),
        place = m.place and build:value(m.place, "whole", 1, 5, at),
      }
      if not members[i].id then build:fail(at, "%s has no values for a wild one", tostring(m[1])) end
    end
    if #members < 1 or #members > 5 then build:fail(at, "1 to 5 members") end
    stand(setmetatable({ look = d.look or d.digimon }, { __index = d }), at, {
      kind = not d.look and kind or nil,
      boss = {
        id = entry(d, at),
        mod = id,
        members = members,
        needs = conditions(d.needs, at .. ".needs"),
        returns = d.returns == true,
        reward = reward(d.reward, at .. ".reward"),
        words = words(d.words, at),
        music = d.music,
        background = d.background,
      },
    })
  end

  function make.quest(w)
    local d, at = w.def, w.where
    if not Manifest.isWords(d.title) then build:fail(at, "title is missing") end
    if type(d.giver) ~= "table" then build:fail(at, "giver = { place, x, y, look } is missing") end
    local q = {
      id = entry(d, at),
      mod = id,
      title = d.title,
      text = Manifest.isWords(d.text) and d.text or "",
      needs = conditions(d.needs, at .. ".needs"),
      goals = conditions(d.goals, at .. ".goals"),
      reward = reward(d.reward, at .. ".reward"),
      words = words(d.words, at),
    }
    if #q.goals == 0 then build:fail(at, "goals are missing") end
    local quests = copyOf(content.stories.quests)
    quests[#quests + 1] = q
    set(content.stories, "quests", quests)
    stand(d.giver, at, { quest = q, stays = d.giver.stays ~= false })
  end

  -- main.lua says what it wants, then all of it is made ---------------------------------------------------------------
  if not content.statuses then set(content, "statuses", {}) end
  if not content.stories then set(content, "stories", { people = {}, quests = {} }) end
  -- A resource pack only has resources.lua, which is read and never run
  local resources = Packs.read(id, "resources.lua")
  if resources then
    local fine, t = pcall(Manifest.data, resources)
    if not fine then error("resources.lua: " .. tostring(t), 0) end
    mod.resources(t)
  end
  if not resources or Packs.read(id, "main.lua") then run(env, id, "main.lua", mod) end
  local byKind = {}
  for _, w in ipairs(wanted) do
    byKind[w.kind] = byKind[w.kind] or {}
    table.insert(byKind[w.kind], w)
  end
  for _, kind in ipairs({
    "status",
    "trait",
    "skill",
    "item",
    "equipment",
    "digimon",
    "resources",
    "change",
    "evolution",
    "encounter",
    "drop",
    "sell",
    "npc",
    "boss",
    "quest",
    "override",
    "on",
  }) do
    for _, w in ipairs(byKind[kind] or {}) do
      make[kind](w)
    end
  end
  ready = true
  if #wanted == 0 then add.note("main.lua adds nothing") end
end
