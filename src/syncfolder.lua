-- The folder of the player the saves are shared in (src/sync.lua). It may lie anywhere, so LÖVE has to be told of it: it
-- is open only from F.open to F.close, while saves are written and read, and nothing else of the game sees it.
-- LÖVE 12 mounts it. The Vita has LÖVE 11, which cannot: there the engine lists the names, and files are opened by path.
local F = {}
local POINT = "crosssave" -- where it is mounted
local base, mounted

local function fs() return love.filesystem end
local function names(path) -- the Vita: nil when there is no such folder
  local ok, native = pcall(require, "dgms.sync")
  if ok and native.names then return native.names(path) end
end

local function plain(path) return (path:gsub("\\", "/"):gsub("/+$", "")) end

-- Returns true, or nil and the id of the sentence why not
function F.open(path)
  F.close()
  path = plain(path)
  if path == "" or path == plain(fs().getSaveDirectory()) then return nil, "sync.badfolder" end
  if fs().mountFullPath then
    if not fs().mountFullPath(path, POINT, "readwrite") then return nil, "sync.badfolder" end
    mounted = true
  elseif not names(path) then
    return nil, love._os == "Vita" and "sync.badfolder" or "sync.oldapp"
  end
  base = path
  return true
end

function F.close()
  if mounted and not fs().unmountFullPath(base) then require("src.log").warn("sync", "%s stays open", base) end
  base, mounted = nil, nil
end

function F.names() return mounted and fs().getDirectoryItems(POINT) or names(base) or {} end

function F.read(name)
  if mounted then return (fs().read(POINT .. "/" .. name)) end
  local file = io.open(base .. "/" .. name, "rb")
  if not file then return nil end
  local bytes = file:read("*a")
  file:close()
  return bytes
end

function F.has(name)
  if mounted then return fs().getInfo(POINT .. "/" .. name) ~= nil end
  local file = io.open(base .. "/" .. name, "rb")
  if file then file:close() end
  return file ~= nil
end

function F.write(name, bytes)
  if mounted then
    local ok, fine = pcall(fs().write, POINT .. "/" .. name, bytes)
    return ok and fine and true or false
  end
  local file = io.open(base .. "/" .. name, "wb")
  if not file then return false end
  local ok = file:write(bytes)
  return file:close() and ok and true or false
end

function F.remove(name)
  if mounted then return fs().remove(POINT .. "/" .. name) end
  return os.remove(base .. "/" .. name) and true or false
end

-- To choose a folder without a dialog of the system, on the Vita ------------------
local DRIVES = { "ux0:", "uma0:", "ur0:", "imc0:", "xmc0:" } -- memory card, USB, the console itself, inner card, second card
F.NAME = "dgms-saves" -- of a new one

local function engine()
  if love._os ~= "Vita" then return nil end
  local ok, native = pcall(require, "dgms.sync")
  return ok and native.look and native or nil
end
local function rooted(path) return path:sub(-1) == ":" and path .. "/" or path end

function F.browses() return engine() ~= nil end

-- The folders in it, nil when it can't be read, and whether something else lies there: the engine would send all of that
-- to the other devices. path: "" for the drives.
function F.look(path)
  if path == "" then
    local out = {}
    for _, drive in ipairs(DRIVES) do
      if engine().look(rooted(drive)) then out[#out + 1] = drive end
    end
    return out, true
  end
  local folders, files = engine().look(rooted(path))
  if not folders then return nil end
  table.sort(folders, function(a, b)
    local x, y = a:lower(), b:lower()
    if x ~= y then return x < y end
    return a < b
  end)
  local strange = path:sub(-1) == ":"
  for _, name in ipairs(files) do
    if not name:find("^%.") and not name:find("%.dwsave$") and not name:find("%.dwsync$") then strange = true end
  end
  return folders, strange
end

-- Whether a folder can't be taken because of that
function F.strange(path)
  if not F.browses() then return false end
  local folders, strange = F.look(plain(path))
  return folders and strange or false
end

function F.into(path, name)
  if path == "" then return name end
  return path .. (path:sub(-1) == ":" and "" or "/") .. name
end

-- The folder around it, "" for the drives, nil from there on
function F.around(path)
  if path == "" then return nil end
  return path:match("^(.+)/[^/]+$") or path:match("^([^/]+:)/?[^/]+$") or ""
end

function F.make(path) return engine().make(path) end

-- A folder to propose where there is no dialog to choose one, or nil. It is made if it is not there.
function F.proposed()
  if love._os == "Android" then return (require("src.android").mediaFolder()) end
  if love._os == "Vita" then
    local ok, native = pcall(require, "dgms.sync")
    if ok and native.make and native.make("ux0:data/dgms-sync") then return "ux0:data/dgms-sync" end
  end
end

return F
