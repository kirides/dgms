-- The buttons of the error screen answer to mouse, finger, keys and controller:  luajit tests/test_crash.lua
package.path = "./?.lua;" .. package.path
local queue, drawn = {}, 0
local font = { getHeight = function() return 10 end, getWrap = function(_, text) return 10, { text } end }
local nothing = function() end
love = {
  graphics = setmetatable({
    getDimensions = function() return 960, 540 end,
    newFont = function() return font end,
    isActive = function() return true end,
    isCreated = function() return true end,
    present = function() drawn = drawn + 1 end,
  }, { __index = function() return nothing end }),
  window = { isOpen = function() return true end },
  event = {
    pump = nothing,
    poll = function()
      return function()
        local e = table.remove(queue, 1)
        if e then return unpack(e, 1, 7) end
      end
    end,
  },
  timer = { sleep = nothing },
  handlers = { mousepressed = nothing, filedialog = nothing },
}
local pressed = 0
package.loaded["src.report"] = {
  rows = function()
    return { {
      label = "Report",
      act = function() pressed = pressed + 1 end,
    } }
  end,
}
package.loaded["src.web"] = { on = false }
local Crash = require("src.crash")

-- What the loop returns after an event, on a new screen; middle of the buttons: 25 and 75 percent of the width
local function after(...)
  local loop = Crash.show("src/x.lua:1: broken", true)
  queue = { ... }
  return loop()
end
local AGAIN, REPORT, LOW = 240, 720, 480
assert(after({ "mousepressed", AGAIN, LOW, 1, false, 1 }) == "restart", "mouse")
assert(after({ "touchpressed", "finger", AGAIN, LOW, 0, 0, 1 }) == "restart", "finger")
assert(after({ "touchpressed", "finger", REPORT, LOW, 0, 0, 1 }, { "mousepressed", REPORT, LOW, 1, true, 1 }) == nil)
assert(pressed == 1, "a touch comes as a click too, which does not count")
assert(after({ "mousepressed", AGAIN, 100, 1, false, 1 }) == nil, "next to the buttons")
assert(after({ "keypressed", "return", "return", false }) == "restart", "key")
assert(after({ "keypressed", "right" }, { "keypressed", "return" }) == nil and pressed == 2, "the second button")
assert(after({ "gamepadpressed", {}, "a" }) == "restart", "controller")
assert(after({ "keypressed", "escape" }) == 1 and after({ "quit" }) == 1)
assert(drawn > 0)
print("ok")
