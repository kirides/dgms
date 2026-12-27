-- What the pages have in common that are drawn on both screens of the original (src/ui/twoscreens.lua): 60 steps a
-- second, things that happen some steps later, getting dark and light again. A page has the functions
--   upper(), lower()    draw a screen
--   move()              one step of what moves by itself
--   act(action)         a button, while the page is not `busy`
--   touch(x, y)         the stylus on the lower screen, in px of it
local App = require("src.app")
local Input = require("src.core.input")
local Skin = require("src.ui.skin")
local Sound = require("src.sound")
local Two = require("src.ui.twoscreens")

local P = {}
P.__index = P
local FADE = 16 -- steps in which a page gets light, or dark
local DARK = FADE + 1 -- the first of them changes nothing yet when it gets dark
local LATE = 4 -- steps from a button to the dark, unless a page says how many
local HOLD = 8 -- steps in which a page stays dark before it gets light
local MOST = 6 -- steps in one picture

-- A kind of page: its functions are put into what this returns
function P.kind()
  local K = setmetatable({}, P)
  K.__index = K
  return K
end

function P.begin(K, o)
  local self = setmetatable(o, K)
  self.t, self.rest, self.dark, self.fade, self.to = 0, 0, 1, FADE, 1
  self.veil, self.veilTo = 0, 0 -- the same for the upper screen alone
  self.events, self.look = {}, App.content.game.lab.menu
  self:light()
  return self
end

function P:enter() Input.padVisible = false end
function P:quiet() return true end -- buttons and touches make the sounds of the page, not ours
function P:sound(name) Sound.effect(self.look.sounds[name]) end

