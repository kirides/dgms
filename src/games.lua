-- Finds the game a ROM belongs to and loads it with that game's reader.
local T = require("src.lang").text
local Lang = require("src.lang")
local Offline = require("src.offline")
local Locate = require("src.rom.locate")
local Log = require("src.log")
local Mods = require("src.mods")
local Sense = require("src.rom.sense")
local M = {}

-- rom: its bytes, or a src/rom/romfile.lua. The last letter of a game code is the region. Another one than ours is no
-- reason to refuse a ROM: whether it fits is for the search and for what its data say (M.read).
function M.find(rom)
  local code, names =
    type(rom) == "string" and rom:sub(0x0D, 0x10) or type(rom) == "table" and rom:str(0x0C, 4) or "", {}
  for _, path in ipairs(require("data.games.init")) do
    local game = require(path)
    for _, c in ipairs(game.codes) do
      if #code == 4 and c:sub(1, 3) == code:sub(1, 3) then return game end
    end
    names[#names + 1] = game.title
  end
  error(T("launch.unsupported", code:gsub("[^%w]", "?"), table.concat(names, ", ")), 0)
end

-- Names of what makes no sense in the content of a ROM that is not a known one, nil when all is well
function M.senseless(game, content)
  local list, all = Sense.check(content), {}
  for i, c in ipairs(list) do
    all[i] = ("%s %d of %d"):format(c.what, c.wrong, c.all)
  end
  Log.info("import", "%s: makes no sense: %s", game.id, table.concat(all, ", "))
  local odd = Sense.odd(list)
  return #odd > 0 and table.concat(odd, ", ") or nil
end

-- What the reader of the game makes of the ROM. places: what Locate.find said about it before, else it looks now
function M.read(rom, game, places)
  places = places or Locate.find(rom, game)
  local fine, content = pcall(require(game.reader).load, rom, Locate.fit(game, places))
  if not places.known then -- a table that is not what it is taken for may also stop the reader
    local odd = fine and M.senseless(game, content) or not fine and tostring(content)
    if odd then error(T("launch.odd", game.title, odd), 0) end
  elseif not fine then
    error(content, 0)
  end
  content.places = places
  return content
end

function M.load(rom, places)
  local game = M.find(rom)
  Lang.begin(game)
  local content = M.read(rom, game, places)
  local close = type(rom) == "table" and rom.close or nil
  function content.close() -- lets go of the files; the content is of no use afterwards
    Mods.close(content)
    if close then close() end
  end
  M.adjust(content)
  return content
end

-- Makes the content what the settings say: the fixes, and the mods on top. Again whenever one of them changes.
function M.adjust(content)
  Mods.undo(content)
  Offline.apply(content)
  Mods.apply(content)
end

-- The content of a game as the ROM has it, for a mod that takes something from it while another game is played
function M.guest(rom, places)
  local game = M.find(rom)
  local content = Lang.guest(game.id, function() return M.read(rom, game, places) end)
  content.close = type(rom) == "table" and rom.close or nil
  return content
end

return M
