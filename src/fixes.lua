-- Mistakes of the original games that the engine puts right, each of them a choice in the menu (page with the
-- settings), on at first. Which ones a game has is in its game.lua: fixes = { { id, item = an example, species or
-- skills = examples }, ... }. Title and description are in lang/: fix.<id>, fix.<id>.text. What the fixes "wild", "routes" and
-- "gates" do is in src/offline.lua. Everything else that differs from what one expects stays as in the original.
local T = require("src.lang").text
local F = { off = {} } -- off["dawn.gear"] = true: as in the original. src/settings.lua keeps it

local function find(game, id)
  for _, f in ipairs(game and game.fixes or {}) do
    if f.id == id then return f end
  end
end

local function key(game, id) return game.id .. "." .. id end

function F.has(game, id) return find(game, id) ~= nil end

-- Is it put right? No in a game that has no such mistake.
function F.on(game, id) return find(game, id) ~= nil and not F.off[key(game, id)] end
function F.set(game, id, on) F.off[key(game, id)] = not on or nil end

function F.title(f) return T("fix." .. f.id) end

-- What a fight has to know: src/combat.lua C.use
function F.fight(game) return { ko = F.on(game, "ko"), resist = F.on(game, "resist") } end

-- What it is about, with an example from the game that is loaded
function F.describe(content, f)
  local it, names = f.item and content.items and content.items[f.item], {}
  if it and it.named then
    local function first(resist)
      for e = 1, #content.game.elements do
        if resist[e] then return content.game.elements[e], resist[e] end
      end
    end
    local says, n = first(it.named)
    return T("fix." .. f.id .. ".text", it.name, says or "?", n or 0, first(it.resist) or "?")
  end
  local from = f.skills and content.skills or content.species
  for i, id in ipairs(f.skills or f.species or {}) do
    names[i] = from and from[id] and from[id].name or "?"
  end
  return T("fix." .. f.id .. ".text", names[1] or "?", names[2] or "?")
end

return F
