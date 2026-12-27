-- The list of the evolution trees in the DigiLab of Digimon Story: Lost Evolution, with the Digimon that stand for the
-- chosen one. Numbers: data/games/lostevo/digilab.lua.
local Scenes = require("src.core.scenes")
local App = require("src.app")
local Sound = require("src.sound")
local Two = require("src.ui.twoscreens")
local Page = require("src.ui.page")
local List = require("src.ui.pagelist")

local L = Page.kind()
List.stylus(L)

-- title: the sprite with the name of the page; open(tree) -> the page of a tree; over(): is there nothing more to choose
-- when that page is left
function L.new(title, open, over)
  local self = Page.begin(L, { open = open, over = over })
  self.title = title or self.look.trees.title
  self.list = List.new(self, self.look.trees.head)
  local rows, content = {}, App.content
  for i = 0, #content.trees do
    local t = content.trees[i]
    rows[#rows + 1] = { name = t.title, icon = content.species[t.sign].race, tree = t }
  end
  self.list:set(rows)
  self.row, self.since = self.list.shown, 0
  return self
end

function L:resume()
  Page.enter(self)
  Sound.music(App.content.game.lab.tune)
  if self.over and self.over() then return Scenes.pop() end
  self:light()
end

function L:move()
  self.list:move()
  self.since = self.since + 1
  if self.row ~= self.list.shown then
    self.row, self.since = self.list.shown, 0
  end
end

function L:leave()
  self:sound("no")
  self:darken(nil, function() Scenes.pop() end)
end

function L:ask()
  self:sound("yes")
  self:darken(nil, function() Scenes.push(self.open(self.list:current().tree)) end)
end

function L:act(a)
  if self.list:act(a) then return end
  if a == "primary" then
    self:ask()
  elseif a == "secondary" then
    self:leave()
  end
end

function L:touch(x, y)
  if Page.on(self.look.back, x, y) then
    self:leave()
  else
    self.list:down(x, y)
  end
end

function L:upper()
  local look, tree, inks = self.look.trees, self.row.tree, Page.inks
  Two.sheet(self.look.ground)
  Two.sprite(self.title, 0, self.t, 0, 0)
  for _, box in ipairs({ look.name, look.text }) do
    Two.sheet(look.sheet, 0, box.top, box.part)
    Page.fill(unpack(box.plain))
  end
  Two.text(0, tree.title, { x = look.name.x, y = look.name.y, w = 224, ink = inks.plain })
  Two.sprite(self.look.list.icon.sprite, self.row.icon, 0, look.icon.x, look.icon.y)
  local text = tree.text:match("^[^\n]*\n[^\n]*") or tree.text -- there is room for two lines, some have a third
  Two.text(0, text, { x = look.text.x, y = look.text.y, w = 224, ink = inks.plain })
  local s = look.shown
  for i = 0, 5 do -- one more in each step
    local id = tree.stands[i]
    if id and i <= self.since then
      Two.sprite(App.content.species[id].walker, s.anim, self.since - i, s.x + s.by * i, s.y)
    end
  end
end

function L:lower()
  Two.sheet(self.look.ground)
  self.list:draw()
  self:put(self.look.back)
end

return L
