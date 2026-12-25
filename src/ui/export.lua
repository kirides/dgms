-- Hands a file to the player: asks where to put it. Where there is no dialog it goes to exports/ in the save folder,
-- and that is shown.
local Pick = require("src.ui.filepick")
local Library = require("src.library")
local E = {}

-- ending: of the file; title, kind: what the dialog and the kind of file are called; tell.done(where), tell.failed(why)
function E.put(bytes, name, ending, title, kind, tell)
  local ok = Pick.save(title, kind, ending, name, function(path, why)
    if not path then return tell.failed(tostring(why)) end
    if Pick.isPath(path) and not path:match("%.[%w]+$") then path = path .. "." .. ending end
    local fine, wrong = Library.writeFile(path, bytes)
    if fine then
      tell.done(path:match("[^/\\]+$") or path)
    else
      tell.failed(tostring(wrong))
    end
  end)
  if ok then return end
  local fs = love.filesystem
  fs.createDirectory("exports")
  local fine, wrong = fs.write("exports/" .. name, bytes)
  if not fine then return tell.failed(tostring(wrong)) end
  tell.done(fs.getSaveDirectory() .. "/exports/" .. name)
  pcall(love.system.openURL, "file://" .. fs.getSaveDirectory() .. "/exports")
end

return E
