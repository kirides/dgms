-- Writes what a translated ROM of Lost Evolution has other pictures and letters for, as differences from the original
-- (src/rom/delta.lua):
--   lovec tools lang_pictures <original ROM> <translated ROM> <file>
-- lang/en/lostevo.pictures was made with it from the English translation.
local M = {}
local ARCHIVES =
  { "BG_NCGR", "BG_NCLR", "BG_NSCR", "FONT_NFTR", "SPR_NCBR", "SPR_NCER", "SPR_NCGR", "SPR_NCLR", "SPR_NANR" }

function M.main(args)
  assert(#args == 3, "lovec tools lang_pictures <original ROM> <translated ROM> <file>")
  local nds, lepak = require("src.rom.nds"), require("src.rom.lepak")
  local function open(path)
    local r = require("src.rom.romfile").file(assert(io.open(path, "rb")))
    local files = nds.files(r)
    return function(name) return lepak.open(r, files[name .. ".PAK"][1]) end
  end
  local original, translated, list = open(args[1]), open(args[2]), {}
  for _, name in ipairs(ARCHIVES) do
    local a, b = original(name), translated(name)
    for i = 0, a.count - 1 do
      local old, new = a.read(i), b.read(i)
      if old ~= new then list[#list + 1] = { name, i, old, new } end
    end
  end
  local bytes = love.data.compress("string", "gzip", require("src.rom.delta").pack(list), 9)
  local f = assert(io.open(args[3], "wb"))
  f:write(bytes)
  f:close()
  print(("%d files, %d bytes"):format(#list, #bytes))
end

return M
