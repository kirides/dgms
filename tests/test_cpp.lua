-- Which libraries src/cpp.lua takes from the zip of the game: luajit tests/test_cpp.lua
package.path = "./?.lua;" .. package.path
local function read(name)
  local f = assert(io.open(name, "rb"))
  local text = f:read("*a")
  f:close()
  return text
end

-- Drawing in C++ is made for one version of LÖVE. Whoever changes one of these reads the comment in src/cpp.lua first.
local KNOWN = {
  { app = "1c89bb0b2e35ac497e6b8f3f159c73df32cd5cb4", love = "ef388d4371f5932491fbdcdd65ac7240e11c31a8" },
}
local M = dofile("src/cpp.lua")
local now = assert(KNOWN[M.LOVE], "a new number needs its versions of LÖVE here")
assert(read("tools/android/engine.sh"):match("\nCOMMIT=(%x+)") == now.app, "the app has another LÖVE: raise LOVE")
assert(read("tools/native/library.sh"):match("\nLOVE=(%x+)") == now.love, "drawing is made for another LÖVE")
local app = read("tools/android/loader/loader/versions.lua")
assert(app:match("LOVE = (%d+)") == tostring(M.LOVE), "the app says another number")

-- What is opened in the save folder, for an app with this number of LÖVE; none: not in our app
local arch = jit.arch
local function opened(app, name, on)
  local files, saved, out = {}, {}, {}
  on = on or "arm64" -- the processor, as LuaJIT calls it
  files["native/android-" .. on .. "/dgms.so"], files["native/android-" .. on .. "/draw.so"] = "all", "drawing"
  love = {
    _os = "Android",
    _version_major = 12,
    data = {
      hash = function(_, _, bytes) return bytes end,
      encode = function(_, _, sum) return sum .. "0123456789abcdef" end,
    },
    filesystem = {
      read = function(file) return files[file] or saved[file] end,
      write = function(file, bytes)
        saved[file] = bytes
        return true
      end,
      createDirectory = function() end,
      getDirectoryItems = function() return {} end,
      getSaveDirectory = function() return "/save" end,
    },
  }
  jit.arch = on
  package.loaded["loader.versions"] = app
  local loadlib = package.loadlib
  package.loadlib = function(path, f)
    out[#out + 1] = path:match("[^/]+$"):match("^%a+") .. " " .. f
    return function() return {} end
  end
  local found = dofile("src/cpp.lua").find(name)
  package.loadlib, package.loaded["loader.versions"], jit.arch, love = loadlib, nil, arch, nil
  return found and out[1]
end
assert(opened({ LOVE = 1 }, "dgms.draw") == "dgmsdraw luaopen_dgms_draw")
assert(opened({}, "dgms.draw") == "dgmsdraw luaopen_dgms_draw", "an app from before it was counted")
assert(not opened({ LOVE = 2 }, "dgms.draw"), "another LÖVE")
assert(not opened(nil, "dgms.draw"), "not our app")
assert(opened(nil, "dgms.pictures") == "dgms luaopen_dgms_pictures", "this goes with any LÖVE")
assert(opened({ LOVE = 1 }, "dgms.draw", "arm") == "dgmsdraw luaopen_dgms_draw", "32 bit")
assert(opened(nil, "dgms.pictures", "arm") == "dgms luaopen_dgms_pictures", "32 bit")
local packed = read("tools/release.py")
for file in read("src/cpp.lua"):gmatch('"(native/[%w%-/]+%.%a+)"') do
  assert(packed:find('"' .. file .. '": "', 1, true), file .. " is not packed by tools/release.py")
end
print("ok")
