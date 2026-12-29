-- Finds the parts of the game that are also there in C++ (tools/vita/): "dgms.pictures" for src/native.lua and
-- "dgms.synth" for src/mixer.lua. nil: not here, the Lua code does the same work.
--   Windows, Linux, Android: the zip of the game brings a library for each (tools/release.py), so an update brings it,
--   too. The system only loads libraries that are files, so it is put into the save folder.
--   PS Vita: built into the engine, which src/engine.lua keeps up to date.
-- Without one in the zip, or when the system does not take it, that of the program counts: dgms.dll beside it on
-- Windows, two libraries of their own in the Android app.
-- With --lua on the command line there is none, to compare both.
local M = {}
local FILES = {
  Windows = { x64 = "native/windows-x64/dgms.dll" },
  Linux = { x64 = "native/linux-x64/dgms.so" },
  Android = { arm64 = "native/android-arm64/dgms.so", arm = "native/android-arm/dgms.so" },
}
-- Drawing with LÖVE's own classes, a file of its own: it only fits the LÖVE it was made for, that of our app.
-- M.LOVE counts the versions of it. Whoever takes another one for the app (COMMIT in tools/android/engine.sh) takes the
-- same for tools/native/library.sh and raises it here and in tools/android/loader/loader/versions.lua; apps from before
-- it was counted have number 1. Any other LÖVE draws with Lua.
M.LOVE = 1
local OWN = {
  ["dgms.draw"] = { Android = { arm64 = "native/android-arm64/draw.so", arm = "native/android-arm/draw.so" } },
}
local function fits()
  local app = package.loaded["loader.versions"]
  return type(app) == "table" and (app.LOVE or 1) == M.LOVE
end
local FOLDER = "native"

local wanted = true
for _, a in ipairs(arg or {}) do
  if a == "--lua" then wanted = false end
end

-- The path of the library as a file, nil: there is none for this system
local function unpacked(files, start)
  local fs = love.filesystem
  local file = jit and files[love._os] and files[love._os][jit.arch]
  local bytes = file and fs and fs.read(file)
  if not bytes then return nil end
  local sum = (love._version_major or 11) >= 12 and love.data.hash("string", "sha256", bytes)
    or love.data.hash("sha256", bytes)
  -- another version is another file: a game that still runs keeps its own
  local ending = file:match("%.%a+$")
  local name = start .. "-" .. love.data.encode("string", "hex", sum):sub(1, 16) .. ending
  local path = FOLDER .. "/" .. name
  if fs.read(path) ~= bytes then
    fs.createDirectory(FOLDER)
    if not fs.write(path, bytes) then return nil end
    for _, old in ipairs(fs.getDirectoryItems(FOLDER)) do
      if old ~= name and old:match("^" .. start .. "%-%x+%.%a+$") then fs.remove(FOLDER .. "/" .. old) end
    end
  end
  path = fs.getSaveDirectory() .. "/" .. path
  return love._os == "Windows" and path:gsub("/", "\\") or path
end

-- LuaJIT opens a library by its name in the letters of the system, LÖVE gives UTF-8: with "Jörg" in the path Windows finds
-- nothing. Opened once by its real name, it is found by that of the file alone.
local function openWide(file)
  local ffi = require("ffi")
  ffi.cdef([[
    int MultiByteToWideChar(unsigned int page, unsigned long flags, const char *text, int size, wchar_t *to, int room);
    void *LoadLibraryW(const wchar_t *path);
  ]])
  local wide = ffi.new("wchar_t[?]", #file + 1)
  ffi.C.MultiByteToWideChar(65001, 0, file, -1, wide, #file + 1)
  return ffi.C.LoadLibraryW(wide) ~= nil and file:match("[^\\]+$") or file
end

local paths = {} -- of the libraries in the save folder; false: there is none
local function brought(name)
  local files = OWN[name] or FILES
  local path = paths[files]
  if path == nil then
    local ok, found = true, nil
    if files == FILES or fits() then
      ok, found = pcall(unpacked, files, OWN[name] and name:gsub("%.", "") or "dgms")
    end
    path = ok and found or false
    if path and love._os == "Windows" and path:find("[\128-\255]") then
      ok, found = pcall(openWide, path)
      path = ok and found or path
    end
    paths[files] = path
  end
  return path and assert(package.loadlib(path, "luaopen_" .. name:gsub("%.", "_")))()
end

function M.find(name)
  if not wanted then return nil end
  local ok, part = pcall(brought, name)
  if ok and part then return part end
  ok, part = pcall(require, name)
  if not ok and love and love._os == "Android" then
    ok, part = pcall(require, "lib-" .. name) -- its name as a file, see tools/android/native/
  end
  return ok and part or nil
end

return M
