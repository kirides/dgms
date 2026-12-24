-- What is different on Android: luajit tests/test_android.lua
package.path = "./?.lua;" .. package.path
local asked
love = {
  _os = "Android",
  graphics = {
    getDPIScale = function() return 1 end,
    getDimensions = function() return 2400, 1080 end,
    newCanvas = function(w, h)
      return { w = w, h = h, setFilter = function() end }
    end,
  },
  window = {
    getSafeArea = function() return 100, 0, 2300, 1080 end,
    showFileDialog = function(kind, done, o)
      asked = o
      done({ "content://documents/42" })
    end,
  },
}

-- The view fills the whole screen, also beside the camera, and touches hit what is under them
local V = require("src.core.view")
V.resize()
assert(V.ox == 0 and V.oy == 0 and math.abs(V.w * V.scale - 2400) < 4 and math.abs(V.h * V.scale - 1080) < 4)
local x, y = V.toVirtual(V.ox, V.oy)
assert(x == 0 and y == 0)

-- No filter by ending, and nothing is added to the address of a file
local Pick, got = require("src.ui.filepick")
assert(
  Pick.open("t", "ROM", "nds;zip", function(p) got = p end)
    and got == "content://documents/42"
    and asked.filters.ROM == "*"
)
assert(not Pick.isPath(got) and Pick.isPath("C:\\saves\\one") and Pick.isPath("/home/one"))
love._os = "Windows"
Pick.open("t", "ROM", "nds;zip", function() end)
assert(asked.filters.ROM == "nds;zip")
print("ok")
