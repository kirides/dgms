-- Mods: additions to a game that change nothing for good. Those of the engine are folders data/mods/<id>/ with a mod.lua;
-- how to write one: data/mods/README.md. Those of others lie in mods/<id>/ of the save folder and get at the game only
-- through src/modding/api.lua: docs/modding.md. A mod only changes the tables of the loaded game, every change is written
-- down and taken back before the settings are applied anew, and what one mod has added the next one finds and adds to.
--   Names: whatever a mod adds is "<id of the mod>:<name>", in saves too, for the mods of the engine as for others. Its
--   number is only good while the game runs (src/modding/numbers.lua). The games have none from FIRST on.
--   Pictures and sounds come from another imported game, a guest. Their numbers there plus the bank of the guest are
--   the numbers here: content.fieldSprite(BANK + 5) is picture 5 of the first guest.
local Log = require("src.log")
local Lang = require("src.lang")
local Manifest = require("src.modding.manifest")
local Numbers = require("src.modding.numbers")
local Packs = require("src.modding.packs")
local Points = require("src.modding.points")
local T = Lang.text
local M = { FIRST = 10000, all = {} }
local BANK = 100000
local OWN = {} -- those of the engine, in the order they have at first

for i, path in ipairs(require("data.mods.init")) do
  OWN[i] = require(path)
  M.all[i] = OWN[i]
end

-- Order and checks ------------------------------------------------------------------------------------------------------

-- The order the player wants, a list of ids; those that are not in it come last. src/settings.lua keeps it
M.order = {}

