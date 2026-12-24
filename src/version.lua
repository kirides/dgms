-- Which version this is, and what has changed in each (data/versions.lua).
local Lang = require("src.lang")
local V = { list = require("data.versions") }

-- When this package was made, "2026.12.24-1045"; nil in a checkout, which has no version.txt
function V.now()
  local text = love.filesystem.read("version.txt")
  return text and text:match("^%s*(%C+)")
end

-- What has changed in an entry of the list, one text each
function V.changes(entry)
  local out = {}
  while Lang.has(("history.%s.%d"):format(entry.id, #out + 1)) do
    out[#out + 1] = Lang.text(("history.%s.%d"):format(entry.id, #out + 1))
  end
  return out
end

return V
