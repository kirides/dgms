-- Input as named actions. Bindings live in data/input.lua; scenes never see keys or buttons:
--   scene:pressed(action, isRepeat)   once per press; held directions also repeat with isRepeat = true
--   scene:pointer(x, y)               click or tap in view coordinates; a tap counts when the finger goes up where it
--                                     came down
--   scene:dragged(kind, x, y, dy)     a finger that moves, where there is no list (src/ui/list.lua): "start", "move",
--     "end". Without it, it is up and down
--   scene:grabs(x, y)                 true: there the mouse drags like a finger, and a click counts when it is let go
--   Input.isDown(action), Input.move()   held state; move() is an analog vector of length 0..1
--   scene:typed(text)                 letters, while Input.typing is set; Backspace and Return then are "delete" and
--                                     "finish"
--   Input.editor(key)                 set while a line of text is edited: gets every key first, by the letter on it, also
--                                     when it repeats; true when it was one for the text
--   Input.hint(action)                label of the binding for the device in use: "Enter", or the sign of a button
--                                     (src/core/pads.lua)
--   Input.device                      what the player used last: "key" (also a mouse), "pad" or "touch"
--   Input.stylus()                    where the mouse or a finger is now, and whether it presses, for a scene that is
--                                     drawn or rubbed on; nil when there is none
--   Input.touchMode                   the screens are laid out for a finger: rows are higher, lists can be dragged. On a
--                                     phone always, elsewhere as long as the device is "touch"
local View = require("src.core.view")
local Config = require("data.input")

local Pads = require("src.core.pads")
local Speed = require("src.speed")
local Stills = require("src.core.stills")
local I = {
  device = love ~= nil and love._os == "Vita" and "pad" or "key",
  touchMode = false,
  padVisible = false,
  bindings = {},
  config = Config,
  fingers = {},
  frame = 0, -- pictures drawn so far
}
local DIRS = { "up", "down", "left", "right" }
local FILE = "bindings.lua"
local byInput = {} -- "key:w" -> { "up", ... }
local sources = {} -- action -> { [source] = strength }, one entry per thing holding the action down
local down = {} -- action -> true while held
local repeatAt = {} -- direction -> seconds until the next repeat
local axes = {} -- "id:axis" -> value

local function rebuild()
  byInput = {}
  for action, list in pairs(I.bindings) do
    for _, b in ipairs(list) do
      byInput[b] = byInput[b] or {}
      table.insert(byInput[b], action)
    end
  end
end

function I.reset()
  I.bindings = {}
  for action, list in pairs(Config.bindings) do
    I.bindings[action] = {}
    for i, b in ipairs(list) do
      I.bindings[action][i] = b
    end
  end
  rebuild()
end
I.reset()

-- Any button, stick or finger counts as playing, see src/power.lua
local function used() require("src.power").used() end

-- Something is held down
function I.held() return next(down) ~= nil or next(I.fingers) ~= nil end

function I.emit(action, isRepeat)
  if I.onPressed then I.onPressed(action, isRepeat or false) end
end

-- strength nil or 0 = let go
local function set(action, source, strength)
  if strength == 0 then strength = nil end
  sources[action] = sources[action] or {}
  sources[action][source] = strength
  local held = next(sources[action]) ~= nil
  if held and not down[action] then
    down[action] = true
    repeatAt[action] = Config.repeatDelay
    I.emit(action)
  elseif not held then
    down[action] = nil
  end
end

