-- The mods of others on this device: mods/<id>/ in the save folder, each with mod.lua (src/modding/manifest.lua), and
-- main.lua or, for a resource pack, resources.lua. They come as a .zip with these files in it or in one folder.
local Archive = require("src.archive")
local Log = require("src.log")
local Manifest = require("src.modding.manifest")
local T = require("src.lang").text
local P = { FOLDER = "mods" }
local ABOUT = "mod" .. ".lua" -- what each of them has
local FILES, LARGEST, ALL = 2000, 32 * 2 ^ 20, 128 * 2 ^ 20 -- how many, bytes of one and of all together

local function fs() return love ~= nil and love.filesystem or nil end
local function isFolder(path)
  local info = fs().getInfo(path)
  return info ~= nil and info.type == "directory"
end

-- A path inside of a mod: no way out of its folder, nothing that a system could read another way
function P.safe(path)
  if type(path) ~= "string" or path == "" or #path > 200 or path:find('[%c\\:*?"<>|]') then return false end
  if path:sub(1, 1) == "/" or path:sub(-1) == "/" then return false end
  for part in (path .. "/"):gmatch("(.-)/") do
    if part == "" or part:match("^%.") or part:match("[%. ]$") then return false end
  end
  return true
end

function P.path(id, file) return P.FOLDER .. "/" .. id .. (file and "/" .. file or "") end

-- All mods there are, by name of their folder
function P.list()
  local out = {}
  if not (fs() and fs().getDirectoryItems and isFolder(P.FOLDER)) then return out end
  for _, folder in ipairs(fs().getDirectoryItems(P.FOLDER)) do
    if isFolder(P.path(folder)) and not folder:find(".", 1, true) then -- <id>.new: one that did not get finished
      local text = fs().getInfo(P.path(folder, ABOUT)) and fs().read(P.path(folder, ABOUT))
      if text then
        out[#out + 1] = Manifest.read(text, folder)
        if out[#out].broken then Log.warn("mod", "%s: %s", folder, out[#out].broken) end
      end
    end
  end
  table.sort(out, function(a, b) return a.id < b.id end)
  return out
end

function P.read(id, file)
  if not P.safe(file) or not fs().getInfo(P.path(id, file)) then return nil end
  return (fs().read(P.path(id, file)))
end

-- The files of a packed mod by their path in its folder, or nil when there is no mod in it
local function contents(files)
  local root
  for _, f in ipairs(files) do
    local name = f.name:gsub("\\", "/")
    if name == ABOUT then
      root = ""
      break
    end
    local folder = name:match("^([^/]+/)mod%.lua$")
    if folder and (not root or folder < root) then root = folder end
  end
  if not root then return nil end
  local out = {}
  for _, f in ipairs(files) do
    local name = f.name:gsub("\\", "/")
    if name:sub(1, #root) == root and #name > #root then out[name:sub(#root + 1)] = f end
  end
  return out
end

-- Is a packed file a mod?
function P.isMod(bytes)
  if not Archive.kind(bytes) then return false end
  local ok, files = pcall(Archive.files, bytes)
  return ok and contents(files) ~= nil
end

local function clear(path)
  for _, name in ipairs(fs().getDirectoryItems(path)) do
    local one = path .. "/" .. name
    if isFolder(one) then
      clear(one)
    else
      fs().remove(one)
    end
  end
  return fs().remove(path)
end

-- Reads a packed mod without writing anything: { mod, files = { [path] = file } }, or nil and why not. taken(id): is
-- there one of the engine with that id?
function P.open(bytes, taken)
  local ok, files = pcall(Archive.files, bytes)
  if not ok then return nil, tostring(files) end
  files = contents(files)
  if not files then return nil, T("mods.nomod") end
  local n, sum = 0, 0
  for path, f in pairs(files) do
    n, sum = n + 1, sum + f.size
    if not P.safe(path) then return nil, T("mods.badfile", path) end
    if f.size > LARGEST or sum > ALL or n > FILES then return nil, T("mods.toolarge") end
  end
  local fine, text = pcall(files[ABOUT].read)
  if not fine then return nil, tostring(text) end
  local mod = Manifest.read(text)
  if mod.broken then return nil, mod.broken end
  if taken(mod.id) then return nil, T("mods.taken", mod.id) end
  return { mod = mod, files = files }
end

-- Writes what P.open has read. A mod with the same id is replaced as a whole, but only once all of the new one is
-- there. Returns true, or nil and why not.
function P.install(pack)
  local id, new = pack.mod.id, P.path(pack.mod.id .. ".new")
  if isFolder(new) then clear(new) end
  for path, f in pairs(pack.files) do
    local ok, data = pcall(f.read)
    local full = new .. "/" .. path
    if ok then ok = fs().createDirectory(full:match("^(.*)/")) and fs().write(full, data) end
    if not ok then
      if isFolder(new) then clear(new) end
      return nil, T("launch.notwritten")
    end
  end
  if isFolder(P.path(id)) then clear(P.path(id)) end
  -- LÖVE cannot rename, so the files are written again under the name that counts
  fs().createDirectory(P.path(id))
  for path in pairs(pack.files) do
    local full = P.path(id, path)
    fs().createDirectory(full:match("^(.*)/"))
    if not fs().write(full, (fs().read(new .. "/" .. path))) then return nil, T("launch.notwritten") end
  end
  clear(new)
  return true
end

function P.remove(id) return isFolder(P.path(id)) and clear(P.path(id)) end

return P
