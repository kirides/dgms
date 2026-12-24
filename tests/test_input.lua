-- Bindings, press/release, analog movement, repeat and rebinding, with a stand-in for LÖVE.
package.path = "./?.lua;" .. package.path
local files = {}
love = {
  keyboard = { getKeyFromScancode = function(s) return s end },
  filesystem = {
    getInfo = function(n) return files[n] and {} end,
    write = function(n, s)
      files[n] = s
      return true
    end,
    load = function(n) return assert(loadstring(files[n])) end,
  },
}
local I = require("src.core.input")
local log = {}
I.onPressed = function(a, rep) log[#log + 1] = a .. (rep and "*" or "") end
local function took()
  local s = table.concat(log, ",")
  log = {}
  return s
end

local function eq(a, b, m)
  if a ~= b then error(("%s: got %s, expected %s"):format(m or "", tostring(a), tostring(b)), 2) end
end

local function pad(id, name)
  return { getID = function() return id end, getName = function() return name end }
end

I.keypressed("return")
I.keypressed("space")
eq(took(), "primary", "two keys, one press")
I.keyreleased("return")
eq(I.isDown("primary"), true)
I.keyreleased("space")
eq(I.isDown("primary"), false)
I.keypressed("w")
I.keypressed("d")
local x, y = I.move()
assert(math.abs(x - 0.7071) < 0.001 and math.abs(y + 0.7071) < 0.001, "diagonal is not faster")
took()
I.update(0.41)
assert(took():find("up%*"), "repeat")
I.releaseAll()
eq(I.isDown("up"), false, "focus loss")

local ps, xb = pad(1, "DualSense Wireless Controller"), pad(2, "Xbox Controller")
I.gamepadaxis(ps, "leftx", 0.1)
eq((I.move()), 0, "deadzone")
I.gamepadaxis(ps, "leftx", 0.5)
x = I.move()
assert(x > 0.2 and x < 0.5, "analog")
eq(took(), "", "below press")
I.gamepadaxis(ps, "leftx", 1)
I.gamepadaxis(ps, "leftx", 0.5)
eq(took(), "right", "hysteresis")
eq((I.isDown("right")), true)
I.joystickremoved(ps)
eq(I.isDown("right"), false, "unplugged")
eq((I.move()), 0)
I.gamepadpressed(ps, "a")
eq(I.hint("primary"), "Cross")
I.gamepadreleased(ps, "a")
I.gamepadpressed(xb, "b")
eq(I.hint("secondary"), "B")
I.gamepadreleased(xb, "b")
I.keypressed("tab")
eq(I.hint("primary"), "Enter")
I.keyreleased("tab")
took()

local got
I.captureNext(function(b) got = b end)
I.keypressed("k")
eq(got, "key:k")
eq(took(), "", "captured input does not act")
I.keyreleased("k")
I.bind("primary", { "key:k", "key:x" })
I.save()
I.reset()
I.load()
I.keypressed("x")
eq(took(), "primary", "moved binding")
I.keyreleased("x")
files["bindings.lua"] = 'return { primary = { "nonsense", 5, "key:j" }, bogus = { "key:u" } }'
I.reset()
I.load()
eq(#I.bindings.primary, 1)
eq(I.bindings.bogus, nil)
files["bindings.lua"] = "return os.exit(1)"
I.reset()
I.load()
eq(I.bindings.primary[1], "key:return", "code cannot run")
do -- every label for a sentence exists on touch as well
  local device = I.device
  I.device = "touch"
  assert(I.hint("primary") == nil and I.tell("primary") == "Tap" and type(I.tell("menu")) == "string")
  I.device = device
end
files["bindings.lua"] = 'return { primary = { "key:f" } }' -- made before there was fast forward
I.reset()
I.load()
eq(table.concat(I.bindings.fast, ","), "pad:rightstick", "a new action takes nothing away")
do -- LÖVE 12 sometimes answers with broken letters instead of the name of a key
  local usual, n = love.keyboard, 0
  love.keyboard = {
    getKeyFromScancode = function(s)
      n = n + 1
      return n == 1 and "\226" or s == "y" and "z" or s == ";" and "\195\182" or s
    end,
  }
  eq(I.label("key:y"), "Z", "asked again")
  eq(I.label("key:;"), "\195\182", "a letter of a German keyboard")
  love.keyboard.getKeyFromScancode = function() return "\195\162" end
  eq(I.label("key:a"), "A", "the place itself when no name can be had")
  eq(I.label("key:escape"), "Escape")
  love.keyboard.getKeyFromScancode = function() return "\239\191\189" end
  eq(I.label("key:return"), "Enter")
  eq(I.label("key:-"), "-")
  love.keyboard = usual
end
do -- a finger: a tap counts where it came down, a drag is no tap, buttons and stick only where they are shown
  local View = require("src.core.view")
  View.w, View.h, View.toVirtual = 700, 300, function(px, py) return px, py end
  local taps, drags = {}, {}
  I.reset()
  I.releaseAll()
  took()
  I.onPointer = function(px, py) taps[#taps + 1] = px .. ":" .. py end
  I.onDrag = function(kind, px, py, dy) drags[#drags + 1] = kind .. dy end
  I.padVisible, I.padShown = true, false
  I.touch(1, 300, 100, "pressed")
  eq(#taps, 0, "not before the finger is up")
  I.touch(1, 303, 102, "moved")
  I.touch(1, 303, 102, "released")
  eq(table.concat(taps, " "), "300:100", "tap")
  eq(#drags, 0)
  eq(I.touchMode, true)
  eq(I.device, "touch")
  I.touch(1, 300, 200, "pressed")
  I.touch(1, 300, 170, "moved")
  I.touch(1, 300, 150, "moved")
  I.touch(1, 300, 150, "released")
  eq(#taps, 1, "a drag is no tap")
  eq(table.concat(drags, " "), "start0 move-30 move-20 end0")
  local L = I.padLayout()
  local A = L.buttons[1]
  I.touch(1, A.x, A.y, "pressed")
  eq(took(), "", "a hidden button does nothing")
  I.touch(1, A.x, A.y, "released")
  eq(#taps, 2)
  I.padShown = true
  I.touch(1, A.x + A.r + 5, A.y, "pressed")
  eq(took(), "primary", "a little beside the button")
  eq(I.isDown("primary"), true)
  I.touch(2, L.cx, L.cy, "pressed")
  I.touch(2, L.cx + 60, L.cy, "moved")
  assert(I.move() > 0.9, "stick, while a button is held")
  I.touch(2, L.cx + 60, L.cy, "released")
  eq((I.move()), 0)
  I.touch(1, A.x, A.y, "released")
  eq(I.isDown("primary"), false)
  eq(#taps, 2)
  I.touch(2, L.cx, L.cy, "pressed")
  I.touch(2, L.cx, L.cy, "released")
  eq(#taps, 2, "a tap on the stick is none on the map")
  took()
  I.padVisible, I.spot = false, { x = 95, y = 212, r = 42, action = "primary" }
  I.touch(1, 120, 212, "pressed")
  eq(took(), "primary", "a button of the scene, at once")
  I.touch(1, 160, 212, "released")
  eq(#taps, 2)
  I.touch(1, 140, 212, "pressed")
  I.touch(1, 140, 212, "released")
  eq(took(), "")
  eq(#taps, 3, "beside it")
  I.spot = nil
  for _, b in ipairs(L.buttons) do
    assert(
      View.w - b.x - b.r >= 30 and View.h - b.y - b.r >= 30,
      b.label .. " keeps away from the edges, where a phone has its own gestures"
    )
    for _, o in ipairs(L.buttons) do
      assert(o == b or (b.x - o.x) ^ 2 + (b.y - o.y) ^ 2 > (b.r + o.r) ^ 2, "buttons do not overlap")
    end
  end
  assert(L.cx - L.r >= 30 and View.h - L.cy - L.r >= 30, "stick away from the edges")
end
print("input tests passed")
