-- The archives of Digimon Story: Lost Evolution (*.PAK): u32 number of files, "2.01", eight empty bytes, then 16 bytes
-- for each file: u32 place, u32 size, u32 stored size, u32 flags; the top bit of the flags: it is stored as it is, else
-- packed (src/rom/okumura.lua).
local okumura = require("src.rom.okumura")
local M = {}

-- r: a reader, at: where the archive begins. Returns { count, read(i) -> bytes or nil }.
function M.open(r, at)
  local pak = { count = r:u32(at) }
  assert(r:str(at + 4, 4) == "2.01", "not an archive")
  function pak.read(i)
    if i < 0 or i >= pak.count then return nil end
    local e = at + 16 + 16 * i
    local from, size, stored = at + r:u32(e), r:u32(e + 4), r:u32(e + 8)
    local s = r:str(from, stored)
    if r:u32(e + 12) >= 0x80000000 then return s end
    return okumura.expand(s, size)
  end
  return pak
end

return M
