-- Input as named actions. Bindings live in data/input.lua; scenes never see keys or buttons:
--   scene:pressed(action, isRepeat)   once per press; held directions also repeat with isRepeat = true
--   scene:pointer(x, y)               click or tap in view coordinates; a tap counts when the finger goes up where it
--                                     came down
--   scene:dragged(kind, x, y, dy)     a finger that moves, where there is no list (src/ui/list.lua): "start", "move",
--     "end". Without it, it is up and down
--   Input.isDown(action), Input.move()   held state; move() is an analog vector of length 0..1
--   scene:typed(text)                 letters, while Input.typing is set; Backspace and Return then are "delete" and
--                                     "finish"
--   Input.hint(action)                label of the binding for the device in use ("Return", "A", "Cross")
local View = require("src.core.view")
local Config = require("data.input")

local I = { device = "key", touchMode = false, padVisible = false, bindings = {}, config = Config, fingers = {} }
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

-- Forget everything held, e.g. when the window loses focus and the release events never arrive.
function I.releaseAll()
  axes = {}
  I.fingers = {}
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

-- Keys and d-pads give full strength; sticks keep their analog value, read directly for a round deadzone.
function I.move()
  local function digital(action)
    for s in pairs(sources[action] or {}) do
      if not s:find("^axis") then return 1 end
    end
    return 0
  end
  local x, y = digital("right") - digital("left"), digital("down") - digital("up")
  local function analog(action)
    local best = 0
    for _, b in ipairs(I.bindings[action] or {}) do
      local axis, sign = b:match("^axis:(%a+)([+-])$")
      if axis then
        for id, v in pairs(axes) do
          if id:match(":(%a+)$") == axis then best = math.max(best, sign == "+" and v or -v) end
        end
      end
    end
    return best
  end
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

-- LÖVE events -----------------------------------------------------------------
function I.keypressed(scancode, isRepeat)
  if isRepeat then return end
  if scancode ~= "acback" then I.device = "key" end -- that is the back gesture of a phone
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
  I.device, I.pad = "pad", js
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
      I.device, I.pad = "pad", js
      feed("axis:" .. axis .. sign, source, v)
    elseif on and v <= Config.release then
      I.axisOn[source] = nil
      feed("axis:" .. axis .. sign, source, nil)
    end
  end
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
    I.device = "key"
  end
end

function I.mousepressed(x, y)
  I.capture = nil -- a click or tap calls off waiting for a new key
  I.device = "key"
  if I.onPointer then I.onPointer(View.toVirtual(x, y)) end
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

-- spot: a button { x, y, r, action } that a scene has on the screen in this frame; it acts as soon as the finger is
-- down
function I.touch(id, x, y, kind)
  local vx, vy = View.toVirtual(x, y)
  local source, finger = "touch:" .. tostring(id), I.fingers[id]
  if kind == "released" then
    I.fingers[id] = nil
    if I.padTouch == id then
      I.padTouch, I.padAt, I.knob = nil, nil, nil
    end
    releaseWhere(function(s) return s == source end)
    if finger and finger.moved then
      if not finger.stick and I.onDrag then I.onDrag("end", vx, vy, 0) end
    elseif finger and not finger.idle and I.onPointer then
      I.onPointer(finger.x, finger.y)
    end
    return
  end
  if kind == "pressed" then
    I.capture = nil
    I.touchMode, I.device = true, "touch"
    local L = I.padLayout()
    if I.padVisible and I.padShown then
      local b = onButton(L, vx, vy)
      if b then return set(b.action, source, 1) end
    end
    local own = I.spot
    if own and (vx - own.x) ^ 2 + (vy - own.y) ^ 2 <= own.r ^ 2 then return set(own.action, source, 1) end
    finger = { x = vx, y = vy, last = vy }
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
  end
  if not finger then return end
  if not finger.moved and (vx - finger.x) ^ 2 + (vy - finger.y) ^ 2 > P.slip ^ 2 then
    finger.moved = true
    if not finger.stick and I.onDrag then I.onDrag("start", finger.x, finger.y, 0) end
  end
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

