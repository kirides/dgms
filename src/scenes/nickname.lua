-- A name for a Digimon with a new form in the DigiLab of Digimon Story: Lost Evolution, on the keyboard of the game.
-- Numbers: `nickname` of data/games/lostevo/digilab.lua, the keys: src/ui/keyboard.lua, typing: src/scenes/naming.lua.
local Scenes = require("src.core.scenes")
local Input = require("src.core.input")
local App = require("src.app")
local Sound = require("src.sound")
local St = require("src.state")
local Rules = require("data.rules")
local Naming = require("src.scenes.naming")
local Two = require("src.ui.twoscreens")
local Page = require("src.ui.page")
local Typed = require("src.typed")
local Pen = require("src.ui.pen")
local Signs = require("src.ui.digimonsigns")

local S = Page.kind()
local ENDS = 28 -- steps from "yes" to the dark

-- title: the sprite over the upper screen; page(): draws that screen, if it is not only the Digimon
function S.new(m, title, page)
  local self = Page.begin(S, { m = m, title = title, page = page })
  local max, own = Rules.names.digimon, App.content.species[m.id]
  self.keys = Naming.new({
    max = max,
    text = m.nick or Typed.unnamed(App.content, m),
    kept = Typed.kept(App.content, m),
    default = own.short or Naming.cut(own.name, 2 * max),
  })
  self.keys:turn("capitals") -- the keyboard of the game in every theme
  self.keys.row, self.keys.col = 1, 1
  self.keys.close = function(_, name)
    self:after(1, function() self:sound("box") end)
    self.name, self.question = name, 2 -- "I changed my mind"
  end
  return self
end

-- Stays dark so many steps until the tune begins and until it gets light
function S:rises(o)
  self:after(o.tune, function() Sound.music(App.content.game.lab.tune) end)
  return self:hold(o.hold)
end

function S:enter()
  Page.enter(self)
  Input.typing = true
end

function S:answer()
  self:sound("yes")
  if self.question == 2 then
    self.question = nil
    return
  end
  local m, kept = self.m, self.keys.kept
  if self.name ~= self.keys.def.text or m.nick and kept ~= self.keys.def.kept then
    St.rename(App.content, m, self.name, kept)
  end
  self:after(ENDS, function() self.bare = true end)
  self:darken(ENDS, function()
    Input.typing = false
    Scenes.pop()
  end)
end

-- Every key makes the sound of what it does
local MOVES = { left = true, right = true, up = true, down = true }
function S:act(a)
  local k = self.keys
  if self.question then
    if a == "primary" or a == "finish" then return self:answer() end
    if a == "up" or a == "down" then self:other(a) end
    return
  end
  if MOVES[a] then
    self:sound("move")
  elseif a == "secondary" or a == "delete" then
    self:sound("no")
  elseif a == "primary" then
    self:press()
    return
  end
  k:pressed(a)
end

function S:press()
  local k = self.keys
  local key = k.rows[k.row][k.col]
  local may = not key.char and (key.call ~= "finish" or k:ready()) or key.char and k:room()
  self:sound((not may or key.call == "delete") and "no" or "yes")
  k:press(key)
end

function S:typed(c)
  if not self.busy and not self.question then self.keys:typed(c) end
end

-- A key is pressed when the stylus leaves it, an answer at once
S.pointer, S.dragged, S.move = Pen.pointer, Pen.dragged, Pen.follow
function S:down(x, y)
  self.asked = self.question
  if self.asked then self:touch(x, y) end
end
function S:held() end
function S:up(x, y)
  if not self.asked then self:touch(x, y) end
end

function S:touch(x, y)
  if self.question then
    local i = self:answerAt(y)
    if i and i == self.question then return self:answer() end
    if i then
      self.question = i
      self:sound("move")
    end
    return
  end
  for i, r in ipairs(self.keys.rows) do
    for j, k in ipairs(r) do
      if x >= k.x and x < k.x + k.w and y >= k.y and y < k.y + k.h then
        self.keys.row, self.keys.col = i, j
        return self:press()
      end
    end
  end
end

-- Drawing -------------------------------------------------------------------------------------------------------------

function S:upper()
  if self.page then return self.page() end
  local o = self.look.nickname
  Two.sheet(self.look.ground)
  Two.sprite(o.ring.sprite, 0, self.t, o.ring.x, o.ring.y)
  Signs.stand(self.m.id, self.t, o.stands.x, o.stands.y)
  Two.sprite(self.title, 0, self.t, 0, 0)
end

-- What was typed is of wide letters, what is left of the name it had is not
function S:letters(text) return Typed.letters(text, self.keys.kept) end

local CALLS = { default = 1, clear = 2, finish = 3 }
function S:lower()
  local look, o, inks = self.look, self.look.nickname, Page.inks
  if self.question then
    Two.sheet(look.ground)
    if self.bare then return end
    local own = { Page.text("own", o.yes), Page.text("own", o.no) }
    return self:box(Page.text("own", o.sure, self:letters(self.name)), look.question.answers, self.question, own)
  end
  local keys = self.keys
  local key, small = keys.rows[keys.row][keys.col], keys.page == "small"
  Two.sheet(App.content.game.start.keyboard[keys.page])
  love.graphics.setColor(1, 1, 1)
  love.graphics.rectangle("fill", o.name.x, o.name.y, o.name.w, 16)
  Two.text(4, Page.text("own", o.title), { x = 64, y = 8, w = 128, align = "center", ink = inks.question })
  local typed = self:letters(keys.text)
  Two.text(0, typed, { x = o.name.x, y = o.name.y, ink = inks.answer })
  -- the lines below are for letters of one width, the one that is missing is where the next letter comes
  local n = math.floor(Two.width(0, typed) / o.marks.w)
  for k = 0, keys.def.max - 1 do
    local now = k == math.min(n, keys.def.max - 1)
    local how = now and o.marks.now or o.marks.other
    Two.sprite(o.marks.sprite, how, self.t, o.marks.x + o.marks.w * k, o.marks.y)
  end
  for k, x in ipairs(o.pages) do
    Two.sprite(o.pages.sprite, k - 1, self.t, x, o.pages.y)
  end
  local l = o.letters
  Two.sprite(l.sprite, l.sign, self.t, l.x, l.y)
  Two.sprite(l.sprite, small and l.cases.small or l.cases.capitals, self.t, l.cases.x, l.cases.y)
  Two.sprite(o.buttons.sprite, CALLS[key.call] or 0, self.t, o.buttons.x, o.buttons.y)
  if CALLS[key.call] then return end
  Two.sprite(o.cursor.sprite, key.w > 16 and o.cursor.case or o.cursor.key, self.t, key.x, key.y)
end

return S
