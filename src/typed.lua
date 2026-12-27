-- Names that somebody typed, in the letters of Digimon Story: Lost Evolution: its keyboard writes wide ones, while those
-- that are left of the name it suggested stay narrow, and the fonts of the game have other pictures for both. Every page
-- with a font of the game shows them like that; other fonts get them back with plain(). In the state they are narrow:
-- `kept` of a Digimon and `nameKept` of the player are how many letters were left of the suggestion.
local M = {}
local made = {} -- [name with wide letters] = the same with narrow ones

-- Does the game have two kinds of letters?
local function has(content) return content and content.game and content.game.heroNames end
M.has = has

-- All letters and digits as the wide ones. A text with letters that the game lacks stays as it is: it is shown in
-- another font.
function M.broad(s)
  s = tostring(s)
  if s:find("[\128-\255]") then return s end
  return (
    s:gsub("%w", function(c)
      local n = c:byte() - 32
      return "\239" .. string.char(0xbc + math.floor(n / 64), 0x80 + n % 64)
    end)
  )
end

-- How many letters both begin with: for names from before they were counted
function M.common(text, own)
  local n = 0
  while n < #text and text:byte(n + 1) == own:byte(n + 1) do
    n = n + 1
  end
  return require("utf8").len(text:sub(1, n)) or n
end

-- Is there room for another letter? The game counts bytes, of which a typed letter takes two and one that is left of
-- the suggestion a single one: "Agumon11111" is as long as a name of eight typed letters.
function M.room(text, kept, max)
  local n = require("utf8").len(text) or #text
  return 2 * n - kept + 2 <= 2 * max
end

-- A name of which the first `kept` letters are not typed
function M.letters(text, kept)
  local at = require("utf8").offset(text, kept + 1) or #text + 1
  local out = text:sub(1, at - 1) .. M.broad(text:sub(at))
  if out ~= text then made[out] = text end
  return out
end

-- How many letters of the name of a Digimon nobody typed
function M.kept(content, m)
  local own = content.species[m.called or m.id]
  if not m.nick then
    local name = m.name and M.unnamed(content, m) or own.name
    return require("utf8").len(name) or #name
  end
  return m.kept or M.common(m.nick, own and own.name or "")
end

-- The name it has as long as nobody gives it one: long ones are shorter in the memory of the game ("MKabuterimonR")
function M.unnamed(content, m)
  local s = has(content) and content.species[m.id]
  return s and s.short and m.name == s.name and s.short or m.name
end

function M.mon(content, m)
  if not has(content) or m.egg then return m.name end
  if not m.nick then return M.unnamed(content, m) end
  return M.letters(m.nick, M.kept(content, m))
end

-- The name of island i of the player
function M.farm(content, state, i)
  local Farm = require("src.farm")
  local f, name = state.farms[i], Farm.name(state, content, i)
  if not (has(content) and f.name) then return name end
  return M.letters(name, f.kept or M.common(name, Farm.name({ farms = { { type = f.type } } }, content, 1)))
end

-- What the keyboard suggests to the boy or to the girl
function M.suggested(content, girl)
  local names = has(content)
  return names and girl and names.girl or content.game.playerName
end

function M.player(content, state)
  local hero = content.game.maps and content.game.maps.hero
  local own = M.suggested(content, hero and hero.girlFlag and state.flags[hero.girlFlag])
  if not (has(content) and state.name) then return state.name or own end
  return M.letters(state.name, state.nameKept or M.common(state.name, own))
end

-- A text for a font that is not one of the game
function M.plain(text)
  if not text or not text:find("\239[\188\189]") then return text end
  for wide, narrow in pairs(made) do
    local from, to = text:find(wide, 1, true)
    while from do
      text = text:sub(1, from - 1) .. narrow .. text:sub(to + 1)
      from, to = text:find(wide, from + #narrow, true)
    end
  end
  return text
end

return M
