-- The mods of others on this device: mods/<id>/ in the save folder, each with mod.lua (src/modding/manifest.lua), and
-- main.lua or, for a resource pack, resources.lua. They come as a .zip with these files in it or in one folder, and it
-- stays as it is: mods/<any name>.zip is read as if it were unpacked. It is one file that is opened once, where a memory
-- card takes long to open many. A folder with the same id counts before it: that is the one somebody works on.
local Archive = require("src.archive")
local Log = require("src.log")
local Manifest = require("src.modding.manifest")
local T = require("src.lang").text
local P = { FOLDER = "mods" }
local ABOUT = "mod" .. ".lua" -- what each of them has
local FILES, LARGEST, ALL = 10000, 32 * 2 ^ 20, 1024 * 2 ^ 20 -- how many, bytes of one and of all together
local packed = {} -- [id] = { path, size, time, files = { [path] = file }, file: the open one }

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

-- Reads n bytes from place `at` of a .zip. It stays open. A console that has slept may have closed it: then it is opened
-- once more.
local function piece(p, at, n)
  n = math.min(n, p.size - at)
  if n <= 0 then return "" end
  for _ = 1, 2 do
    local ok, s = pcall(function()
      if not p.file then
        local open = fs().openFile or fs().newFile -- the name in LÖVE 12 and in 11
        p.file = assert(open(p.path, "r"))
      end
      p.file:seek(at)
      return (p.file:read(n))
    end)
    if ok and type(s) == "string" and #s == n then return s end
    P.close(p)
  end
  error(T("archive.damaged"), 0)
end

function P.close(p)
  if p.file then pcall(p.file.close, p.file) end
  p.file = nil
end

-- The .zip files in mods/, into `packed`; those that did not change stay open. Of two with one id (an update that was
-- not finished) the newer one counts.
local function scan(names)
  local had, new = {}, {}
  for _, p in pairs(packed) do
    had[p.path] = p
  end
  for _, name in ipairs(names) do
    local path = P.path(name)
    local info = name:lower():find("%.zip$") and fs().getInfo(path)
    if info and info.type == "file" then
      local p = had[path]
      if not (p and p.size == info.size and p.time == info.modtime) then
        p = { path = path, size = info.size or 0, time = info.modtime }
        local ok, why = pcall(function()
          p.files = contents(Archive.zipped(function(at, n) return piece(p, at, n) end, p.size, true))
          p.mod = p.files and Manifest.read(p.files[ABOUT].read())
          if p.mod and not p.mod.id then p.mod.id, p.mod.title = name, name end -- a broken one: to be shown and deleted
        end)
        if not p.mod then
          Log.warn("mod", "%s: %s", path, tostring(ok and T("mods.nomod") or why))
          P.close(p)
        end
      end
      local other = p.mod and new[p.mod.id]
      if p.mod and not (other and (other.time or 0) >= (p.time or 0)) then new[p.mod.id] = p end
    end
  end
  for _, p in pairs(packed) do
    if new[p.mod.id] ~= p then P.close(p) end
  end
  packed = new
end

-- All mods there are, by name of their folder
function P.list()
  local out = {}
  if not (fs() and fs().getDirectoryItems and isFolder(P.FOLDER)) then return out end
  local names, loose = fs().getDirectoryItems(P.FOLDER), {}
  for _, folder in ipairs(names) do
    if isFolder(P.path(folder)) and not folder:find(".", 1, true) then -- <id>.new: one that did not get finished
      local text = fs().getInfo(P.path(folder, ABOUT)) and fs().read(P.path(folder, ABOUT))
      if text then
        out[#out + 1], loose[folder] = Manifest.read(text, folder), true
        if out[#out].broken then Log.warn("mod", "%s: %s", folder, out[#out].broken) end
      end
    end
  end
  scan(names)
  for id, p in pairs(packed) do
    if loose[id] then
      P.close(p)
      packed[id] = nil
    else
      out[#out + 1] = p.mod
      if p.mod.broken then Log.warn("mod", "%s: %s", p.path, p.mod.broken) end
    end
  end
  table.sort(out, function(a, b) return a.id < b.id end)
  return out
end

-- Does this mod stay in its .zip?
function P.isPacked(id) return packed[id] ~= nil end

function P.has(id, file)
  if not P.safe(file) then return false end
  if packed[id] then return packed[id].files[file] ~= nil end
  return fs().getInfo(P.path(id, file)) ~= nil
end

function P.read(id, file)
  if not P.has(id, file) then return nil end
  if not packed[id] then return (fs().read(P.path(id, file))) end
  local ok, s = pcall(packed[id].files[file].read)
  if ok then return s end
  Log.warn("mod", "%s: %s: %s", packed[id].path, file, tostring(s))
end

-- Where a file is, for who reads it on another thread: { path }, or in a .zip { path, at, bytes, deflated }. nil: only
-- P.read can do it
function P.source(id, file)
  if not P.has(id, file) then return nil end
  if not packed[id] then return { path = P.path(id, file) } end
  local ok, at, bytes, deflated = pcall(packed[id].files[file].where)
  return ok and at and { path = packed[id].path, at = at, bytes = bytes, deflated = deflated } or nil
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
  return { mod = mod, files = files, bytes = Archive.kind(bytes) == "zip" and bytes or nil }
end

-- All .zip files of a mod but the one with this path
local function clearPacked(id, but)
  for _, name in ipairs(fs().getDirectoryItems(P.FOLDER)) do
    local path = P.path(name)
    if path ~= but and (name == id .. ".zip" or name == id .. ".2.zip" or packed[id] and packed[id].path == path) then
      if packed[id] and packed[id].path == path then
        P.close(packed[id])
        packed[id] = nil
      end
      fs().remove(path)
    end
  end
end

-- Writes what P.open has read: a .zip as it is, any other packed file unpacked. A mod with the same id is replaced as a
-- whole, but only once all of the new one is there. Returns true, or nil and why not.
function P.install(pack)
  local id, new = pack.mod.id, P.path(pack.mod.id .. ".new")
  if pack.bytes then
    local path = P.path(id .. ".zip")
    if fs().getInfo(path) then path = P.path(id .. ".2.zip") end
    local other = packed[id]
    if other and other.path == path then path = P.path(id .. ".zip") end
    fs().createDirectory(P.FOLDER)
    if not fs().write(path, pack.bytes) then
      fs().remove(path)
      return nil, T("launch.notwritten")
    end
    clearPacked(id, path)
    if isFolder(P.path(id)) then clear(P.path(id)) end
    return true
  end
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
  clearPacked(id)
  return true
end

function P.remove(id)
  local folder, zip = isFolder(P.path(id)), packed[id]
  if zip then clearPacked(id) end
  local gone = not zip or not fs().getInfo(zip.path)
  if folder then return clear(P.path(id)) and gone end
  return zip ~= nil and gone
end

return P