-- Puts M.all into the order that is wanted. A later mod can add to what an earlier one brought, and has the last word.
function M.arrange()
  local at, now = {}, {}
  for i, id in ipairs(M.order) do
    at[id] = at[id] or i
  end
  for i, mod in ipairs(M.all) do
    now[mod] = (at[mod.id] or #M.order + 1) * 10000 + i
  end
  table.sort(M.all, function(a, b) return now[a] < now[b] end)
end

-- Looks which mods there are on this device; again after one was installed or deleted
function M.scan()
  M.all = {}
  local taken = {}
  for i, mod in ipairs(OWN) do
    M.all[i], taken[mod.id] = mod, true
  end
  for _, mod in ipairs(Packs.list()) do
    if taken[mod.id] then mod.broken = T("mods.taken", mod.id) end
    M.all[#M.all + 1] = mod
  end
  M.arrange()
end

function M.own(id)
  for _, mod in ipairs(OWN) do
    if mod.id == id then return true end
  end
  return false
end

function M.find(id)
  for _, mod in ipairs(M.all) do
    if mod.id == id then return mod end
  end
end

local function place(id)
  for i, mod in ipairs(M.all) do
    if mod.id == id then return i end
  end
end

-- One place earlier (-1) or later (1) among the mods of a game. Returns whether it moved.
function M.move(mod, by, game)
  local list = M.list(game)
  for i, other in ipairs(list) do
    if other == mod and list[i + by] then
      local a, b = place(mod.id), place(list[i + by].id)
      table.insert(M.all, b, table.remove(M.all, a))
      M.order = {}
      for k, m in ipairs(M.all) do
        M.order[k] = m.id
      end
      return true
    end
  end
  return false
end

-- Puts every mod behind those it needs or wants before it, and leaves the rest as it is. Returns whether that changed
-- anything; mods that ask for each other in a circle stay where they are.
function M.sort()
  local first = {} -- [mod] = those that come before it
  for _, mod in ipairs(M.all) do
    first[mod] = first[mod] or {}
    for _, l in ipairs({ mod.requires or {}, mod.after or {} }) do
      for _, o in ipairs(l) do
        local other = M.find(o.id)
        if other then first[mod][other] = true end
      end
    end
    for _, o in ipairs(mod.before or {}) do
      local other = M.find(o.id)
      if other then
        first[other] = first[other] or {}
        first[other][mod] = true
      end
    end
  end
  local out, done, visits = {}, {}, {}
  local function put(mod)
    if done[mod] or visits[mod] then return end
    visits[mod] = true
    for _, other in ipairs(M.all) do
      if first[mod][other] then put(other) end
    end
    done[mod], out[#out + 1] = true, mod
  end
  for _, mod in ipairs(M.all) do
    put(mod)
  end
  local changed = false
  for i, mod in ipairs(out) do
    changed = changed or M.all[i] ~= mod
  end
  M.all, M.order = out, {}
  for i, mod in ipairs(out) do
    M.order[i] = mod.id
  end
  return changed
end

-- What speaks against a mod as things are, before it is tried: { { text, bad = true when it cannot run }, ... }
function M.issues(mod, game)
  local out = {}
  local function say(bad, ...) out[#out + 1] = { text = T(...), bad = bad } end
  if mod.broken then return { { text = mod.broken, bad = true } } end
  if mod.tooNew then say(true, "mods.toonew") end
  local at = place(mod.id) or 0
  local function here(other)
    for _, m in ipairs(M.list(game)) do
      if m == other then return true end
    end
    return false
  end
  local function name(o) return M.find(o.id) and M.title(M.find(o.id)) or o.id end
  for _, o in ipairs(mod.requires or {}) do
    local other = M.find(o.id)
    if not other or not here(other) then
      say(true, "mods.wantsmod", name(o))
    elseif not M.on(other) then
      say(true, "mods.wantson", name(o))
    elseif o.version and other.external and Manifest.older(other.version, o.version) then
      say(true, "mods.wantsversion", name(o), o.version, other.version or "?")
    elseif place(o.id) > at then
      say(true, "mods.wantsfirst", name(o))
    end
  end
  for _, o in ipairs(mod.after or {}) do
    local other = M.find(o.id)
    if other and M.on(other) and place(o.id) > at then say(false, "mods.shouldlater", name(o)) end
  end
  for _, o in ipairs(mod.before or {}) do
    local other = M.find(o.id)
    if other and M.on(other) and place(o.id) < at then say(false, "mods.shouldearlier", name(o)) end
  end
  for _, other in ipairs(M.list(game)) do
    local against = false
    for _, o in ipairs(mod.conflicts or {}) do
      against = against or o.id == other.id
    end
    for _, o in ipairs(other.conflicts or {}) do
      against = against or o.id == mod.id
    end
    if against and other ~= mod and M.on(other) then say(true, "mods.conflict", M.title(other)) end
  end
  for _, text in ipairs(mod.problems or {}) do
    out[#out + 1] = { text = text }
  end
  return out
end

-- All that is to be said about a mod, after it was tried with this content, too: { { text, bad }, ... }
function M.report(mod, content, game)
  local out = M.issues(mod, game)
  local bad = false
  for _, o in ipairs(out) do
    bad = bad or o.bad
  end
  if content and M.on(mod) then
    local why = content.modErrors and content.modErrors[mod.id]
    if why and not bad then table.insert(out, 1, { text = T("mods.failed", why), bad = true }) end
    for _, text in ipairs(content.modNotes and content.modNotes[mod.id] or {}) do
      out[#out + 1] = { text = text }
    end
  end
  return out
end

-- Which mod number n comes from, whether the mod is here or not; nil: the game itself, or nobody knows
function M.owner(n)
  if type(n) ~= "number" or n < M.FIRST then return nil end
  return Numbers.name(n) and Numbers.mod(Numbers.name(n))
end

-- Why something of a mod may be missing: "gone" (there is no such mod), "other" (it is not for this game), "off",
-- "source" (the game it takes from is not here), "failed", or "changed" (it is on, but no longer brings it)
function M.state(id, content)
  local mod = M.find(id)
  if not mod or mod.broken then return "gone" end
  local here = false
  for _, m in ipairs(M.list(content.game)) do
    here = here or m == mod
  end
  if not here then return "other" end
  if not M.on(mod) then return "off" end
  if not M.source(mod, content.game.id) then return "source" end
  return content.modErrors and content.modErrors[id] and "failed" or "changed"
end

-- ["<mod>"] or ["<mod>.<option>"] = true, false or a choice, where the player chose it; src/settings.lua keeps it
M.values = {}

-- What the player chose ------------------------------------------------------------------------------------------------

-- The mods for a game
function M.list(game)
  local out = {}
  for _, mod in ipairs(M.all) do
    for _, id in ipairs(type(mod.game) == "table" and mod.game or { mod.game }) do
      if id == game.id then out[#out + 1] = mod end
    end
  end
  return out
end

function M.on(mod) return M.values[mod.id] == true end

-- option: one of mod.options, { id, on = what it is at first }, or { id, choices = names } with the first one at first
function M.option(mod, option)
  local v = M.values[mod.id .. "." .. option.id]
  if option.choices then
    for _, c in ipairs(option.choices) do
      if c == v then return c end
    end
    return option.choices[1]
  end
  if type(v) ~= "boolean" then return option.on == true end
  return v
end

-- What an option is after one more press, and how what it is now is called
function M.next(mod, option)
  local now = M.option(mod, option)
  if not option.choices then return not now end
  for i, c in ipairs(option.choices) do
    if c == now then return option.choices[i % #option.choices + 1] end
  end
end
function M.choice(mod, option)
  local now = M.option(mod, option)
  if option.choices then
    if option.names then return Manifest.words(option.names[now]) end
    return T(("mod.%s.%s.%s"):format(mod.id, option.id, now))
  end
  return T(now and "choice.on" or "choice.off")
end

function M.title(mod) return mod.external and Manifest.words(mod.title) or T("mod." .. mod.id) end
function M.about(mod)
  if not mod.external then return T("mod." .. mod.id .. ".text") end
  return Manifest.words(mod.text) or ""
end
function M.optionTitle(mod, option)
  return option.title and Manifest.words(option.title) or T("mod." .. mod.id .. "." .. option.id)
end

function M.optionAbout(mod, option)
  if mod.external then return option.text and Manifest.words(option.text) or "" end
  return T("mod." .. mod.id .. "." .. option.id .. ".text")
end

local function game(id)
  for _, path in ipairs(require("data.games.init")) do
    local g = require(path)
    if g.id == id then return g end
  end
end

-- For tests: which guests there are, and how one is opened
function M.has(id) return require("src.library").state(game(id)) == "ready" end
function M.open(id) return require("src.library").guest(game(id)) end

-- The first of the games that the mod can take its things from, or nil and all of them. true: it needs none. running:
-- id of the game that is played
function M.source(mod, running)
  local names = {}
  for _, id in ipairs(mod.uses or {}) do -- those of others: every one, but for the game that runs
    if id ~= running and not M.has(id) then names[#names + 1] = game(id).title end
  end
  if #names > 0 then return nil, names end
  if not mod.from then return true end
  for i, id in ipairs(mod.from) do
    if M.has(id) then return id end
    names[i] = game(id).title
  end
  return nil, names
end

-- What belongs to a guest ---------------------------------------------------------------------------------------------

local function guestOf(content, number)
  local bank = math.floor(number / BANK)
  return content.guests[bank], number - bank * BANK
end

-- The functions of the content that give pictures, sounds and words also answer for what the guests brought.
local function join(content, set)
  local own = {
    sprite = content.sprite,
    fieldSprite = content.fieldSprite,
    menuSprite = content.menuSprite,
    skillText = content.skillText,
    sound = content.sound,
    fx = content.skillFx,
  }
  local function numbered(name)
    set(content, name, function(n)
      if not n or n < BANK then return own[name] and own[name](n) end
      local g, k = guestOf(content, n)
      return g.content[name] and g.content[name](k)
    end)
  end
  numbered("fieldSprite")
  numbered("menuSprite")
  set(content, "sprite", function(id)
    local from = id and content.species[id] and content.species[id].from
    if not from then return own.sprite and own.sprite(id) end
    local g, k = guestOf(content, from)
    return g.content.sprite(k)
  end)
  set(content, "skillText", function(id)
    local from = content.skills[id] and content.skills[id].from
    if not from then return own.skillText and own.skillText(id) end
    local g, k = guestOf(content, from)
    return Lang.guest(g.id, g.content.skillText, k)
  end)
  set(content, "sound", function()
    local archive = own.sound and own.sound()
    if not archive then return nil end
    return setmetatable({
      effect = function(n)
        if n < BANK then return archive.effect(n) end
        local g, k = guestOf(content, n)
        local theirs = g.content.sound and g.content.sound()
        local def = theirs and theirs.effect(k)
        if def then def.archive = theirs end
        return def
      end,
    }, { __index = archive })
  end)

  if not own.fx then return end
  local fx, lines = setmetatable({}, { __index = own.fx }), {}
  function fx.timeline(skill, party)
    local from = content.skills[skill] and content.skills[skill].from
    if not from then return own.fx.timeline(skill, party) end
    local key = from .. (party and "+" or "-")
    if lines[key] == nil then
      local g, k = guestOf(content, from)
      local line, first = g.content.skillFx and g.content.skillFx.timeline(k, party), from - k
      lines[key] = line and setmetatable({ shows = {}, effects = {} }, { __index = line }) or false
      for i, s in ipairs(line and line.shows or {}) do
        lines[key].shows[i] = setmetatable({ id = first + s.id }, { __index = s })
      end
      for i, e in ipairs(line and line.effects or {}) do
        lines[key].effects[i] = { at = e.at, n = first + e.n }
      end
    end
    return lines[key] or nil
  end
  for _, name in ipairs({ "sequence", "picture", "sprite" }) do
    fx[name] = function(id, n)
      if id < BANK then return own.fx[name](id, n) end
      local g, k = guestOf(content, id)
      return g.content.skillFx[name](k, n)
    end
  end
  set(content, "skillFx", fx)
end

-- Changing the content ------------------------------------------------------------------------------------------------

-- What a mod changes the content with. Nothing else may be changed.
local function tools(content, mod, set)
  local add = { content = content, mod = mod, set = set }

  -- Is this option of the mod on? With choices: which one it is
  function add.option(id)
    for _, o in ipairs(mod.options or {}) do
      if o.id == id then return M.option(mod, o) end
    end
    error("mod " .. mod.id .. " has no option " .. id, 0)
  end

  -- The content of the game the mod takes from, and the bank for its numbers. Do not change it.
  function add.guest(id)
    id = id or M.source(mod)
    for _, g in ipairs(content.guests) do
      if g.id == id then return g.content, g.bank end
    end
    local g = { id = id, content = M.open(id), bank = BANK * (#content.guests + 1), made = {} }
    content.guests[#content.guests + 1] = g
    return g.content, g.bank
  end

  -- The number of what this mod calls `name`, there or not. kind: "species", "skills" or "items"
  function add.number(kind, name) return Numbers.of(kind, mod.id .. ":" .. name) end

  -- Adds a thing with this name: make() returns it. Returns the thing and whether it is new; when this mod has added it
  -- already it stays. It is made once and kept while the game is open.
  function add.thing(kind, name, make)
    local id = add.number(kind, name)
    if content[kind][id] then return content[kind][id], false end
    local key = kind .. "/" .. id
    content.made[key] = content.made[key] or make()
    set(content[kind], id, content.made[key])
    return content.made[key], true
  end

  -- A digivolution { target, level, needs } of species `from`, unless it has one to that form already. Returns whether
  -- it is new.
  function add.evolution(from, e)
    local sp, out = content.species[from], {}
    for i, old in ipairs(sp.evolutions) do
      if old.target == e.target then return false end
      out[i] = old
    end
    out[#out + 1] = e
    set(sp, "evolutions", out)
    return true
  end

  -- What the mod keeps in the save: a table, which may be damaged or from another version
  function add.data(state) return require("src.modding.stories").data(state, mod.id).data end

  -- An item for the bag, the only one of this mod, a record as in src/rom/items.lua. Its words are mod.<id of the mod>.item and .item.text, in
  -- the language that is on. it.deed = { ask, can, go }: used on nobody in particular, only after a yes (src/ui/bag.lua)
  --   ask: id of the question; can(state) -> true, or false and why not; go(state) does it and returns what to say
  function add.item(name, it)
    local words = { name = "mod." .. mod.id .. ".item", text = "mod." .. mod.id .. ".item.text" }
    it.id = add.number("items", name)
    return add.thing("items", name, function()
      return setmetatable(it, { __index = function(_, k) return words[k] and T(words[k]) end })
    end)
  end

  -- Have f called at a point of the game, with what M.tell gets there; after those of the mods before:
  --   enemies(state, content, wild, enemies, rng)   a battle begins. `enemies` are fighters (St.newWild), and others may
  --     be put into the list: src/grown.lua makes them. wild: the group or story battle; wild.fixed = of the story,
  --     wild.mod = what a mod gave to Events:battle
  --   drawn(state, content, wild, enemies, rng)   the same when it is settled who fights. That can be long before the
  --     battle, or without one: with the mod "roaming" they walk about on the map until then
  --   day(state, content)   a day has passed on the farms
  --   place(state, content, field)   the player can walk about in a place: after arriving, and after each talk or scene
  --   walk(state, content, field)   the player has walked for a step, 60 a second; true: no random encounter comes of it
  --   calm(state, content, field)   true: no random encounter would come now. For a player who stands, where "walk" is not asked
  --   tick(state, content, field)   a field step, 60 a second, also while a scene plays (field.events.busy); true: another
  --     scene has come up, for example a battle (Field:meet)
  --   seen(state, content, field)   the player walks where wild ones live; true: a mod shows them on the map, so none come
  --     by chance
  --   areas(state, content, areas)   the travel gate opens; areas[i] = { k, name, ... }, `boss` shows a banner
  function add.hook(name, f)
    local hooks, list = {}, {}
    for k, v in pairs(content.hooks or {}) do
      hooks[k] = v
    end
    for i, g in ipairs(hooks[name] or {}) do
      list[i] = g
    end
    list[#list + 1], hooks[name] = f, list
    set(content, "hooks", hooks)
  end

  -- Something the player and the author should know, which stops nothing
  function add.note(text)
    local list = content.modNotes[mod.id] or {}
    if #list < 30 then list[#list + 1] = text end
    content.modNotes[mod.id] = list
    Log.warn("mod", "%s: %s", mod.id, text)
  end

  -- Have a function of the rules called through f, see src/modding/points.lua. One of a later mod is called first.
  function add.override(name, f)
    local all, list = {}, {}
    for k, v in pairs(content.overrides or {}) do
      all[k] = v
    end
    for i, o in ipairs(all[name] or {}) do
      list[i] = o
    end
    list[#list + 1], all[name] = { mod = mod.id, call = f, note = add.note }, list
    set(content, "overrides", all)
  end

  -- One more formation in the wild, as the lists `wild` in data/games/dwds/offline.lua
  function add.wild(list) require("src.offline").addFormations(content.modded, content, list) end
  return add
end

-- Calls what the mods that are on have for this point of the game; all of them, also when one returns true. Returns
-- whether one did.
function M.tell(content, name, ...)
  local yes = false
  for _, f in ipairs(content.hooks and content.hooks[name] or {}) do
    if f(...) then yes = true end
  end
  return yes
end

function M.undo(content)
  local done = content.modded or {}
  for i = #done, 1, -1 do
    local u = done[i]
    u[1][u[2]] = u[3]
  end
  content.modded, content.more, content.modError, content.modErrors, content.modNotes = nil, nil, nil, nil, nil
  Points.drop(content)
end

-- Why a mod of others is not even tried, or nil
local function refused(mod, content)
  for _, o in ipairs(mod.external and M.issues(mod, content.game) or {}) do
    if o.bad then return o.text end
  end
end

-- Applies the mods that are on, one after the other (M.arrange). One that can't be used changes nothing.
-- content.modErrors[id] says why, content.modNotes[id] what else there is to say; content.modError is the last error.
function M.apply(content)
  local done = {}
  content.modded, content.guests, content.made = done, content.guests or {}, content.made or {}
  content.modErrors, content.modNotes = {}, {}
  local function set(t, key, value)
    done[#done + 1] = { t, key, rawget(t, key) } -- not what stands behind it, such as the words of a language
    t[key] = value
  end
  for _, mod in ipairs(M.list(content.game)) do
    if M.on(mod) and M.source(mod, content.game.id) then
      local before, no = #done, refused(mod, content)
      local ok, why = pcall(function()
        if no then error(no, 0) end
        require(mod.external and "src.modding.api" or mod.run)(tools(content, mod, set))
      end)
      if not ok then
        while #done > before do
          local u = table.remove(done)
          u[1][u[2]] = u[3]
        end
        content.modError = tostring(why)
        content.modErrors[mod.id] = content.modError
        Log.warn("mod", "%s: %s", mod.id, tostring(why))
      end
    end
  end
  if #done > 0 and #content.guests > 0 then join(content, set) end
  if content.modArt then require("src.modding.art").join(content, set) end
  local stories = content.stories
  if stories and #stories.people > 0 then require("src.modding.stories").hooks(content, set) end
  Points.use(content)
  content.modTouched, content.more = nil, {}
  local listed = {}
  for _, u in ipairs(done) do -- as the mods brought them: the numbers say nothing about an order
    local id = u[2]
    if u[1] == content.species and id >= M.FIRST and content.species[id] and not listed[id] then
      listed[id], content.more[#content.more + 1] = true, id
    end
  end
end

function M.close(content)
  M.undo(content)
  for _, g in ipairs(content.guests or {}) do
    if g.content.close then g.content.close() end
  end
  content.guests, content.made = nil, nil
end

-- Saves ---------------------------------------------------------------------------------------------------------------

local LISTS = { "party", "reserve", "farm" }

-- The names of what is in a save and does not exist without a mod, or nil. For the original game, which knows none.
function M.used(data, content)
  local out = {}
  local function look(m)
    local foreign = m.id >= M.FIRST
    for _, id in pairs(m.forms or {}) do
      foreign = foreign or id >= M.FIRST
    end
    if foreign then out[#out + 1] = m.nick or m.name or content.species[m.id] and content.species[m.id].name or "?" end
  end
  for _, l in ipairs(LISTS) do
    for _, m in ipairs(data[l] or {}) do
      look(m)
    end
  end
  for _, a in ipairs(data.away or {}) do
    look(a)
  end
  return #out > 0 and out or nil
end

-- Makes a save fit the content: a Digimon that does not exist without its mod waits in data.away until the mod is on
-- again, and then comes back to the reserve or the farm. The same for forms it had earlier (m.lost). When nobody would be
-- left, somebody else comes for them, so that the game can go on.
local function standIn(away, content)
  local level, id = 1, nil
  for _, m in ipairs(away) do
    if m.level > level then level = m.level end
    for step = 6, 0, -1 do -- the nearest form of one of them that exists
      local form = type(m.forms) == "table" and m.forms[step]
      if not id and form and content.species[form] and content.species[form].base then id = form end
    end
  end
  for _, name in ipairs(content.game.starters or {}) do
    for i = 0, content.count - 1 do
      if not id and content.species[i] and content.species[i].name == name then id = i end
    end
  end
  local m = require("src.state").newMon(content, id or 0, level)
  if m.aptitude then m.aptitude = math.max(m.aptitude, level) end
  return m
end

function M.fit(data, content)
  local known = content.species
  local away, back = {}, {}
  for _, m in ipairs(data.away or {}) do
    table.insert(known[m.id] and back or away, m)
  end
  for _, l in ipairs(LISTS) do
    local stay = {}
    for _, m in ipairs(data[l] or {}) do
      if known[m.id] then
        stay[#stay + 1] = m
      else
        m.place, m.farm = nil, nil
        away[#away + 1] = m
      end
    end
    data[l] = stay
  end
  local size = require("data.rules").partySize
  for _, m in ipairs(back) do
    if #data.party + #data.reserve + #data.farm >= size.all then
      away[#away + 1] = m
    elseif #data.reserve < size.reserve then
      table.insert(data.reserve, m)
    else
      table.insert(data.farm, m)
    end
  end
  for _, l in ipairs({ "reserve", "farm" }) do
    if #data.party == 0 and data[l][1] then
      local m = table.remove(data[l], 1)
      m.farm = nil
      data.party[1] = m
    end
  end
  local ours = false -- nobody left because of a mod, not because the save is damaged
  for _, m in ipairs(away) do
    ours = ours or m.id >= M.FIRST
  end
  if #data.party == 0 and ours then data.party[1] = standIn(away, content) end
  data.away = #away > 0 and away or nil
  for _, l in ipairs(LISTS) do
    for _, m in ipairs(data[l]) do
      local lost = {}
      if m.lost then m.forms = m.forms or {} end
      for step, id in pairs(m.forms or {}) do
        if not known[id] then lost[step] = id end
      end
      for step, id in pairs(m.lost or {}) do
        if not known[id] then
          lost[step] = lost[step] or id
        elseif m.forms and not m.forms[step] then
          m.forms[step] = id
        end
      end
      for step in pairs(lost) do
        m.forms[step] = nil
      end
      m.lost = next(lost) and lost or nil
    end
  end
end

return M
