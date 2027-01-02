-- The app that tests/speed.py --make-app makes of a release: it lies beside the real one, has saves of its own, and plays the game.zip that lies in its
-- folder on the shared storage, with the switches in args.txt. copy.txt names the files there that go into the save folder first.
local ROOT = "/sdcard/Android/data/io.github.kirides.digitalspeed/files/"
local fs = love.filesystem
require("loader.versions") -- so that src/cpp.lua sees which LÖVE this is, and takes the drawing in C++

local function bytes(name)
  local f = io.open(ROOT .. name, "rb")
  if not f then return nil end
  local s = f:read("*a")
  f:close()
  return s
end

-- What the run before has left goes, also its prepared pictures, which would make this one faster. Only the imported games stay.
local function clear(path)
  for _, name in ipairs(fs.getDirectoryItems(path)) do
    local whole = path .. name
    if whole ~= "library" and fs.getRealDirectory(whole) == fs.getSaveDirectory() then
      if fs.getInfo(whole, "directory") then clear(whole .. "/") end
      fs.remove(whole)
    end
  end
end
clear("")
for name in (bytes("copy.txt") or ""):gmatch("[^\r\n]+") do
  local s = assert(bytes("save/" .. name), name)
  local info = fs.getInfo(name)
  if not info or info.size ~= #s or #s < 2 ^ 20 then
    local folder = name:match("^(.*)/")
    if folder then fs.createDirectory(folder) end
    assert(fs.write(name, s))
  end
end

local zip = assert(bytes("game.zip"), "tests/speed.py has put no game here")
assert(fs.mount(love.data.newByteData(zip), "first.zip", "_game", true))
local source = assert(fs.read("_game/main.lua"))
fs.unmount("first.zip")
assert(fs.mount(love.data.newByteData(zip), "game.zip", "", false))
for i = #arg, 1, -1 do
  arg[i] = nil
end
for a in (bytes("args.txt") or ""):gmatch("[^\r\n]+") do
  arg[#arg + 1] = a
end
assert(loadstring(source, "@main.lua"))()
