-- Themes of the UI. A theme is a file data/themes/<id>.lua with its colours (`skin` changes those of data/ui/skin.lua)
-- and the name of a module in src/ui/look/ that draws the pieces of the screens its own way. "classic" has neither: the
-- menus of the game that runs, with its own colours (game.skin) and the parts of its ROM. What a look may have is
-- listed in src/ui/look/README.md. apply(colours, changes) alters the table itself, since the screens hold on to it;
-- the next call begins with the original again.
local M = {}
local kept = setmetatable({}, { __mode = "k" })

-- In the order of the settings; { id, id of its name in lang/ }
M.list = { { "classic", "theme.classic" }, { "cyber", "theme.cyber" }, { "stranger", "theme.stranger" } }

local function copy(t)
  if type(t) ~= "table" then return t end
  local out = {}
  for k, v in pairs(t) do
    out[k] = copy(v)
  end
  return out
end

-- a colour or list is taken as a whole, a table with names is gone through
local function merge(to, from)
  for k, v in pairs(from) do
    if type(v) == "table" and v[1] == nil and type(to[k]) == "table" then
      merge(to[k], v)
    else
      to[k] = copy(v)
    end
  end
end

-- LuaJIT makes many pieces of code of functions that call themselves, and each costs a Vita more than all the copying
if jit then
  jit.off(copy)
  jit.off(merge)
end

-- The original colours with changes, as a table of its own
function M.colours(colours, changes)
  local out = copy(kept[colours] or colours)
  merge(out, changes or {})
  return out
end

function M.apply(colours, changes)
  kept[colours] = kept[colours] or copy(colours)
  local new = M.colours(colours, changes)
  for k in pairs(colours) do
    colours[k] = nil
  end
  for k, v in pairs(new) do
    colours[k] = v
  end
  return colours
end

-- The file of a theme, nil for "classic"
function M.get(id)
  id = id or require("src.settings").theme
  return id ~= "classic" and require("data.themes." .. id) or nil
end

-- The module that draws, nil for "classic"
function M.look()
  local t = M.get()
  return t and require("src.ui.look." .. t.look) or nil
end

return M
