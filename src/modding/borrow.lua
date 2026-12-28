-- Pictures that are in a game already, for mods without own files: mod.games.dusk.npc_sprite(12) is one that stands about
-- in Dusk, whichever game is played. A game other than the one that runs has to be named in mod.lua, uses = { "dusk" },
-- and be imported. What these functions return is a picture { borrowed = kind of art, make = function() -> the picture
-- as the readers give it, like = its number when it is of the running game, tint }, and only good for places that take
-- pictures. See docs/modding.md.
local Lang = require("src.lang")
local L = {}
local NAMES = { dwds = "Digimon World DS", dawn = "Dawn", dusk = "Dusk", lostevo = "Lost Evolution" }

-- Number of a name in a list of a game, or the number itself when there is such a thing
local function find(list, v)
  if type(v) == "number" then return list and list[v] and v or nil end
  local best
  for id, t in pairs(list or {}) do
    local same = type(t) == "table" and (Lang.original(t, "name") == v or t.name == v)
    if same and type(id) == "number" and (not best or id < best) then best = id end
  end
  return best
end

-- content: of that game; own: is it the one that runs?
local function game(name, content, own)
  local g = {}
  local function fail(text, ...) error(name .. ": " .. text:format(...), 0) end
  local function picture(kind, give, number, what, tint)
    local f = content[give]
    local ok, there = pcall(f or function() end, number)
    if not ok or not there then fail("there is no %s %s", what, tostring(number)) end
    if tint ~= nil and type(tint) ~= "table" then fail("a tint is a table") end
    -- not the function of now when it is called: later ones answer for mods, too
    return { borrowed = kind, make = function() return f(number) end, like = own and number or nil, tint = tint }
  end
  local function digimon(v)
    local id = find(content.species, v)
    if not id then fail("there is no Digimon %s", tostring(v)) end
    return id, content.species[id]
  end
  -- Somebody who walks about, by the number of the sprite
  function g.npc_sprite(n, tint) return picture("walkers", "fieldSprite", n, "sprite", tint) end
  -- A Digimon on the map, in battle, and its portrait; by name or number
  function g.digimon_sprite(v, tint)
    local id, sp = digimon(v)
    if not sp.walker then fail("%s has no sprite for the map", sp.name or id) end
    return picture("walkers", "fieldSprite", sp.walker, "sprite", tint)
  end
  function g.battle_sprite(v, tint) return picture("figures", "sprite", (digimon(v)), "battle sprite", tint) end
  function g.portrait(v, tint)
    local id, sp = digimon(v)
    if not sp.face then fail("%s has no portrait", sp.name or id) end
    return picture("faces", "menuSprite", sp.face, "portrait", tint)
  end
  -- A portrait by the number of the picture, for people
  function g.npc_portrait(n, tint) return picture("faces", "menuSprite", n, "portrait", tint) end
  function g.item_icon(v, tint)
    local id = find(content.items, v)
    if not id then fail("there is no item %s", tostring(v)) end
    return picture("icons", "itemIcon", id, "icon", tint)
  end
  -- All a Digimon has, for `look` of mod.digimon, mod.npc and mod.boss
  function g.digimon(v, tint)
    local out = { bundle = true, picture = g.battle_sprite(v, tint), walker = g.digimon_sprite(v, tint) }
    local _, sp = digimon(v)
    if sp.face then out.face = g.portrait(v, tint) end
    return out
  end
  return g
end

-- mod.games: each is opened when it is first asked for. guest(id) -> its content
function L.new(content, uses, guest)
  local made = {}
  return setmetatable({}, {
    __index = function(_, id)
      if made[id] then return made[id] end
      if not NAMES[id] then error("mod.games has dwds, dawn, dusk and lostevo, not " .. tostring(id), 0) end
      local own = content.game.id == id
      local named = own
      for _, u in ipairs(uses or {}) do
        named = named or u == id
      end
      if not named then error(('mod.games.%s: write uses = { "%s" } in mod.lua'):format(id, id), 0) end
      made[id] = game(NAMES[id], own and content or guest(id), own)
      return made[id]
    end,
    __newindex = function() error("mod.games cannot be changed", 2) end,
    __metatable = false,
  })
end

return L
