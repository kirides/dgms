-- Mods: additions to a game that change nothing for good. Each is a folder data/mods/<id>/ with a mod.lua; how to write
-- one: data/mods/README.md. A mod only changes the tables of the loaded game, every change is written down and taken
-- back before the settings are applied anew, and what one mod has added the next one finds and adds to.
--   Numbers: a Digimon or skill that a mod adds gets one from FIRST on. It belongs to the Digimon, not to the mod, so
--   that saves stay good and two mods that bring the same one share it.
--   Pictures and sounds come from another imported game, a guest. Their numbers there plus the bank of the guest are
--   the numbers here: content.fieldSprite(BANK + 5) is picture 5 of the first guest.
local Log = require("src.log")
local Lang = require("src.lang")
local T = Lang.text
local M = { FIRST = 10000, all = {} }
local BANK = 100000

for i, path in ipairs(require("data.mods.init")) do
  M.all[i] = require(path)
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
  if option.choices then return T(("mod.%s.%s.%s"):format(mod.id, option.id, now)) end
  return T(now and "choice.on" or "choice.off")
end

function M.title(mod) return T("mod." .. mod.id) end

local function game(id)
  for _, path in ipairs(require("data.games.init")) do
    local g = require(path)
    if g.id == id then return g end
  end
end

-- For tests: which guests there are, and how one is opened
function M.has(id) return require("src.library").state(game(id)) == "ready" end
function M.open(id) return require("src.library").guest(game(id)) end

-- The first of the games that the mod can take its things from, or nil and all of them. true: it needs none
function M.source(mod)
  if not mod.from then return true end
  local names = {}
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
  function add.guest()
    local id = M.source(mod)
    for _, g in ipairs(content.guests) do
      if g.id == id then return g.content, g.bank end
    end
    local g = { id = id, content = M.open(id), bank = BANK * (#content.guests + 1), made = {} }
    content.guests[#content.guests + 1] = g
    return g.content, g.bank
  end

  -- Species or skill `id` of the kind "species" or "skills": the one that is there already, whoever added it, else what
  -- make() returns. Also returns whether it is new. It is made once and kept while the game is open.
  function add.thing(kind, id, make)
    if content[kind][id] then return content[kind][id], false end
    local key = mod.id .. "/" .. kind .. "/" .. id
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

  -- Item `id` for the bag, a record as in src/rom/items.lua. Its words are mod.<id of the mod>.item and .item.text, in
  -- the language that is on. it.deed = { ask, can, go }: used on nobody in particular, only after a yes (src/ui/bag.lua)
  --   ask: id of the question; can(state) -> true, or false and why not; go(state) does it and returns what to say
  function add.item(id, it)
    local words = { name = "mod." .. mod.id .. ".item", text = "mod." .. mod.id .. ".item.text" }
    it.id = id
    return add.thing("items", id, function()
      return setmetatable(it, { __index = function(_, k) return words[k] and T(words[k]) end })
    end)
  end

  -- Have f called at a point of the game, with what M.tell gets there; after those of the mods before:
  --   enemies(state, content, wild, enemies, rng)   a battle begins. `enemies` are fighters (St.newWild), and others may
  --     be put into the list: src/grown.lua makes them. wild: the group or story battle; wild.fixed = of the story,
  --     wild.mod = what a mod gave to Events:battle
  --   day(state, content)   a day has passed on the farms
  --   place(state, content, field)   the player can walk about in a place: after arriving, and after each talk or scene
  --   walk(state, content, field)   the player has walked for a step, 60 a second; true: no random encounter comes of it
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
  content.modded, content.more, content.modError = nil, nil, nil
end

-- Applies the mods that are on, in the order of data/mods/init.lua. One that can't be used changes nothing.
function M.apply(content)
  local done = {}
  content.modded, content.guests, content.made = done, content.guests or {}, content.made or {}
  local function set(t, key, value)
    done[#done + 1] = { t, key, t[key] }
    t[key] = value
  end
  for _, mod in ipairs(M.list(content.game)) do
    if M.on(mod) and M.source(mod) then
      local before = #done
      local ok, why = pcall(function() require(mod.run)(tools(content, mod, set)) end)
      if not ok then
        while #done > before do
          local u = table.remove(done)
          u[1][u[2]] = u[3]
        end
        content.modError = tostring(why)
        Log.warn("mod", "%s: %s", mod.id, tostring(why))
      end
    end
  end
  if #done > 0 and #content.guests > 0 then join(content, set) end
  content.more = {}
  for id in pairs(content.species) do
    if id >= M.FIRST then content.more[#content.more + 1] = id end
  end
  table.sort(content.more)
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
-- again, and then comes back to the reserve or the farm. The same for forms it had earlier (m.lost). Raises an error
-- when nobody would be left.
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
  if #data.party == 0 and #away > 0 then error(T("mods.nobody"), 0) end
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
