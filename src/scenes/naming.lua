-- Enter a name or a password: with the arrows or a stick on the keys, by tapping them, or by typing.
-- def = { title, max = letters, text = what stands there first, digits = only numbers, exact = all letters are needed,
-- default = what the key "Default" of the original's keyboard writes, or a function that returns it; else the text that
-- stands there first,
-- ask = is asked at the end whether the name is right, as in World DS, Dawn and Dusk: true, or whose nickname it is,
-- kept = how many letters of `text` nobody typed (src/typed.lua), else those that `default` begins with, too;
-- back = may be left without an answer, start = of a new game (its ground lies behind), done = function(text or nil, kept) }
local T = require("src.lang").text
local utf8 = require("utf8")
local View = require("src.core.view")
local Input = require("src.core.input")
local Scenes = require("src.core.scenes")
local G = require("src.gfx")
local App = require("src.app")
local Skin = require("src.ui.skin")
local Sound = require("src.sound")
local Layout = require("src.ui.layout")
local Keyboard = require("src.ui.keyboard")
local Question = require("src.ui.question")
local Typed = require("src.typed")
local Fixes = require("src.fixes")
local U = require("data.ui.naming")

local N = { overlay = true }
N.__index = N

function N.new(def)
  local self = setmetatable({ def = def, text = def.text or "", lost = "", row = 1, col = 1, t = 0 }, N)
  self.kept = def.kept or Typed.has(App.content) and Typed.common(self.text, self:own()) or 0
  if Keyboard.get() then -- the one of the original
    self:turn(def.digits and "digits" or "capitals")
    self.row = self:ready() and #self.rows or 1
    self.col = self:ready() and #self.rows[self.row] or 1
    return self
  end
  self.rows = {}
  for i, line in ipairs(def.digits and U.digits or U.rows) do
    self.rows[i] = {}
    for c in line:gmatch(".") do
      self.rows[i][#self.rows[i] + 1] = { label = c, char = c }
    end
  end
  local last = {}
  if not def.digits then last[1] = { label = T("name.space"), char = " " } end
  last[#last + 1] = { label = T("name.delete"), call = "delete" }
  last[#last + 1] = { label = T("name.done"), call = "finish" }
  self.rows[#self.rows + 1] = last
  if self:ready() then
    self.row, self.col = #self.rows, #last
  end -- a name is there already: begin on "Done"
  return self
end

-- The first letters of a name, as many as fit
function N.cut(text, max)
  local at = utf8.offset(text, max + 1)
  return at and text:sub(1, at - 1) or text
end

-- A name for Digimon m, new or in a new form. The name it goes by stands there; left like that, nothing changes. done()
-- in the end.
function N.digimon(m, done)
  local own, max = App.content.species[m.id].name, require("data.rules").names.digimon
  local text = N.cut(m.nick or m.name or own, max)
  Scenes.push(N.new({
    title = T("begin.nickname", own),
    max = max,
    text = text,
    default = N.cut(own, max),
    ask = own,
    back = true,
    kept = Typed.kept(App.content, m),
    done = function(name, kept)
      if name and name ~= text then require("src.state").rename(App.content, m, name, kept) end
      done()
    end,
  }))
end

function N:enter()
  Input.padVisible = false
  Input.typing = true
end

function N:resume() self:enter() end

local function length(s) return utf8.len(s) or #s end
local function trim(s) return s:match("^%s*(.-)%s*$") end
function N:ready()
  local n = length(self.def.digits and self.text or trim(self.text))
  return n > 0 and (not self.def.exact or n == self.def.max)
end

-- How far the name reaches, in letters or, in Lost Evolution, in cells
function N:reach()
  if not Typed.has(App.content) or self.def.digits then return length(self.text) end
  return Typed.cells(self.text, self.kept) + length(self.lost)
end
function N:room() return self:reach() < self.def.max end

-- The keyboard of Lost Evolution fills and clears whole cells (0x0223A948 while it is open). When the suggestion has an
-- odd number of letters, the next one comes after the end of the name: it takes up room, but is not seen and not part
-- of the name. And "DEL" takes two letters of the suggestion at once.
local function byCells()
  local game = App.content and App.content.game
  return Typed.has(App.content) and Fixes.has(game, "keyboard") and not Fixes.on(game, "keyboard")
end

-- Another page of the keyboard of the original
function N:turn(page)
  self.page, self.rows = page, Keyboard.rows(page)
end
function N:capitals() self:turn("capitals") end
function N:small() self:turn("small") end
function N:clear()
  self.text, self.kept, self.lost = "", 0, ""
end
function N:own()
  local own = self.def.default or self.def.text or ""
  return type(own) == "function" and own() or own
end
function N:default()
  self.text = self:own()
  self.kept, self.lost = length(self.text), ""
end

function N:add(c)
  if not self:room() then
    if self.def.digits then return end
    self:replace() -- the originals write over the last one
  end
  if byCells() and self.kept % 2 == 1 and self.kept == length(self.text) then
    self.lost = self.lost .. c
  else
    self.text = self.text .. c
  end
end

local function shorter(text, n)
  local at = utf8.offset(text, -n)
  return at and text:sub(1, at - 1) or ""
end
-- Takes the last cell away, whatever is in it
function N:replace()
  local own = self.kept > 0 and self.kept == length(self.text)
  if self.lost ~= "" then
    self.lost = shorter(self.lost, 1)
  else
    self.text = shorter(self.text, own and self.kept % 2 == 0 and 2 or 1)
  end
  self.kept = math.min(self.kept, length(self.text))
end
function N:delete()
  if self.lost ~= "" then
    self.lost = shorter(self.lost, 1)
    return
  end
  local two = byCells() and self.kept > 0 and self.kept == length(self.text) and self.kept % 2 == 0
  self.text = shorter(self.text, two and 2 or 1)
  self.kept = math.min(self.kept, length(self.text))
end

function N:close(answer)
  Input.typing = false
  Scenes.pop()
  if self.def.done then self.def.done(answer, self.kept) end
end

function N:finish()
  if not self:ready() then return end
  local ask, name = self.def.ask, trim(self.text)
  if ask and not self.page then -- Lost Evolution asks in its own way, or not
    self.question = Question.new(ask == true and T("name.sure", name) or T("name.suredigimon", name, ask))
    Input.typing = false
  else
    self:close(name)
  end
end

-- What the player says to the question whether the name is right
function N:answered(yes)
  if yes == nil then return end
  if yes == "move" then return Sound.answer("move") end
  self.question, Input.typing = nil, true
  Sound.answer(yes and "ok" or "back")
  if yes then self:close(trim(self.text)) end
end

function N:press(key)
  if key.char then
    self:add(key.char)
  else
    self[key.call](self)
  end
end

-- A key of the real keyboard; Return then means "done" until the arrows are used again. Only what the game's own
-- keyboard has.
function N:typed(c)
  if self.page == "capitals" and c:match("%l") or self.page == "small" and c:match("%u") then
    self:turn(c:match("%l") and "small" or "capitals")
  end
  for _, r in ipairs(self.rows) do
    for _, k in ipairs(r) do
      if k.char == c then
        self.typing = true
        return self:add(c)
      end
    end
  end
end

-- To the key "Done", from where the confirm button ends it
function N:toDone()
  for i, r in ipairs(self.rows) do
    for j, k in ipairs(r) do
      if k.call == "finish" then
        self.row, self.col = i, j
      end
    end
  end
end

-- What stands on a key; on "Done" with a controller also the button that leads there
function N.label(key)
  local button = key.call == "finish" and Input.device == "pad" and Input.hint("menu")
  return button and Input.named(button, key.label) or key.label
end

function N:pressed(a, isRepeat)
  if self.question then return self:answered(self.question:pressed(a, isRepeat)) end
  local r = self.rows[self.row]
  if a ~= "finish" and a ~= "delete" then self.typing = false end
  if a == "left" then
    self.col = (self.col - 2) % #r + 1
  elseif a == "right" then
    self.col = self.col % #r + 1
  elseif a == "up" or a == "down" then
    local to = (self.row - 1 + (a == "up" and -1 or 1)) % #self.rows + 1
    -- the key above or below
    self.col = self.page and Keyboard.nearest(self.rows[to], r[self.col])
      or Layout.clamp(math.floor((self.col - 0.5) / #r * #self.rows[to]) + 1, 1, #self.rows[to])
    self.row = to
  elseif a == "delete" then
    self:delete()
  elseif isRepeat then
    return
  elseif a == "finish" then
    if self.typing then
      self:finish()
    else
      self:press(r[self.col])
    end -- Return
  elseif a == "primary" then
    self:press(r[self.col])
  elseif a == "menu" then
    self:toDone()
  elseif a == "secondary" then
    if self.text ~= "" then
      self:delete()
    elseif self.def.back then
      self:close(nil)
    end
  end
end

function N:pointer(x, y)
  if self.question then return self:answered(self.question:pointer(x, y)) end
  for _, k in ipairs(self.keys or {}) do
    if x >= k.x and x <= k.x + k.w and y >= k.y and y <= k.y + k.h then
      self.row, self.col = k.row, k.col
      return self:press(k.key)
    end
  end
  local b = self.cross
  local more = Input.touchMode and 10 or 0
  if b and x >= b[1] - more and x <= b[1] + 22 + more and y >= b[2] - more and y <= b[2] + 22 + more then
    self:close(nil)
  end
end

function N:update(dt) self.t = self.t + dt end

function N:draw()
  local lg, W, H, size, step = love.graphics, View.w, View.h, U.key, U.key + U.gap
  if self.page then
    self.keys, self.cross = Keyboard.draw(self)
    return
  end
  local look, C = Skin.dress(), Skin.colours
  lg.setColor(0, 0, 0, 0.55)
  lg.rectangle("fill", 0, 0, W, H)
  local touch = Input.touchMode -- broad keys for a finger, and no line about the real ones
  local broad = touch and math.min(U.broad, math.floor((W - 60) / #self.rows[1]) - U.gap) or size
  local wide = math.max(#self.rows[1], 8) * (broad + U.gap) - U.gap
  local w, h = wide + 32, 90 + #self.rows * step + (touch and 6 or 36)
  local x, y = math.floor((W - w) / 2), math.floor((H - h) / 2)
  G.panel(x, y, w, h, 1)
  G.text(self.def.title, x + 16, y + 12, { 1, 0.9, 0.5 }, App.fonts.normal)
  self.cross = self.def.back and Input.device ~= "pad" and { x + w - 32, y + 8 } or nil
  if self.cross then
    lg.setColor(C.cross)
    lg.rectangle("fill", x + w - 32, y + 8, 22, 22, 4, 4)
    lg.setFont(App.fonts.normal)
    lg.setColor(1, 1, 1)
    lg.printf("X", x + w - 32, y + 12, 22, "center")
  end
  -- one line per letter
  local box = math.min(24, (wide - 10) / self.def.max)
  local bx, at = x + (w - box * self.def.max) / 2, 0
  lg.setFont(App.fonts.big)
  for i = 1, self.def.max do
    local on = i == math.min(self.def.max, length(self.text) + 1)
    lg.setColor(C.keyLine[1], C.keyLine[2], C.keyLine[3], on and 0.6 + 0.4 * math.sin(self.t * 6) or 0.5)
    lg.rectangle("fill", bx + (i - 1) * box + 2, y + 66, box - 4, 2)
  end
  lg.setColor(1, 1, 1)
  for _, c in utf8.codes(self.text) do
    lg.printf(utf8.char(c), bx + at * box, y + 42, box, "center")
    at = at + 1
  end

  self.keys = {}
  for i, r in ipairs(self.rows) do
    local last = i == #self.rows
    local kw = last and (wide + U.gap) / #r - U.gap or broad
    local left = x + 16 + (last and 0 or (wide - (#r * (broad + U.gap) - U.gap)) / 2)
    for j, k in ipairs(r) do
      local key =
        { x = left + (j - 1) * (kw + U.gap), y = y + 82 + (i - 1) * step, w = kw, h = size, row = i, col = j, key = k }
      self.keys[#self.keys + 1] = key
      local on = i == self.row and j == self.col
      lg.setColor(on and C.keyOn or C.key)
      lg.rectangle("fill", key.x, key.y, key.w, key.h, look and 0 or 4, look and 0 or 4)
      if look and on then
        lg.setColor(C.chosenEdge)
        lg.rectangle("line", key.x + 0.5, key.y + 0.5, key.w - 1, key.h - 1)
      end
      lg.setFont(last and App.fonts.normal or App.fonts.talk)
      lg.setColor(1, 1, 1, k.call == "finish" and not self:ready() and 0.35 or 1)
      lg.printf(N.label(k), key.x, key.y + (last and 7 or 5), key.w, "center")
    end
  end
  if self.question then return self.question:draw() end
  if touch then return end
  G.text(
    Input.named(
      self.typing and Input.device == "key" and "Return" or Input.tell("primary"),
      T(self.typing and Input.device == "key" and "key.done" or "key.press")
    )
      .. "   "
      .. Input.named(Input.hint("secondary") or T("name.delete"), T("key.delete")),
    x + 16,
    y + h - 20,
    { 0.7, 0.8, 0.9 },
    App.fonts.small
  )
end

return N
