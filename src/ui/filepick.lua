-- The file dialog of the system. LÖVE 12 has one, and so has the browser; without it the player drops the file on the window.
local Web = require("src.web")
local F = {}

function F.available() return Web.on or love.window.showFileDialog ~= nil end

-- pattern: endings, "nds" or "sav;dsv". done(path) is called when a file was chosen, done(nil, why) when the dialog failed.
-- Returns false when there is no dialog here.
function F.open(title, name, pattern, done)
  if not F.available() then return false end
  if Web.on then Web.choose(pattern, done); return true end
  local ok = pcall(love.window.showFileDialog, "openfile", function(files, _, err)
    if files and files[1] then done(files[1]) elseif err then done(nil, tostring(err)) end
  end, { title = title, filters = { [name] = pattern }, multiselect = false, attachtowindow = true })
  return ok
end

-- Where to put a file. name: the one proposed. done(path) or done(nil, why) as above.
function F.save(title, kind, pattern, name, done)
  if not F.available() then return false end
  if Web.on then                                         -- done() writes it, then the browser downloads it
    local path = Web.place(name)
    done(path); Web.offer(path)
    return true
  end
  return (pcall(love.window.showFileDialog, "savefile", function(files, _, err)
    if files and files[1] then done(files[1]) elseif err then done(nil, tostring(err)) end
  end, { title = title, filters = { [kind] = pattern }, defaultname = name, attachtowindow = true }))
end

return F
