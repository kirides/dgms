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

local Pads = require("src.core.pads")
local function pad(id, name)
  return {
    getID = function() return id end,
    getName = function() return name end,
    isGamepad = function() return true end,
  }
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
eq(I.hint("primary"), Pads.signs.cross)
I.gamepadreleased(ps, "a")
I.gamepadpressed(xb, "b")
eq(I.hint("secondary"), Pads.signs.b)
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
  -- a cross of directions: the one under the finger is held, also when it moves on, and it is no tap
  local taps, onPointer = 0, I.onPointer
  I.onPointer = function() taps = taps + 1 end
  I.spots = { { x = 60, y = 200, r = 40, cross = true }, { x = 200, y = 200, r = 20, action = "secondary" } }
  I.touch(1, 90, 200, "pressed")
  assert(I.isDown("right"))
  I.touch(1, 60, 170, "moved")
  assert(I.isDown("up") and not I.isDown("right"))
  I.touch(1, 60, 200, "moved")
  assert(I.isDown("up"), "the middle keeps it")
  I.touch(2, 205, 200, "pressed")
  assert(I.isDown("secondary"), "a second finger")
  I.touch(2, 205, 200, "released")
  I.touch(1, 60, 170, "released")
  assert(not I.isDown("up") and not I.isDown("secondary") and taps == 0)
  I.spots, I.onPointer = nil, onPointer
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
do -- what the player used last decides on the hints and the layout
  I.reset()
  I.releaseAll()
  I.onPhone()
  I.phone = nil
  I.use("key")
  local taps, drags = {}, {}
  I.onPointer = function(px, py) taps[#taps + 1] = { px, py, I.device } end
  I.onDrag = function(kind) drags[#drags + 1] = kind end
  I.padVisible = false
  eq(I.touchMode, false, "keys")
  I.touch(1, 50, 60, "pressed")
  eq(I.touchMode, false, "the finger hits what it sees, so the layout waits")
  I.touch(1, 51, 60, "released")
  assert(#taps == 1 and taps[1][1] == 50 and taps[1][3] == "key", "the first tap counts, on the old layout")
  assert(I.device == "touch" and I.touchMode, "then the layout is for a finger")
  local xbox, sony = pad(1, "Xbox Wireless Controller"), pad(2, "DualSense Wireless Controller")
  I.gamepadpressed(xbox, "a")
  I.gamepadreleased(xbox, "a")
  assert(I.device == "pad" and not I.touchMode, "a button takes it back")
  eq(I.hint("primary"), Pads.signs.a)
  I.gamepadpressed(sony, "a")
  I.gamepadreleased(sony, "a")
  eq(I.hint("primary"), Pads.signs.cross, "another controller")
  I.touch(1, 50, 60, "pressed")
  I.touch(1, 50, 90, "moved")
  assert(I.device == "touch" and #drags == 0, "a drag changes the layout first")
  I.touch(1, 50, 95, "moved")
  eq(#drags, 0, "not in the same picture")
  I.begin()
  I.touch(1, 50, 100, "moved")
  I.touch(1, 50, 120, "moved")
  I.touch(1, 50, 120, "released")
  eq(table.concat(drags, ","), "start,move,end", "and goes on in the next one")
  eq(#taps, 1, "it is no tap")
  I.gamepadpressed(sony, "a")
  I.gamepadreleased(sony, "a")
  I.mousepressed(5, 6)
  assert(taps[2][3] == "pad" and I.device == "key", "a click, too, hits what is on the screen")
  I.mousemoved(50, 60)
  I.mousereleased(50, 60)
  eq(#taps, 2, "a click counts when it goes down")
  -- where a scene can be dragged with the mouse, as with a finger
  I.onGrab = function() return true end
  drags = {}
  I.mousepressed(5, 6)
  eq(#taps, 2, "not yet")
  I.mousemoved(7, 7)
  assert(not I.dragging())
  I.mousereleased(7, 7)
  assert(#taps == 3 and taps[3][1] == 5 and #drags == 0, "a click, where it came down")
  I.mousepressed(5, 6)
  I.mousemoved(50, 60)
  assert(I.dragging())
  I.mousemoved(55, 60)
  I.mousereleased(55, 60)
  eq(table.concat(drags, ","), "start,move,move,end")
  assert(#taps == 3 and not I.dragging(), "a drag is no click")
  I.mousepressed(5, 6)
  I.mousemoved(50, 60)
  I.releaseAll()
  assert(not I.dragging(), "the window lost the focus")
  I.onGrab = nil
  I.joystickadded(sony)
  eq(I.device, "pad", "plugged in")
  I.joystickremoved(sony)
  eq(I.device, "key", "unplugged: what was used before")
  I.onPhone()
  I.gamepadpressed(sony, "a")
  I.gamepadreleased(sony, "a")
  assert(I.device == "pad" and I.touchMode, "a phone keeps its large rows")
  I.joystickremoved(sony)
  eq(I.device, "touch")
  I.phone = nil
end
do -- which controller it is, by its name, by what LÖVE 12 says of it, and by its maker
  local function kind(name, places, more)
    local js = more or {}
    js.getName = function() return name end
    return Pads.kind(js, places)
  end
  eq(kind("Xbox 360 Controller (XInput STANDARD GAMEPAD)"), "xbox", "any controller in a browser on Windows")
  eq(kind("Xbox 360 Controller"), "xbox360")
  eq(kind("Xbox Series X Controller"), "xbox")
  eq(kind("Something"), "xbox")
  eq(kind("Wireless Controller (STANDARD GAMEPAD Vendor: 054c Product: 0ce6)"), "ps5")
  eq(kind("Wireless Controller (STANDARD GAMEPAD Vendor: 054c Product: 09cc)"), "ps4")
  eq(kind("54c-9cc-Wireless Controller"), "ps4", "Firefox")
  eq(kind("PLAYSTATION(R)3 Controller"), "ps3")
  eq(kind("Wireless Controller", true, { getGamepadType = function() return "ps5" end }), "ps5")
  eq(kind("Wireless Controller", true, { getDeviceInfo = function() return 0x054C, 0x05C4, 0 end }), "ps4")
  eq(kind("Pro Controller (STANDARD GAMEPAD Vendor: 057e Product: 2009)", true), "switchPlaces")
  eq(kind("Nintendo Switch Pro Controller"), "switch")
  eq(kind("PSVita Controller"), "vita")
  eq(kind("Steam Deck Controller"), "steam")
  local version, js = love.getVersion, pad(7, "Nintendo Switch Pro Controller")
  love.getVersion = function() return 12, 0, 0 end
  eq(Pads.sign(js, "a"), Pads.signs.b, "the lower button of Nintendo says B")
  love.getVersion = function() return 11, 5, 0 end
  eq(Pads.sign(pad(8, "Nintendo Switch Pro Controller"), "a"), Pads.signs.a, "LÖVE 11 goes by the letters")
  love.getVersion = version
end
do -- every button of the default controls has a sign on every controller, and the font has all signs
  for _, name in ipairs({ "Xbox", "Xbox 360 Controller", "PS3", "PS4", "PS5", "PSVita", "Steam Deck", "Nintendo" }) do
    local js = pad(9, name)
    for _, list in pairs(require("data.input").bindings) do
      for _, b in ipairs(list) do
        local button = b:match("^pad:(.+)") or b:match("^axis:(.+)")
        assert(not button or Pads.sign(js, button), name .. " " .. b)
      end
    end
  end
  local font = io.open("assets/fonts/buttons.ttf", "rb"):read("*a")
  local function u16(at) return font:byte(at + 1) * 256 + font:byte(at + 2) end
  local last, n = 0, 0
  for _, sign in pairs(Pads.signs) do
    n, last = n + 1, math.max(last, 0xE100 + sign:byte(3) - 0x80)
  end
  eq(last, 0xE100 + n - 1)
  local ends, backs
  for i = 0, u16(4) - 1 do
    local at = 12 + 16 * i
    if font:sub(at + 1, at + 4) == "cmap" then
      local cmap = u16(at + 8) * 65536 + u16(at + 10)
      local sub = cmap + u16(cmap + 8) * 65536 + u16(cmap + 10)
      eq(u16(sub), 4)
      for k = 0, u16(sub + 6) / 2 - 1 do
        local first = u16(sub + 16 + u16(sub + 6) + 2 * k)
        if first == 0xE100 then ends = u16(sub + 14 + 2 * k) end
        if first == 0xE140 then backs = u16(sub + 14 + 2 * k) end
      end
    end
  end
  eq(ends, last, "tools/signs.py and src/core/pads.lua name the same signs")
  eq(backs, last + 0x40, "each has something to lie on")
  eq(Pads.back("\238\132\128"), "\238\133\128")
end
print("input tests passed")