function P:after(steps, f) self.events[#self.events + 1] = { at = self.t + steps, f = f } end

-- Gets light; nothing can be done until then. fade: in how many steps, hold: after how many; upper: the upper screen is
-- there at once after so many
function P:light(fade, hold, upper)
  if self.dark == 0 then
    self.busy = false
    return
  end
  self.upperAt = upper and self.t + upper
  self.busy, self.dawn = true, { at = self.t + (hold or HOLD), fade = fade or FADE }
end
-- The page that was just made stays dark for so many steps, and may get light in others than usual
function P:hold(steps, fade)
  self:light(fade, steps)
  return self
end
-- A page that says itself when it gets light and what happens until then
function P:await()
  self.events, self.busy, self.to, self.dawn = {}, true, 1, nil
end
local function dawns(self)
  local d = self.dawn
  if not d or self.t < d.at then return end
  self.to, self.fade, self.dawn = 0, d.fade, nil
  self:after(d.fade, function()
    self.busy, self.upperAt = false, nil
  end)
end
-- Gets dark after so many steps (nil: as usual), then f()
function P:darken(steps, f, fade)
  steps = steps or LATE
  if not fade then
    steps, fade = steps + 1, FADE
  end
  local function sets()
    self.to, self.fade = 1, fade
  end
  self.busy = true
  self:after(steps, sets)
  self:after(steps + fade, f)
end

-- Only the upper screen gets dark, f(), and light again, then done(). steps: from the button to the dark, hold: so long
-- it stays
function P:swap(f, done, steps, hold)
  local light = steps + DARK + hold
  self.busy = true
  self:after(steps + 1, function() self.veilTo = 1 end)
  self:after(steps + DARK, f)
  self:after(light, function() self.veilTo = 0 end)
  self:after(light + FADE, function()
    self.busy = false
    if done then done() end
  end)
end

-- What a button opens comes some steps later
function P:opens(steps, f)
  self.busy = true
  self:after(steps, function()
    self.busy = false
    f()
  end)
end

local function near(now, to, by) return to > now and math.min(1, now + by) or math.max(to, now - by) end

function P:update(dt)
  self.rest = math.min(MOST, self.rest + dt * 60)
  while self.rest >= 1 do
    self.rest, self.t = self.rest - 1, self.t + 1
    dawns(self)
    self.dark = near(self.dark, self.to, 1 / self.fade)
    self.veil = near(self.veil, self.veilTo, 1 / FADE)
    for i = #self.events, 1, -1 do
      if self.events[i].at <= self.t then table.remove(self.events, i).f() end
    end
    if self.move then self:move() end
  end
end

function P:pressed(action, isRepeat)
  if self.busy or isRepeat and (action == "primary" or action == "secondary" or action == "menu") then return end
  self:act(action)
end

function P:pointer(px, py)
  if self.busy then return end
  local _, lower = Two.place()
  local x, y = Two.at(lower, px, py)
  if Two.holds(x, y) then self:touch(x, y) end
end

function P:draw()
  Skin.background(self.t / 60)
  local upper, lower = Two.place()
  local dark = self.upperAt and self.t >= self.upperAt and 0 or self.dark
  Two.draw(upper, math.max(dark, self.veil), function() self:upper() end)
  Two.draw(lower, self.dark, function() self:lower() end)
end

-- Colours of the texts: { letters, edge }
local function ink(a, b, c, d, e, f)
  return { { a / 255, b / 255, c / 255 }, d and { d / 255, e / 255, f / 255 } or nil }
end
local function shaded(...)
  local out = {}
  for i, c in ipairs({ ... }) do
    out[i] = { c[1] / 255, c[2] / 255, c[3] / 255 }
  end
  return out
end
P.inks = {
  plain = ink(255, 255, 255, 123, 156, 173),
  dark = ink(255, 255, 255, 99, 99, 99),
  title = ink(255, 239, 0, 123, 115, 41),
  row = ink(255, 255, 255, 99, 99, 99),
  choice = ink(247, 255, 255, 140, 173, 197),
  missing = ink(123, 132, 132, 74, 90, 99),
  grey = ink(162, 162, 162, 97, 97, 97),
  head = shaded({ 65, 65, 65 }, { 65, 65, 65 }, { 251, 251, 251 }),
  value = ink(165, 247, 255, 0, 16, 255), -- names of the values
  higher = ink(25, 255, 255, 8, 165, 165), -- a value that rises, one that falls
  lower = ink(255, 32, 32, 164, 8, 16),
  question = ink(90, 90, 90),
  answer = ink(58, 66, 74, 123, 156, 173),
  -- letters that change from line to line: the edge first
  place = shaded({ 58, 123, 173 }, { 49, 239, 247 }, { 156, 255, 255 }, { 247, 255, 255 }),
  -- the largest letters, 15 values: 1 is the edge, 10 to 14 from the ends of a letter to its middle
  film = shaded(
    { 0, 0, 0 },
    { 251, 243, 0 },
    { 251, 243, 0 },
    { 251, 219, 0 },
    { 251, 203, 0 },
    { 251, 170, 0 },
    { 251, 203, 0 },
    { 251, 219, 0 },
    { 227, 178, 0 },
    { 227, 178, 0 },
    { 251, 243, 0 },
    { 251, 219, 0 },
    { 251, 203, 0 },
    { 251, 170, 0 },
    { 227, 178, 0 }
  ),
  small = shaded({ 58, 123, 173 }, { 251, 251, 251 }, { 251, 251, 251 }, { 251, 251, 251 }),
  off = shaded({ 99, 99, 173 }, { 165, 165, 165 }, { 197, 197, 197 }, { 247, 255, 255 }), -- `place`, of a grey row
  offRow = ink(165, 165, 165, 99, 99, 99),
  percent = shaded({ 58, 123, 173 }, { 49, 255, 247 }, { 156, 255, 255 }, { 255, 255, 255 }),
}

-- r, g, b in 31sts
function P.fill(x, y, w, h, r, g, b, alpha)
  love.graphics.setColor(r / 31, g / 31, b / 31, alpha or 1)
  love.graphics.rectangle("fill", x, y, w, h)
end

-- A sprite with a place { sprite, anim, x, y }, and whether it is touched
function P:put(o) Two.sprite(o.sprite, o.anim or 0, self.t, o.x, o.y) end
function P.on(o, x, y) return x >= o.x and x < o.x + o.w and y >= o.y end

function P.text(what, i, name) return App.content.restoration.text(what, i, name) end

-- The name of what one does not know yet
function P.unknown() return App.content.restoration.unknown end

-- Digits and signs as the wide letters of the game, 8 px each
local WIDE = { ["/"] = "／", ["%"] = "％", ["-"] = "－" }
for i = 0, 9 do
  WIDE[tostring(i)] = "\239\188" .. string.char(0x90 + i)
end
function P.wide(s) return (tostring(s):gsub("[%d/%%%-]", WIDE)) end
-- All letters and digits as the wide ones, of which J, L and Y take a px more: so are words that the original makes from
-- others, and what one types. A text with letters that the game lacks stays as it is: it is shown in another font.
function P.broad(s)
  if tostring(s):find("[\128-\255]") then return tostring(s) end
  return (
    tostring(s):gsub("%w", function(c)
      local n = c:byte() - 32
      return "\239" .. string.char(0xbc + math.floor(n / 64), 0x80 + n % 64)
    end)
  )
end
-- The same, letter by letter, so that the last ends at x
function P.cells(s, x, y, ink)
  s = tostring(s)
  for i = 1, #s do
    local c = s:sub(i, i)
    if c ~= " " then Two.text(0, P.wide(c), { x = x - 8 * (#s - i + 1), y = y, ink = ink }) end
  end
end

-- Why something is not possible, in the middle; arrow: a sprite with a place, if a button is asked for
function P:refuse(words, arrow)
  local o = self.look.refusal
  local _, more = words:gsub("\n", "")
  Two.sheet(o.sheet, 0, o.y, o.part)
  Two.text(0, words, { x = 32, y = o.text - 8 * more, w = 192, align = "center", ink = P.inks.answer })
  if arrow then self:put(arrow) end
end

-- A number in three places from x on, and of how many; what is empty is narrower than a digit
function P.places(n, x, y, ink, of)
  Two.text(0, P.wide(("%3d"):format(n) .. (of and ("/%3d"):format(of) or "")), { x = x, y = y, ink = ink })
end

-- A box with words, and with answers under it, of which one is chosen; texts: what the answers say if not what stands
-- in `answers`
function P:box(words, answers, chosen, texts)
  local q = self.look.question
  Two.sheet(q.sheet, 0, q.y, q.box)
  local font = answers and q.text.font or 0
  local _, more = words:gsub("\n", "")
  Two.text(font, words, {
    x = 8,
    y = q.text.y - 8 * more, -- in the middle
    w = 240,
    align = "center",
    ink = answers and P.inks.question or P.inks.answer,
  })
  for i, a in ipairs(answers or {}) do
    Two.sheet(q.sheet, 0, a.y, i == chosen and q.chosen or q.other)
    local text = texts and texts[i] or P.text("lab", a.text)
    Two.text(0, text, { x = 8, y = a.words, w = 240, align = "center", ink = P.inks.answer })
  end
end

-- The answer above or below, where there is one: `question` says which is chosen
function P:other(a)
  local to = a == "up" and 1 or 2
  if to == self.question then return end
  self.question = to
  self:after(2, function() self:sound("move") end)
end

-- Which answer of a box the stylus is on
function P:answerAt(y)
  for i, a in ipairs(self.look.question.answers) do
    if y >= a.y and y < a.y + 32 then return i end
  end
end

return P
