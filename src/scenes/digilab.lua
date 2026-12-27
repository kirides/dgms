-- The DigiLab of Digimon Story: Lost Evolution: six buttons on the lower screen, what the chosen one is for on the
-- upper one. Numbers: data/games/lostevo/digilab.lua.
local Scenes = require("src.core.scenes")
local Sound = require("src.sound")
local App = require("src.app")
local Two = require("src.ui.twoscreens")
local Page = require("src.ui.page")

local L = Page.kind()
local OPENS, HOLDS, SHUTS = 33, 11, 25 -- steps from a button to the dark, how long it stays; from "no" until the question is gone

function L.new(done)
  local self = Page.begin(L, { done = done, at = 1 })
  local b = self.look.buttons[1]
  self.x, self.y = b.x, b.y
  return self
end

function L:enter()
  Page.enter(self)
  Sound.music(App.content.game.lab.tune)
end

function L:resume()
  Page.enter(self)
  Sound.music(App.content.game.lab.tune)
  self.sure = nil
  self:light(nil, HOLDS)
end

-- The cursor goes half the way that is left
function L:move()
  local b = self.look.buttons[self.at]
  self.x, self.y = self.x + (b.x - self.x) / 2, self.y + (b.y - self.y) / 2
end

local PAGES = {
  plates = function() return require("src.scenes.platelist").new() end,
  sets = function() return require("src.scenes.platelist").new(true) end,
  trees = function()
    return require("src.scenes.treelist").new(nil, function(tree) return require("src.scenes.treewalk").new(tree) end)
  end,
  scans = function() return require("src.scenes.scanlist").new() end,
  loads = function() return require("src.scenes.digiload").new() end,
  own = function() return require("src.scenes.digimonlist").new(require("src.scenes.forms").new) end,
}

function L:open()
  local make = PAGES[self.look.buttons[self.at].opens]
  if not make then return self:sound("no") end
  self:sound("yes")
  self.sure = true
  self:darken(OPENS, function() Scenes.push(make():hold(HOLDS)) end)
end

function L:ask()
  self:sound("no")
  self:sound("box")
  self.question = 2 -- "No"
end

function L:answer()
  self:sound("yes")
  if self.question == 1 then
    return self:darken(nil, function()
      Scenes.pop()
      if self.done then self.done() end
    end)
  end
  self.busy = true
  self:after(SHUTS, function()
    self.question, self.busy = nil, false
  end)
end

function L:choose(i)
  self.at = i
  self:sound("move")
end

local STEP = { left = { -1, 0 }, right = { 1, 0 }, up = { 0, -1 }, down = { 0, 1 } }
function L:act(a)
  local d = STEP[a]
  if self.question then
    if a == "primary" then return self:answer() end
    if d and d[2] ~= 0 then
      self.question = 3 - self.question
      self:sound("move")
    end
  elseif d then
    local across = self.look.buttons.across
    local down = #self.look.buttons / across
    local x, y = (self.at - 1) % across, math.floor((self.at - 1) / across)
    self:choose((y + d[2]) % down * across + (x + d[1]) % across + 1)
  elseif a == "primary" then
    self:open()
  elseif a == "secondary" then
    self:ask()
  end
end

function L:touch(x, y)
  local look = self.look
  if self.question then
    for i, a in ipairs(look.question.answers) do
      if y >= a.y and y < a.y + 32 then
        if i == self.question then return self:answer() end
        self.question = i
        return self:sound("move")
      end
    end
    return
  end
  if Page.on(look.back, x, y) then return self:ask() end
  for i, b in ipairs(look.buttons) do
    if x >= b.x and y >= b.y and x < b.x + look.buttons.w and y < b.y + look.buttons.h then
      if i == self.at then return self:open() end
      return self:choose(i)
    end
  end
end

function L:upper()
  local look, about = self.look, self.look.about
  Two.sheet(look.ground)
  Two.sheet(about.sheet, about.x, about.y, about.part)
  Two.sprite(look.title, 0, self.t, 0, 0)
  if self.question then return end
  local text = Page.text("lab", look.buttons[self.at].text)
  Two.text(0, text, { x = about.text.x, y = about.text.y, w = 240, ink = Page.inks.plain })
end

function L:lower()
  local look = self.look
  Two.sheet(look.ground)
  for i, b in ipairs(look.buttons) do
    local how = not b.opens and "missing" or i == self.at and "chosen" or "free"
    Two.sprite(b.sprite, look.looks[how], self.t, b.x, b.y)
  end
  if self.question then return self:box(Page.text("lab", 6), look.question.answers, self.question) end
  local c = look.cursor
  Two.sprite(c.sprite, self.sure and c.sure or c.free, self.t, math.floor(self.x), math.floor(self.y))
  self:put(look.back)
end

return L
