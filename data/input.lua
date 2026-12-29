-- Default controls. The game only knows the action names on the left; every action takes any number of bindings:
--   "key:<scancode>"   a key by its position, so WASD also works on AZERTY (LÖVE scancode names)
--   "pad:<button>"     a controller button (LÖVE gamepad names: a = bottom, b = right, x = left, y = top)
--   "axis:<axis>+/-"   a stick or trigger direction
-- A player's own controls are saved to bindings.lua in the save folder and replace the ones here per action.
local vita = love ~= nil and love._os == "Vita" -- it has no triggers, and its sticks are no buttons
return {
  bindings = {
    up = { "key:w", "key:up", "pad:dpup", "axis:lefty-" },
    down = { "key:s", "key:down", "pad:dpdown", "axis:lefty+" },
    left = { "key:a", "key:left", "pad:dpleft", "axis:leftx-" },
    right = { "key:d", "key:right", "pad:dpright", "axis:leftx+" },
    primary = { "key:return", "key:space", "key:z", "key:kpenter", "pad:a" }, -- confirm, interact
    secondary = { "key:escape", "key:x", "key:backspace", "key:acback", "pad:b" }, -- cancel, back
    menu = { "key:tab", "key:c", "pad:start", "pad:y" },
    tab_prev = { "key:q", "key:pageup", "pad:leftshoulder" },
    tab_next = { "key:e", "key:pagedown", "pad:rightshoulder" },
    farm = { "key:v", "pad:back" }, -- at the top right: minimap, farm, or neither and a finger moves the view
    flat = { "key:g" }, -- places in 3D, or the pictures of the game, to compare them while one plays
    fullscreen = { "key:f11" },
    perf = { "key:f3", vita and "axis:rightx-" or nil }, -- frames per second, all numbers, off (src/perf.lua)
    -- fast forward (src/speed.lua): on and off, one step faster, one step slower.
    -- Keys go by position: the plus and minus of a US keyboard, of the number pad and of a German keyboard.
    fast = { "key:f", vita and "axis:rightx+" or "pad:rightstick" },
    faster = { "key:kp+", "key:=", "key:]", vita and "axis:righty-" or "axis:triggerright+" },
    slower = { "key:kp-", "key:-", "key:/", vita and "axis:righty+" or "axis:triggerleft+" },
  },
  deadzone = 0.22, -- stick travel ignored around the centre
  press = 0.55,
  release = 0.40, -- stick or trigger travel that counts as a press, and as letting go
  repeatDelay = 0.40,
  repeatRate = 0.10, -- held directions repeat in lists, in seconds
  -- Stick and buttons on a touch screen, in px of the view (300 high on a phone, about 0.2 mm each). x, y: the middle,
  -- from the right or left edge and from the bottom. A phone takes about 30 px at each edge for gestures of its own.
  pad = {
    -- part: it also comes to a finger left of and below this share of the view
    stick = { x = 84, y = 80, r = 42, knob = 19, part = { 0.42, 0.4 } },
    buttons = {
      { action = "primary", label = "A", x = 64, y = 92, r = 27, tint = { 0.45, 1, 0.6 } },
      { action = "secondary", label = "B", x = 128, y = 58, r = 24, tint = { 1, 0.62, 0.5 } },
      { action = "fast", label = ">>", x = 140, y = 122, r = 17, tint = { 1, 0.85, 0.4 } },
    },
    edge = 24,
    around = 9,
    slip = 8, -- free at the edges; so far beside a button still counts; a finger that moves less than `slip` taps
    dark = { 0.03, 0.06, 0.14 },
    rim = { 0.95, 0.98, 1 },
  },
}
