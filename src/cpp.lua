-- Finds the parts of the game that are also there in C++ (tools/vita/): "dgms.pictures" for src/native.lua and
-- "dgms.synth" for src/mixer.lua. nil: not here, the Lua code does the same work.
--   PS Vita: built into the engine. Android: a library of its own for each.
--   Windows: dgms.dll beside the program, where require() looks. Linux: the .love file brings dgms.so for LÖVE of the
--   player's system, and it is put into the save folder, as the system only loads libraries that are files.
-- With --lua on the command line there is none, to compare both.
local M = {}
local FILE = "native/linux-x64/dgms.so" -- in the .love file, by tools/release.py
local FOLDER = "native"

local wanted = true
for _, a in ipairs(arg or {}) do
  if a == "--lua" then wanted = false end
end

-- The path of the library as a file, nil: there is none for this system
local function unpacked()
  local fs = love.filesystem
  if not (fs and jit and jit.os == "Linux" and jit.arch == "x64") then return nil end
  local bytes = fs.read(FILE)
  if not bytes then return nil end
  local sum = (love._version_major or 11) >= 12 and love.data.hash("string", "sha256", bytes)
    or love.data.hash("sha256", bytes)
  -- another version is another file: a game that still runs keeps its own
  local name = "dgms-" .. love.data.encode("string", "hex", sum):sub(1, 16) .. ".so"
  local path = FOLDER .. "/" .. name
  if fs.read(path) ~= bytes then
    fs.createDirectory(FOLDER)
    if not fs.write(path, bytes) then return nil end
    for _, old in ipairs(fs.getDirectoryItems(FOLDER)) do
      if old ~= name and old:match("^dgms%-%x+%.so$") then fs.remove(FOLDER .. "/" .. old) end
    end
  end
  return fs.getSaveDirectory() .. "/" .. path
end

function M.find(name)
  if not wanted then return nil end
  local ok, part = pcall(require, name)
  if ok then return part end
  local os = love and love._os
  if os == "Android" then
    ok, part = pcall(require, "lib-" .. name) -- its name as a file, see tools/android/pictures/
  elseif os == "Linux" then
    ok, part = pcall(function()
      local path = unpacked()
      return path and assert(package.loadlib(path, "luaopen_" .. name:gsub("%.", "_")))()
    end)
  end
  return ok and part or nil
end

return M
