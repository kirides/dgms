-- What the library (src/library.lua) keeps of a game, and how the engine content is made from it.
-- Store.parts(game): what is kept, in order: { name, version, label, write = function(content, out, step, rom) }.
--   content: what the reader of the game made from the ROM. out(path, bytes, more) writes a file of this part, more: adds to it; step(done) is
--     called now and
--   then with 0 to 1, so that the launcher can draw. Raise `version` when the engine needs more or other data than
--     older versions
--   wrote: the launcher then reads the ROM once more and makes only the parts that changed.
-- Store.open(game, open, guest, keep): the content; open(part, path) gives an open file, of LÖVE or of Lua, or nil.
--
-- The only part is a copy of the ROM. It stays in its file (src/rom/romfile.lua): a start reads the tables of the
-- program, everything else is read when it is needed. There is no index beside it, because measuring found nothing that
-- has to be searched for: files are found through the ROM's own list, folder by folder (src/rom/nds.lua), all else
-- through addresses (tests/check_store.lua has the times).
local T = require("src.lang").text
local Locate = require("src.rom.locate")
local Pack = require("src.rom.pack")
-- packed: the copy is kept in compressed blocks (src/rom/pack.lua). In a browser, where storage is short and all of it
-- is loaded at the start.
-- pieces: the ROM is copied piece by piece, never all of it in memory. On a PS Vita, which has little.
local Store = { packed = require("src.web").on, pieces = love ~= nil and love._os == "Vita" }

local PLACES = "places.txt" -- where the tables are in this ROM (src/rom/locate.lua)

local function name() return Store.packed and "game.pack" or "game.nds" end

function Store.parts()
  return {
    {
      name = "rom",
      version = 1,
      label = T("launch.copying"),
      write = function(content, out, step, rom)
        out(PLACES, Locate.write(content.places))
        if Store.packed then return out(name(), Pack.pack(rom, step)) end
        if type(rom) == "string" then return out(name(), rom) end
        local PIECE = 0x40000
        for at = 0, rom.n - 1, PIECE do
          out(name(), rom:str(at, math.min(PIECE, rom.n - at)), at > 0)
          step(at / rom.n)
        end
      end,
    },
  }
end

-- guest: for a mod of another game (Games.guest); keep(part, path, bytes): writes what had to be searched again, since the
-- copy is from an older version
function Store.open(game, open, guest, keep)
  local file = assert(open("rom", name()), T("launch.copymissing"))
  local rom = Store.packed and Pack.open(file) or require("src.rom.romfile").file(file)
  local list = open("rom", PLACES)
  local places = list and Locate.read(list:read(io.type(list) and "*a" or nil), game)
  if list then list:close() end
  local ok, content = pcall(require("src.games")[guest and "guest" or "load"], rom, places)
  if ok and content.game.id == game.id then
    if keep and not places then keep("rom", PLACES, Locate.write(content.places)) end
    return content
  end
  rom.close()
  error(ok and T("launch.copyother") or content, 0)
end

-- All bytes of the copy, or nil. open as above.
function Store.bytes(open)
  local file = open("rom", name())
  if not file then return nil end
  local rom = Store.packed and Pack.open(file) or require("src.rom.romfile").file(file)
  local s = rom:str(0, rom.n)
  rom.close()
  return s
end

return Store
