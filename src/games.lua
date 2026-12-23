-- Finds the game a ROM belongs to and loads it with that game's reader.
local T = require("src.lang").text
local Lang = require("src.lang")
local M = {}

-- rom: its bytes, or a src/rom/romfile.lua
function M.find(rom)
  local code, names = type(rom) == "string" and rom:sub(0x0D, 0x10) or type(rom) == "table" and rom:str(0x0C, 4) or "", {}
  for _, path in ipairs(require("data.games.init")) do
    local game = require(path)
    for _, c in ipairs(game.codes) do if c == code then return game end end
    names[#names + 1] = game.title
  end
  error(T("launch.unsupported", code:gsub("[^%w]", "?"), table.concat(names, ", ")), 0)
end

function M.load(rom)
  local game = M.find(rom)
  Lang.begin(game)
  local content = require(game.reader).load(rom, game)
  content.close = type(rom) == "table" and rom.close or nil       -- lets go of the file; the content is of no use afterwards
  return content
end

return M
