-- A name for a Digimon with a new form in the DigiLab of Digimon Story: Lost Evolution, on the keyboard of the game.
-- Numbers: `nickname` of data/games/lostevo/digilab.lua, the keys: src/ui/keyboard.lua, typing: src/scenes/naming.lua.
local utf8 = require("utf8")
local Scenes = require("src.core.scenes")
local Input = require("src.core.input")
local App = require("src.app")
local St = require("src.state")
local Rules = require("data.rules")
local Naming = require("src.scenes.naming")
local Two = require("src.ui.twoscreens")
local Page = require("src.ui.page")
local Signs = require("src.ui.digimonsigns")

local S = Page.kind()

function S.new(m)
  local self = Page.begin(S, { m = m })
  local max = Rules.names.digimon
  self.keys = Naming.new({
    max = max,
    text = Naming.cut(m.nick or m.name, max),
    default = Naming.cut(App.content.species[m.id].name, max),
  })
  self.keys:turn("capitals") -- the keyboard of the game in every theme
  self.keys.row, self.keys.col = #self.keys.rows, 3
  self.keys.close = function(_, name)
    self:sound("box")
    self.name, self.question = name, 2 -- "I changed my mind"
  end
  return self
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
  if self.name ~= self.keys.def.text then St.rename(App.content, self.m, self.name) end
  self:darken(0, function()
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
    if a == "up" or a == "down" then
      self.question = 3 - self.question
      self:sound("move")
    end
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

function S:touch(x, y)
  if self.question then
    for i, a in ipairs(self.look.question.answers) do
      if y >= a.y and y < a.y + 32 then
        if i == self.question then return self:answer() end
        self.question = i
        return self:sound("move")
      end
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
  local o = self.look.nickname
  Two.sheet(self.look.ground)
  Two.sprite(o.ring.sprite, 0, self.t, o.ring.x, o.ring.y)
  Signs.stand(self.m.id, self.t, o.stands.x, o.stands.y)
  Two.sprite(self.look.own.title, 0, self.t, 0, 0)
end

local CALLS = { default = 1, clear = 2, finish = 3 }
function S:lower()
  local look, o, inks = self.look, self.look.nickname, Page.inks
  if self.question then
    Two.sheet(look.ground)
    return self:box(Page.text("own", o.sure, self.name), {
      { text = Page.text("own", o.yes), y = look.question.answers[1].y, words = look.question.answers[1].words },
      { text = Page.text("own", o.no), y = look.question.answers[2].y, words = look.question.answers[2].words },
    }, self.question)
  end
  local keys = self.keys
  local key, small = keys.rows[keys.row][keys.col], keys.page == "small"
  Two.sheet(App.content.game.start.keyboard[keys.page])
  Two.text(4, Page.text("own", o.title), { x = 64, y = 8, w = 128, align = "center", ink = inks.question })
  local i, n = 0, utf8.len(keys.text) or #keys.text
  for c in keys.text:gmatch("[%z\1-\127\194-\244][\128-\191]*") do
    Two.text(0, Page.wide(c), { x = o.name.x + o.marks.w * i, y = o.name.y, ink = inks.answer })
    i = i + 1
  end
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