local function releaseWhere(match)
  for action, list in pairs(sources) do
    local gone = {}
    for s in pairs(list) do
      if match(s) then gone[#gone + 1] = s end
    end
    for _, s in ipairs(gone) do
      set(action, s, nil)
    end
  end
end

-- The player has used this device: "key", "pad" (js: which controller) or "touch". Buttons in the hints and the layout of
-- the screens change with the next picture.
function I.use(device, js)
  I.pad = js or I.pad
  if device ~= "pad" then I.before = device end
  if device == I.device then return end
  if I.device == "touch" then -- what a finger still holds is not on the screen any more
    I.fingers, I.padTouch, I.padAt, I.knob = {}, nil, nil, nil
    releaseWhere(function(s) return s:find("^touch:") ~= nil end)
  end
  I.device = device
  I.touchMode = device == "touch" or I.phone == true
end

-- A phone or tablet: its screen is small whatever one plays with
function I.onPhone()
  I.phone = true
  I.use("touch")
end

-- A new picture is about to be drawn
function I.begin()
  I.frame = I.frame + 1
  I.padShown, I.spot, I.spots = false, nil, nil
end

-- Forget everything held, e.g. when the window loses focus and the release events never arrive.
function I.releaseAll()
  axes = {}
  I.fingers, I.mouse = {}, nil
  I.padTouch = nil
  I.knob = nil
  releaseWhere(function() return true end)
end

local function feed(name, source, strength)
  if strength and I.capture then
    local done = I.capture
    I.capture = nil
    return done(name)
  end
  for _, action in ipairs(byInput[name] or {}) do
    set(action, source, strength)
  end
end

function I.update(dt)
  for _, d in ipairs(DIRS) do
    if down[d] then
      repeatAt[d] = repeatAt[d] - dt
      if repeatAt[d] <= 0 then
        repeatAt[d] = Config.repeatRate
        I.emit(d, true)
      end
    end
  end
end

function I.isDown(action) return down[action] == true end

local NONE = {}
local function digital(action)
  for s in pairs(sources[action] or NONE) do
    if not s:find("^axis") then return 1 end
  end
  return 0
end

local function analog(action)
  if next(axes) == nil then return 0 end -- no controller; asked for in each step
  local best = 0
  for _, b in ipairs(I.bindings[action] or NONE) do
    local axis, sign = b:match("^axis:(%a+)([+-])$")
    if axis then
      for id, v in pairs(axes) do
        if id:match(":(%a+)$") == axis then best = math.max(best, sign == "+" and v or -v) end
      end
    end
  end
  return best
end

-- Keys and d-pads give full strength; sticks keep their analog value, read directly for a round deadzone.
function I.move()
  local x, y = digital("right") - digital("left"), digital("down") - digital("up")
  if x == 0 and y == 0 then
    x, y = analog("right") - analog("left"), analog("down") - analog("up")
    if I.knob then
      x, y = I.knob[1], I.knob[2]
    end
    local len = math.sqrt(x * x + y * y)
    if len <= Config.deadzone then return 0, 0 end
    local out = math.min(1, (len - Config.deadzone) / (1 - Config.deadzone))
    return x / len * out, y / len * out
  end
  local len = math.sqrt(x * x + y * y)
  return x / len, y / len
end

-- The right stick, for a camera; on the Vita it does something else, see data/input.lua
function I.second()
  if love._os == "Vita" then return 0, 0 end
  local x, y = 0, 0
  for id, v in pairs(axes) do
    if id:find(":rightx$") then x = math.abs(v) > math.abs(x) and v or x end
    if id:find(":righty$") then y = math.abs(v) > math.abs(y) and v or y end
  end
  local len = math.sqrt(x * x + y * y)
  if len <= Config.deadzone then return 0, 0 end
  local out = math.min(1, (len - Config.deadzone) / (1 - Config.deadzone)) / len
  return x * out, y * out
end

-- How far two fingers on the screen are from each other, nil if there are not two
function I.pinch()
  local a, b
  for _, f in pairs(I.fingers) do
    if f.nowX and not f.stick then
      a, b = b, f
    end
  end
  return a and math.sqrt((a.nowX - b.nowX) ^ 2 + (a.nowY - b.nowY) ^ 2) or nil
end

-- LÖVE events -----------------------------------------------------------------
function I.keypressed(scancode, isRepeat, key)
  used()
  if I.editor and I.editor(key) then return I.use("key") end
  if isRepeat then return end
  if scancode ~= "acback" then I.use("key") end -- that is the back gesture of a phone
  if I.typing then -- letters are text then, not the actions bound to them
    if scancode == "backspace" then
      return I.emit("delete")
    elseif scancode == "return" or scancode == "kpenter" then
      return I.emit("finish")
    elseif #scancode == 1 or scancode == "space" or scancode:match("^kp") then
      return
    end
  end
  feed("key:" .. scancode, "key:" .. scancode, 1)
end

function I.textinput(text)
  if I.typing and I.onTyped then I.onTyped(text) end
end

function I.keyreleased(scancode) feed("key:" .. scancode, "key:" .. scancode, nil) end

-- Several controllers at once are fine: each is its own source.
function I.gamepadpressed(js, button)
  used()
  I.use("pad", js)
  feed("pad:" .. button, "pad" .. js:getID() .. ":" .. button, 1)
end

function I.gamepadreleased(js, button) feed("pad:" .. button, "pad" .. js:getID() .. ":" .. button, nil) end

function I.gamepadaxis(js, axis, value)
  local id = js:getID() .. ":" .. axis
  axes[id] = value
  for _, sign in ipairs({ "+", "-" }) do
    local v = sign == "+" and value or -value
    local source = "axis" .. id .. sign
    local on = I.axisOn and I.axisOn[source]
    if not on and v >= Config.press then
      I.axisOn = I.axisOn or {}
      I.axisOn[source] = true
      I.use("pad", js)
      feed("axis:" .. axis .. sign, source, v)
    elseif on and v <= Config.release then
      I.axisOn[source] = nil
      feed("axis:" .. axis .. sign, source, nil)
    end
  end
end

-- One that is plugged in, or was when the game started, is meant to be used
function I.joystickadded(js)
  if js:isGamepad() then I.use("pad", js) end
end

function I.joystickremoved(js)
  local id = js:getID()
  for k in pairs(axes) do
    if k:match("^(%d+):") == tostring(id) then axes[k] = nil end
  end
  for k in pairs(I.axisOn or {}) do
    if k:match("^axis(%d+):") == tostring(id) then I.axisOn[k] = nil end
  end
  releaseWhere(function(s) return s:match("^pad(%d+):") == tostring(id) or s:match("^axis(%d+):") == tostring(id) end)
  if I.pad == js then
    I.pad = nil
    if I.device == "pad" and love._os ~= "Vita" then I.use(I.before or "key") end
  end
end

local function slipped(from, x, y) return (x - from.x) ^ 2 + (y - from.y) ^ 2 > Config.pad.slip ^ 2 end

function I.mousepressed(x, y)
  I.capture = nil -- a click or tap calls off waiting for a new key
  local vx, vy = View.toVirtual(x, y)
  if I.onGrab and I.onGrab(vx, vy) then
    I.mouse = { x = vx, y = vy, last = vy, atX = x, atY = y }
    return
  end
  if I.onPointer then I.onPointer(View.toVirtual(x, y)) end -- first: it was aimed at the screen as it is
  I.use("key")
end

function I.mousemoved(x, y)
  local m = I.mouse
  if not m then return end
  local vx, vy = View.toVirtual(x, y)
  if not m.moved then
    if not slipped(m, vx, vy) then return end
    m.moved = true
    I.use("key")
    if I.onDrag then I.onDrag("start", m.x, m.y, 0) end
  end
  if I.onDrag then I.onDrag("move", vx, vy, vy - m.last) end
  m.last = vy
end

function I.mousereleased(x, y)
  local m = I.mouse
  I.mouse = nil
  if not m then return end
  if m.moved then
    local vx, vy = View.toVirtual(x, y)
    if I.onDrag then I.onDrag("end", vx, vy, 0) end
    return
  end
  if I.onPointer then I.onPointer(View.toVirtual(m.atX, m.atY)) end
  I.use("key")
end

-- Whether a finger or the mouse is dragging now. Its end may never be told: another device was used, or the window lost
-- the focus.
function I.dragging()
  if I.mouse and I.mouse.moved then return true end
  for _, f in pairs(I.fingers) do
    if f.moved and not f.stick then return true end
  end
  return false
end

-- On-screen stick at the left and buttons at the right for touch. They keep away from the edges, where a finger that
-- slides a little means "back" or "home" to the phone. The stick moves to where the finger comes down in its part of
-- the screen.
local P = Config.pad
function I.padLayout()
  local w, h, at = View.w, View.h, I.padAt
  local out = { cx = at and at[1] or P.stick.x, cy = at and at[2] or h - P.stick.y, r = P.stick.r, buttons = {} }
  for i, b in ipairs(P.buttons) do
    out.buttons[i] = { action = b.action, label = b.label, x = w - b.x, y = h - b.y, r = b.r, tint = b.tint }
  end
  return out
end

-- padShown: they are on the screen now, see I.drawPad
local function onButton(L, x, y)
  local best, near
  for _, b in ipairs(L.buttons) do
    local d = math.sqrt((x - b.x) ^ 2 + (y - b.y) ^ 2) - b.r
    if d < P.around and (not near or d < near) then
      best, near = b, d
    end
  end
  return best
end

-- While the screens are laid out for another device, a finger acts on what it sees: a tap counts there, and then the
-- layout changes. A finger that moves changes it at once and goes on in the next picture. Returns true when that is all.
local function waking(id, vx, vy, kind)
  local finger = I.fingers[id]
  if kind == "pressed" then
    if I.device == "touch" then return false end
    I.capture = nil
    I.fingers[id] = { x = vx, y = vy, asleep = true }
    return true
  end
  if not finger then return false end
  if kind == "released" then
    if not finger.asleep and not finger.since then return false end
    I.fingers[id] = nil
    if finger.asleep then
      if I.onPointer then I.onPointer(finger.x, finger.y) end
      I.use("touch")
    end
    return true
  end
  if finger.asleep then
    if slipped(finger, vx, vy) then
      I.use("touch")
      finger.asleep, finger.since = nil, I.frame
    end
    return true
  end
  return finger.since == I.frame
end

-- A finger that comes down beside all buttons: on the stick, or for a tap or a drag
local function newFinger(id, vx, vy)
  local finger, L = { x = vx, y = vy, last = vy }, I.padLayout()
  I.fingers[id] = finger
  if
    I.padVisible
    and I.padShown
    and not I.padTouch
    and vx < View.w * P.stick.part[1]
    and vy > View.h * P.stick.part[2]
  then
    finger.stick, I.padTouch = true, id
    -- a tap on the stick itself is no tap on the map behind it
    finger.idle = (vx - L.cx) ^ 2 + (vy - L.cy) ^ 2 <= L.r ^ 2
    if (vx - L.cx) ^ 2 + (vy - L.cy) ^ 2 > (L.r * 0.5) ^ 2 then
      I.padAt = { math.max(L.r + P.edge, vx), math.min(View.h - L.r - P.edge, vy) }
    end
  end
  return finger
end

-- The direction of a cross that lies under a finger, nil in its middle
local function toward(cross, vx, vy)
  local dx, dy = vx - cross.x, vy - cross.y
  if dx ^ 2 + dy ^ 2 < (cross.r * 0.22) ^ 2 then return nil end
  if math.abs(dx) > math.abs(dy) then return dx < 0 and "left" or "right" end
  return dy < 0 and "up" or "down"
end

-- A finger on a cross holds the direction it is over, also after it moved
local function steer(finger, source, vx, vy)
  local way = toward(finger.cross, vx, vy) or finger.way
  if way == finger.way then return end
  if finger.way then set(finger.way, source, nil) end
  finger.way = way
  set(way, source, 1)
end

local function touches(spot, vx, vy) return (vx - spot.x) ^ 2 + (vy - spot.y) ^ 2 <= spot.r ^ 2 end

-- spot: a button { x, y, r, action } that a scene has on the screen in this frame; it acts as soon as the finger is
-- down. spots: more of them; one with `cross` instead of an action has the four directions
function I.touch(id, x, y, kind)
  used()
  local vx, vy = View.toVirtual(x, y)
  if waking(id, vx, vy, kind) then return end
  local source, finger = "touch:" .. tostring(id), I.fingers[id]
  if kind == "released" then
    I.fingers[id] = nil
    if I.padTouch == id then
      I.padTouch, I.padAt, I.knob = nil, nil, nil
    end
    releaseWhere(function(s) return s == source end)
    if finger and finger.moved then
      if not finger.stick and I.onDrag then I.onDrag("end", vx, vy, 0) end
    elseif finger and not finger.idle and not finger.cross and I.onPointer then
      I.onPointer(finger.x, finger.y)
    end
    return
  end
  if kind == "pressed" then
    I.capture = nil
    local L = I.padLayout()
    if I.padVisible and I.padShown then
      local b = onButton(L, vx, vy)
      if b then return set(b.action, source, 1) end
    end
    local own = I.spot
    if own and touches(own, vx, vy) then return set(own.action, source, 1) end
    for _, s in ipairs(I.spots or {}) do
      if touches(s, vx, vy) then
        if not s.cross then return set(s.action, source, 1) end
        I.fingers[id] = { cross = s }
        return steer(I.fingers[id], source, vx, vy)
      end
    end
    finger = newFinger(id, vx, vy)
  end
  if finger and finger.cross then return steer(finger, source, vx, vy) end
  if finger and finger.since then finger = newFinger(id, vx, vy) end -- the layout for a finger is there now
  if not finger then return end
  if not finger.moved and slipped(finger, vx, vy) then
    finger.moved = true
    if not finger.stick and I.onDrag then I.onDrag("start", finger.x, finger.y, 0) end
  end
  finger.nowX, finger.nowY = vx, vy
  if finger.stick then
    local L = I.padLayout()
    local dx, dy = vx - L.cx, vy - L.cy
    local len = math.max(math.sqrt(dx * dx + dy * dy), L.r)
    I.knob = { dx / len, dy / len }
    if (dx * dx + dy * dy) > (L.r * 0.3) ^ 2 then finger.moved = true end
  elseif finger.moved and I.onDrag then
    I.onDrag("move", vx, vy, vy - finger.last)
  end
  finger.last = vy
end

-- x, y in the view, does it press, and where it came down. Of several fingers the first one counts as long as it stays.
local pen
function I.stylus()
  if I.device == "pad" then return nil end
  if I.device ~= "touch" then
    if not (love.mouse and love.mouse.getPosition) then return nil end
    local x, y = View.toVirtual(love.mouse.getPosition())
    return x, y, love.mouse.isDown(1), nil, nil
  end
  local f = pen and I.fingers[pen]
  if not f or not f.nowX or f.stick then
    pen, f = nil, nil
    for id, other in pairs(I.fingers) do
      if other.nowX and not other.stick then
        pen, f = id, other
      end
    end
  end
  if not f then return nil end
  return f.nowX, f.nowY, true, f.x, f.y
end

-- A round button: dark with a bright rim and a dark line around that, seen on light and on dark ground
local function disc(x, y, r, tint, fill)
  local lg = love.graphics
  lg.setColor(P.dark[1], P.dark[2], P.dark[3], fill)
  lg.circle("fill", x, y, r)
  lg.setLineWidth(4)
  lg.setColor(0, 0, 0, 0.45)
  lg.circle("line", x, y, r)
  lg.setLineWidth(2)
  lg.setColor(tint)
  lg.circle("line", x, y, r)
  lg.setLineWidth(1)
end

local AROUND = 5 -- px around a disc for its rim

-- The one for fast forward is filled while that is on
local function fast(b) return b.action == "fast" and Speed.now > 1 end
local function button(b)
  local lg, font = love.graphics, require("src.app").fonts.big
  disc(b.x, b.y, b.r, b.tint, down[b.action] and 0.95 or 0.62)
  lg.setFont(font)
  if fast(b) then
    lg.setColor(b.tint)
    lg.circle("fill", b.x, b.y, b.r - 2)
    lg.setColor(P.dark)
  else
    lg.setColor(1, 1, 1)
  end
  lg.printf(b.label, b.x - b.r, b.y - font:getHeight() / 2, b.r * 2, "center")
end
local function buttonKey(b)
  local t = b.tint
  return ("%s %s %s %g %g %g %g"):format(b.label, tostring(down[b.action]), tostring(fast(b)), b.r, t[1], t[2], t[3])
end
local function still(slot, keyOf, x, y, r, paint, ...)
  r = r + AROUND
  Stills.draw(slot, keyOf, x - r, y - r, 2 * r, 2 * r, paint, ...)
end
function I.drawButton(b) still("button." .. b.action, buttonKey, b.x, b.y, b.r, button, b) end

-- The four directions in one disc; the one that is held is brighter
local function cross(b)
  local lg, r = love.graphics, b.r
  disc(b.x, b.y, r, P.rim, 0.62)
  for i, action in ipairs({ "right", "down", "left", "up" }) do
    local a = (i - 1) * math.pi / 2
    local c, s = math.cos(a), math.sin(a)
    local function at(along, across) return b.x + c * along - s * across, b.y + s * along + c * across end
    local x1, y1 = at(r * 0.86, 0)
    local x2, y2 = at(r * 0.46, r * 0.3)
    local x3, y3 = at(r * 0.46, -r * 0.3)
    if down[action] then
      lg.setColor(0.45, 1, 0.6)
    else
      lg.setColor(1, 1, 1, 0.85)
    end
    lg.polygon("fill", x1, y1, x2, y2, x3, y3)
  end
  lg.setColor(1, 1, 1)
end
local function crossKey(b)
  return ("%g %s %s %s %s"):format(
    b.r,
    tostring(down.right),
    tostring(down.down),
    tostring(down.left),
    tostring(down.up)
  )
end
function I.drawCross(b) still("cross", crossKey, b.x, b.y, b.r, cross, b) end

local function stick(x, y, r) disc(x, y, r, P.rim, 0.4) end
local function knob(x, y, r)
  local lg = love.graphics
  lg.setColor(0, 0, 0, 0.45)
  lg.circle("fill", x, y, r + 1.5)
  lg.setColor(P.rim)
  lg.circle("fill", x, y, r)
end
local function sizeKey(_, _, r) return tostring(r) end

function I.drawPad()
  if not (I.device == "touch" and I.padVisible) then return end
  I.padShown = true
  local lg, L, k = love.graphics, I.padLayout(), I.knob or { 0, 0 }
  still("stick", sizeKey, L.cx, L.cy, L.r, stick, L.cx, L.cy, L.r)
  local x, y, r = L.cx + k[1] * L.r * 0.65, L.cy + k[2] * L.r * 0.65, P.stick.knob
  still("knob", sizeKey, x, y, r, knob, x, y, r)
  for _, b in ipairs(L.buttons) do
    I.drawButton(b)
  end
  lg.setColor(1, 1, 1)
end

-- Labels ----------------------------------------------------------------------
local Lang = require("src.lang")
-- "button.tap" is an id of lang/
local function word(name) return name:match("^button%.") and Lang.text(name) or name end

-- LÖVE 12 answers now and then with a broken letter instead of the name of the key at a place, sometimes even for
-- Escape. Keys with names of several letters are called like their place; a letter is one of A to Z (or of another
-- alphabet, but none with an accent).
local function believable(key, place)
  if #place > 1 and not place:match("^nonus") then return key == place end
  if #key == 1 then return key:match("^[%g ]$") ~= nil end
  if key:find("\239\191\189", 1, true) or not key:match("^[\194-\244][\128-\191]+$") then return false end
  return not (place:match("^%a$") and key:byte() < 196)
end

function I.label(binding)
  local kind, name = binding:match("^(%a+):(.+)$")
  if kind == "key" then
    local key = name
    for _ = 1, 3 do
      local ok, k = pcall(love.keyboard.getKeyFromScancode, name)
      if ok and believable(k, name) then
        key = k
        break
      end
    end
    if key == "return" then key = "enter" end
    return key:sub(1, 1):upper() .. key:sub(2)
  elseif kind == "pad" or kind == "axis" then
    return Pads.sign(I.pad, name) or name
  end
  return name
end

-- First binding of the action on the device in use; nil on touch, where the player taps the button itself.
function I.binding(action)
  local pad = I.device == "pad"
  for _, b in ipairs(I.bindings[action] or {}) do
    if b:match("^key:") == nil == pad and I.device ~= "touch" then return b end
  end
end

function I.hint(action)
  local b = I.binding(action)
  return b and I.label(b)
end

-- "Enter: use", or the sign of the button and the word
function I.named(key, text) return key .. (Pads.isSign(key) and " " or ": ") .. text end

-- The same for sentences on the screen: on touch, what the player does there instead.
local TOUCH = { primary = "button.tap", secondary = "X" }
function I.tell(action) return I.hint(action) or word(TOUCH[action] or "-") end

-- Rebinding -------------------------------------------------------------------
-- Calls done(binding) with the next key, button or stick direction instead of running its action.
function I.captureNext(done) I.capture = done end

-- Replaces the bindings of one action. A binding taken from another action is removed there.
function I.bind(action, list)
  assert(I.bindings[action], "unknown action " .. tostring(action))
  I.releaseAll()
  for other, l in pairs(I.bindings) do
    if other ~= action then
      for i = #l, 1, -1 do
        for _, b in ipairs(list) do
          if l[i] == b then
            table.remove(l, i)
            break
          end
        end
      end
    end
  end
  I.bindings[action] = list
  rebuild()
end

function I.save()
  local out = { "return {\n" }
  for action, list in pairs(I.bindings) do
    local q = {}
    for i, b in ipairs(list) do
      q[i] = ("%q"):format(b)
    end
    out[#out + 1] = ("  %s = { %s },\n"):format(action, table.concat(q, ", "))
  end
  out[#out + 1] = "}\n"
  return love.filesystem.write(FILE, table.concat(out))
end

-- Unknown actions and malformed bindings are skipped, so an old or hand-edited file cannot break the controls.
function I.load()
  if not love.filesystem.getInfo(FILE) then return end
  local ok, data = pcall(function()
    local chunk = love.filesystem.load(FILE)
    if setfenv then setfenv(chunk, {}) end
    return chunk()
  end)
  if not ok or type(data) ~= "table" then return end
  for action, list in pairs(data) do
    if I.bindings[action] and type(list) == "table" then
      local good = {}
      for _, b in ipairs(list) do
        if type(b) == "string" and (b:match("^key:.+$") or b:match("^pad:%a+$") or b:match("^axis:%a+[+-]$")) then
          good[#good + 1] = b
        end
      end
      I.bindings[action] = good
    end
  end
  -- An action that is newer than the file keeps its default, except for what the player already uses for something
  -- else.
  local taken = {}
  for action in pairs(data) do
    for _, b in ipairs(I.bindings[action] or {}) do
      taken[b] = true
    end
  end
  for action, list in pairs(I.bindings) do
    if data[action] == nil then
      for i = #list, 1, -1 do
        if taken[list[i]] then table.remove(list, i) end
      end
    end
  end
  rebuild()
end

return I
