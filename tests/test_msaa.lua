-- The setting for smooth edges in 3D is one of its own. Files from before had it in the level of detail.
-- luajit tests/test_msaa.lua
package.path = "./?.lua;" .. package.path
local file
love = {
  window = { getFullscreen = function() return true end, setFullscreen = function() end },
  filesystem = {
    getInfo = function(path) return path == "settings.lua" and file and { type = "file" } or nil end,
    load = function() return loadstring(file) end,
    getDirectoryItems = function() return {} end,
    read = function(path)
      local f = io.open(path, "rb")
      if not f then return nil end
      local s = f:read("*a")
      f:close()
      return s
    end,
  },
}
local S = require("src.settings")
assert(S.msaa == 4, "4x at first")
local function load(text)
  S.msaa, S.models, S.lands, file = 4, "high", "high", "return { " .. text .. " }"
  S.load()
  return S.msaa
end
assert(load('lands = "low"') == 0)
assert(load('lands = "plain"') == 0)
assert(load('lands = "medium"') == 2)
assert(load('lands = "high", models = "low"') == 4)
assert(load('lands = "off", models = "medium"') == 2, "without places in 3D the battles say it")
assert(load('lands = "off", models = "sprites"') == 4, "nothing is known")
assert(load('lands = "low", msaa = 4') == 4, "the level of detail does not count any more")
assert(load('lands = "high", msaa = 0') == 0)
assert(load('lands = "high", msaa = 3') == 4, "only what there is")
print("ok")