function I.drawButton(b)
  local lg, font = love.graphics, require("src.app").fonts.big
  disc(b.x, b.y, b.r, b.tint, down[b.action] and 0.95 or 0.62)
  lg.setFont(font)
  lg.setColor(1, 1, 1)
  lg.printf(b.label, b.x - b.r, b.y - font:getHeight() / 2, b.r * 2, "center")
end

function I.drawPad()
  if not (I.touchMode and I.device == "touch" and I.padVisible) then return end
  I.padShown = true
  local lg, L, k = love.graphics, I.padLayout(), I.knob or { 0, 0 }
  disc(L.cx, L.cy, L.r, P.rim, 0.4)
  lg.setColor(0, 0, 0, 0.45)
  lg.circle("fill", L.cx + k[1] * L.r * 0.65, L.cy + k[2] * L.r * 0.65, P.stick.knob + 1.5)
  lg.setColor(P.rim)
  lg.circle("fill", L.cx + k[1] * L.r * 0.65, L.cy + k[2] * L.r * 0.65, P.stick.knob)
  for _, b in ipairs(L.buttons) do
    I.drawButton(b)
  end
  lg.setColor(1, 1, 1)
end

-- Labels ----------------------------------------------------------------------
local Lang = require("src.lang")
-- "button.tap" is an id of lang/
local function word(name) return name:match("^button%.") and Lang.text(name) or name end
local PAD = {
  dpup = "button.up",
  dpdown = "button.down",
  dpleft = "button.left",
  dpright = "button.right",
  start = "Start",
  back = "Back",
  leftshoulder = "LB",
  rightshoulder = "RB",
  triggerleft = "LT",
  triggerright = "RT",
  leftstick = "LS",
  rightstick = "RS",
  a = "A",
  b = "B",
  x = "X",
  y = "Y",
}
local AXIS = {
  ["leftx-"] = "button.stickleft",
  ["leftx+"] = "button.stickright",
  ["lefty-"] = "button.stickup",
  ["lefty+"] = "button.stickdown",
  ["rightx-"] = "button.stick2left",
  ["rightx+"] = "button.stick2right",
  ["righty-"] = "button.stick2up",
  ["righty+"] = "button.stick2down",
  ["triggerleft+"] = "LT",
  ["triggerright+"] = "RT",
}
local STYLE = {
  playstation = {
    a = "button.cross",
    b = "button.circle",
    x = "button.square",
    y = "button.triangle",
    leftshoulder = "L1",
    rightshoulder = "R1",
    triggerleft = "L2",
    triggerright = "R2",
    leftstick = "L3",
    rightstick = "R3",
    start = "Options",
    back = "Share",
  },
  nintendo = {
    leftshoulder = "L",
    rightshoulder = "R",
    triggerleft = "ZL",
    triggerright = "ZR",
    start = "+",
    back = "-",
  },
}

local function padStyle(js)
  if not js then return {} end
  local kind = (js.getGamepadType and js:getGamepadType() or "") .. " " .. js:getName()
  kind = kind:lower()
  if kind:find("ps%d") or kind:find("playstation") or kind:find("dualsense") or kind:find("dualshock") then
    return STYLE.playstation
  end
  if kind:find("nintendo") or kind:find("joycon") or kind:find("switch") then return STYLE.nintendo end
  return {}
end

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
  elseif kind == "pad" then
    return word(padStyle(I.pad)[name] or PAD[name] or name)
  elseif kind == "axis" then
    return word(AXIS[name] or name)
  end
  return name
end

-- First binding of the action on the device in use; nil on touch, where the player taps the button itself.
function I.hint(action)
  if I.device == "touch" then return nil end
  for _, b in ipairs(I.bindings[action] or {}) do
    if b:match("^" .. I.device .. ":") then return I.label(b) end
  end
end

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
