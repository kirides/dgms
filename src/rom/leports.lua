-- The ports of Digimon Story: Lost Evolution, for the world map (src/ui/portmap.lua). M.read(main, cfg, text): main is a
-- reader of the program, cfg data/games/lostevo/ports.lua, text(i) -> text, id. Returns { ports = { [0] = { name, about,
-- x, y, picture, species } }, goals = { [place] = { x, y, second } } }.
local Words = require("src.rom.words")
local M = {}

local function line(s) return (Words.flat(s):gsub("  +", " ")) end

function M.read(main, cfg, text)
  local out = { cfg = cfg, ports = {}, goals = {}, words = {} }
  local most = 0
  for i = 0, cfg.count - 1 do
    local at, own = cfg.ports + 12 * i, cfg.sprites + 16 * i
    local place = main:s16(at)
    local p = cfg.places + 12 * place
    most = math.max(most, place)
    local port = { x = main:s16(own + 6), y = main:s16(own + 8), species = main:s16(p + 10) }
    local picture = main:s16(p + 2)
    if picture >= 0 then port.picture = cfg.screen.photo.sprite + picture end
    Words.put(port, "name", text(main:s16(at + 4)))
    Words.shaped(line, port, "about", text(main:s16(p)))
    out.ports[i] = port
  end
  for i = 0, most do
    local p = cfg.places + 12 * i
    out.goals[i] = { x = main:s16(p + 4), y = main:s16(p + 6), second = i >= cfg.quest }
  end
  for k, i in pairs(cfg.words) do
    Words.put(out.words, k, text(i))
  end
  return out
end

return M
