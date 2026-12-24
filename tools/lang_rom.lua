-- Writes the texts of a ROM as a file of a language (lang/README.md), to begin a translation with or to take over one
-- that is in a patched ROM:
--   lovec tools lang_rom <ROM> <file>
-- lang/en/lostevo-texts.txt was made with it from the English translation of Lost Evolution. Only for games whose
-- reader tells ids with content.words.messages().
local M = {}

-- Lines with which the makers counted how many letters fit, in texts nobody was to see
local function measure(line) return line:find("23456789", 1, true) or line:find("２３４５６７８９", 1, true) end

function M.clean(s)
  local out = {}
  for line in (s:gsub("\r", "") .. "\n"):gmatch("(.-)\n") do
    if not measure(line) then out[#out + 1] = (line:gsub("%s+$", "")) end
  end
  return (table.concat(out, "\n"):gsub("^%s+", ""):gsub("%s+$", ""))
end

-- messages: { { file, how many, read(i) -> text, id }, ... }. Returns { [id] = text } without the empty ones.
function M.texts(messages)
  local out = {}
  for _, m in ipairs(messages) do
    for i = 0, m[2] - 1 do
      local text, id = m[3](i)
      text = M.clean(text)
      if id and text ~= "" then out[id] = text end
    end
  end
  return out
end

function M.main(args)
  assert(#args == 2, "lovec tools lang_rom <ROM> <file>")
  local rom = require("src.rom.romfile").file(assert(io.open(args[1], "rb")))
  local texts = M.texts(require("src.games").load(rom).words.messages())
  local f = assert(io.open(args[2], "wb"))
  f:write(require("tools.lang_import").write(texts))
  f:close()
end

return M
