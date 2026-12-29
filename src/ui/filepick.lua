-- The file dialog of the system. LÖVE 12 has one, and so has the browser; without it the player drops the file on the
-- window. The PS Vita has neither: there the player copies files into a folder, and the launcher lists them.
local Web = require("src.web")
local F = {}

-- Android picks files by their kind, not by their ending, and has no kind for .nds: a filter would grey them out.
local function filters(name, pattern) return { [name] = love._os == "Android" and "*" or pattern } end

-- Android gives an address (content://...) instead of a path. It has no ending and none may be added.
function F.isPath(path) return not path:match("^content://") end

-- The files with such endings in that folder, { { name, path }, ... } by name, and the folder as the player sees it. nil
-- where files are chosen another way. pattern as for F.open.
local INBOX = "import"
function F.inbox(pattern)
  if love._os ~= "Vita" then return nil end
  local fs, out = love.filesystem, {}
  fs.createDirectory(INBOX)
  local folder = fs.getSaveDirectory() .. "/" .. INBOX .. "/"
  for _, name in ipairs(fs.getDirectoryItems(INBOX)) do
    local ending = name:lower():match("%.(%w+)$")
    if ending and (";" .. pattern .. ";"):find(";" .. ending .. ";", 1, true) then
      out[#out + 1] = { name = name, path = folder .. name }
    end
  end
  table.sort(out, function(a, b) return a.name < b.name end)
  return out, folder
end

function F.available() return Web.on or love.window.showFileDialog ~= nil end

-- pattern: endings, "nds" or "sav;dsv". done(path) is called when a file was chosen, done(nil, why) when the dialog
-- failed. Returns false when there is no dialog here.
function F.open(title, name, pattern, done)
  if not F.available() then return false end
  if Web.on then
    Web.choose(pattern, done)
    return true
  end
  local ok = pcall(love.window.showFileDialog, "openfile", function(files, _, err)
    if files and files[1] then
      done(files[1])
    elseif err then
      done(nil, tostring(err))
    end
  end, { title = title, filters = filters(name, pattern), multiselect = false, attachtowindow = true })
  return ok
end

-- A folder: done(path) or done(nil, why) as above. Android has no such dialog.
function F.folder(title, done)
  if Web.on or love._os == "Android" or not love.window.showFileDialog then return false end
  return (
    pcall(love.window.showFileDialog, "openfolder", function(folders, _, err)
      if folders and folders[1] then
        done(folders[1])
      elseif err then
        done(nil, tostring(err))
      end
    end, { title = title, multiselect = false, attachtowindow = true })
  )
end

-- Where to put a file. name: the one proposed. done(path) or done(nil, why) as above.
function F.save(title, kind, pattern, name, done)
  if not F.available() then return false end
  if Web.on then -- done() writes it, then the browser downloads it
    local path = Web.place(name)
    done(path)
    Web.offer(path)
    return true
  end
  return (
    pcall(love.window.showFileDialog, "savefile", function(files, _, err)
      if files and files[1] then
        done(files[1])
      elseif err then
        done(nil, tostring(err))
      end
    end, { title = title, filters = filters(kind, pattern), defaultname = name, attachtowindow = true })
  )
end

return F
