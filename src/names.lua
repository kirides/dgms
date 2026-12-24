-- The official names of Digimon (Dukemon for Gallantmon), by the id of the text they stand in, like the languages of
-- src/lang.lua. data/names/official/<game>.txt holds two kinds of lines, made by tools/official_names.lua:
--   species/252/name = Dukemon                        the whole text is a name
--   msg/DigZknHelp/253 = Gallantmon > Dukemon; ...    names within a sentence: the word there > the official name
-- Translations keep the names as the English texts write them, so the lists fit every language.
local M = {}
local FILES = { dwds = "dwds", dawn = "dawn-dusk", dusk = "dawn-dusk", lostevo = "lostevo" }
local lists = {} -- by game: [id] = a name, or { { pattern, official name }, ... }

-- A name as a pattern that finds it as a whole word, also with the "s" of "Gallantmons Karte", which it captures. A
-- space in the name can be a line break of the sentence.
function M.pattern(name)
  local ending = name:match("%a$") and "(s?)%f[%A]" or "()"
  return "%f[%a]" .. name:gsub("%p", "%%%0"):gsub(" ", "%%s") .. ending
end

-- The names of a game. read(path) -> text or nil, parse(text) -> { [id] = text }
function M.of(game, read, parse)
  local list = lists[game]
  if not list then
    local text = FILES[game] and read("data/names/official/" .. FILES[game] .. ".txt")
    list = text and parse(text) or {}
    lists[game] = list
  end
  return list
end

local function swap(text, words)
  for _, w in ipairs(words) do
    text = text:gsub(w[1], function(s) return w[2] .. (s == "s" and s or "") end)
  end
  return text
end

function M.put(list, id, text)
  local new = list[id]
  if not new then return text end
  if type(new) == "string" then
    if not new:find(">", 1, true) then return new end
    local words = {}
    for old, official in new:gmatch("%s*([^>;]-)%s*>%s*([^;]-)%s*%f[;%z]") do
      words[#words + 1] = { M.pattern(old), official }
    end
    new = words
    list[id] = words
  end
  return swap(text, new)
end

return M
