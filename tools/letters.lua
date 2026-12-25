-- Makes data/games/<id>/letters.lua: checksums of the pictures of all letters in the talk font of ROMs whose codes mean
-- what the game says, for src/langrom.lua. Several ROMs of a game add up:
--   luajit tools/letters.lua <ROM> [<ROM> ...]
package.path = "./?.lua;" .. package.path
local R = require("src.langrom")
local Locate = require("src.rom.locate")
local rows, seen, id, count = {}, {}, nil, 0
for _, path in ipairs(arg) do
  local rom = require("src.rom.romfile").file(assert(io.open(path, "rb")))
  local game = require("src.games").find(rom)
  assert(not id or id == game.id, "ROMs of one game")
  id = game.id
  if not game.charset then game = setmetatable({ decode = require("src.rom.shiftjis").decode }, { __index = game }) end
  local content = require(game.reader).load(rom, Locate.fit(game, Locate.find(rom, game)))
  local font = content.battleParts.font(game.classic.fonts.text)
  for letter, cell in pairs(font.code) do
    -- a picture made by src/rom/font.lua is not one of the ROM
    local sum = cell < font.given and not font.made[cell] and letter:find("%S") and R.picture(font, cell)
    local row = sum and sum .. " " .. letter
    if row and not seen[row] then
      seen[row], rows[#rows + 1], count = true, row, count + 1
    end
  end
end
table.sort(rows)
local lines = {}
for i = 1, #rows, 9 do
  lines[#lines + 1] = table.concat(rows, " ", i, math.min(i + 8, #rows))
end
local out = "data/games/" .. id .. "/letters.lua"
local f = assert(io.open(out, "wb"))
f:write("-- Made by tools/letters.lua: checksum of its picture in the talk font, letter. For src/langrom.lua.\n")
f:write("return [==[\n" .. table.concat(lines, "\n") .. "\n]==]\n")
f:close()
print(out, count)
