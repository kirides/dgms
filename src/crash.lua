-- The screen after an error, in place of LÖVE's blue one: what happened, and buttons that a finger, the mouse, keys and
-- a controller can use. It needs as little of the game as possible, because anything may be broken: only the words and
-- the bug report come from there, and each has something to fall back to.
local Log = require("src.log")
local C = {}
local lg = love.graphics

local WORDS = {
  ["crash.title"] = "The game has stopped with an error",
  ["crash.again"] = "Start again",
  ["crash.kept"] = "The game goes on from shortly before this.",
}
local function T(id, ...)
  local ok, text = pcall(require("src.lang").text, id, ...)
  return ok and type(text) == "string" and text ~= id and text or WORDS[id] or id
end

local function attempt(self, f, ...)
  local ok, why = pcall(f, ...)
  if not ok then self.note = tostring(why) end
end

local KEYS = { left = -1, up = -1, dpleft = -1, dpup = -1, right = 1, down = 1, dpright = 1, dpdown = 1 }
local CHOOSE = { ["return"] = true, kpenter = true, space = true, z = true, a = true }

-- message: of the error; kept: whether the game can go on from shortly before
function C.new(message, kept)
  local self = { message = Log.clean(message), sel = 1, boxes = {}, kept = kept }
  self.buttons = {
    {
      T("crash.again"),
      function()
        if require("src.web").on then
          require("src.web").reload()
        else
          self.result = "restart"
        end
      end,
    },
  }
  local ok, rows = pcall(require("src.report").rows, function(text) self.note = text end)
  for _, r in ipairs(ok and rows or {}) do
    self.buttons[#self.buttons + 1] = { r.label, r.act }
  end
  return setmetatable(self, { __index = C })
end

function C:press(i)
  self.sel, self.note = i, nil
  attempt(self, self.buttons[i][2])
end

function C:key(k)
  if KEYS[k] then
    self.sel = (self.sel - 1 + KEYS[k]) % #self.buttons + 1
  elseif CHOOSE[k] then
    self:press(self.sel)
  end
end

function C:tap(x, y)
  for i, b in ipairs(self.boxes) do
    if x >= b[1] and x <= b[1] + b[3] and y >= b[2] and y <= b[2] + b[4] then return self:press(i) end
  end
end

function C:draw()
  local W, H = lg.getDimensions()
  local size = math.max(12, math.floor(math.min(H / 22, W / 34)))
  if self.size ~= size then
    self.size, self.big, self.font = size, lg.newFont(math.floor(size * 1.5)), lg.newFont(size)
  end
  local pad, high = size * 1.5, size * 2.6
  lg.origin()
  lg.clear(0.027, 0.071, 0.149)
  lg.setColor(1, 0.541, 0.122)
  lg.setFont(self.big)
  lg.printf(T("crash.title"), pad, pad, W - 2 * pad)
  local _, head = self.big:getWrap(T("crash.title"), W - 2 * pad)
  local y = pad + #head * self.big:getHeight() + size / 2
  lg.setFont(self.font)
  lg.setColor(0.9, 0.94, 1)
  local bottom = H - pad - high - size * 1.8
  lg.setScissor(0, y, W, math.max(0, bottom - y))
  lg.printf(self.message, pad, y, W - 2 * pad)
  lg.setScissor()
  local note = self.note or self.kept and T("crash.kept")
  lg.setColor(0.341, 0.949, 0.529)
  if note then lg.printf(note, pad, bottom + size * 0.2, W - 2 * pad) end
  local w = (W - 2 * pad - size * (#self.buttons - 1)) / #self.buttons
  for i, b in ipairs(self.buttons) do
    local x, on = pad + (i - 1) * (w + size), self.sel == i
    self.boxes[i] = { x, H - pad - high, w, high }
    lg.setColor(on and { 1, 0.541, 0.122 } or { 0.1, 0.25, 0.44 })
    lg.rectangle("fill", x, H - pad - high, w, high, size / 3, size / 3)
    lg.setColor(on and { 0.1, 0.05, 0 } or { 0.9, 0.94, 1 })
    local wide = math.max(1, w - size)
    local _, rows = self.font:getWrap(b[1], wide)
    lg.printf(b[1], x + (w - wide) / 2, H - pad - high / 2 - #rows * self.font:getHeight() / 2, wide, "center")
  end
  lg.setColor(1, 1, 1)
end

-- What LÖVE runs instead of the game: called for each picture, until it returns something.
function C:loop()
  love.event.pump()
  for name, a, b, c, d, e, f in love.event.poll() do
    if name == "quit" then return a or 1 end
    if name == "keypressed" then
      if a == "escape" then return 1 end
      self:key(a)
    elseif name == "gamepadpressed" then
      self:key(b)
    elseif name == "touchpressed" then
      self:tap(b, c)
    elseif name == "mousepressed" and not d then -- d: made of a touch
      self:tap(a, b)
    elseif not name:match("^key") and not name:match("^mouse") and not name:match("^touch") and love.handlers[name] then
      -- the answer of a file dialog comes this way; nothing of the game may run any more
      if not love[name] then pcall(love.handlers[name], a, b, c, d, e, f) end
    end
  end
  if self.result then return self.result end
  if lg.isActive() then
    self:draw()
    lg.present()
  end
  love.timer.sleep(0.03)
end

-- Ready to run. Raises an error when there is no window to show anything in.
function C.show(message, kept)
  assert(lg.isCreated() and love.window.isOpen(), "no window")
  local self = C.new(message, kept)
  lg.reset()
  if love.mouse then
    love.mouse.setVisible(true)
    love.mouse.setGrabbed(false)
  end
  if love.audio then love.audio.stop() end
  if love.keyboard then love.keyboard.setTextInput(false) end
  self:draw()
  return function() return self:loop() end
end

return C
