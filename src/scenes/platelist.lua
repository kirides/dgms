-- The Bug Plates in the bag, in the DigiLab of Digimon Story: Lost Evolution: a list, one plate alone, and whether one
-- repairs it oneself or Lopmon does. The same list for the DigiPlates that are to be set, where a list of the trees is
-- next (src/scenes/treelist.lua). Numbers: data/games/lostevo/digilab.lua, the repair: src/repair.lua.
local Scenes = require("src.core.scenes")
local App = require("src.app")
local Two = require("src.ui.twoscreens")
local Page = require("src.ui.page")
local List = require("src.ui.pagelist")
local Sound = require("src.sound")
local Repair = require("src.repair")
local Rules = require("src.restore")
local Picture = require("src.ui.platepicture")

local L = Page.kind()
local OPENS, SHUTS, BEGINS = 31, 16, 17 -- steps: from a button to the dark, a box closes, a repair gets dark
local CLEAN = { crystals = {}, holes = false, dust = false } -- what is over a plate that was repaired

-- sets: the DigiPlates that are not in their trees yet, one of which is to be put there; else the Bug Plates
function L.new(sets)
  local self = Page.begin(L, { sets = sets, law = require(App.content.game.special) })
  self.list = List.new(self, sets and self.look.sets.head or self.look.list.head.text)
  self.list.bag, self.title = not sets, sets and self.look.sets.title or self.look.list.title
  self:refresh()
  return self
end

function L:refresh(first)
  local state, content = App.state, App.content
  local rows = self.sets and self.law.loose(state, content) or self.law.bugs(state, content)
  for _, r in ipairs(rows) do
    r.bug = self.sets and self.law.bugOf(content, r.id) or r.id
    r.plate = self.sets and r.id or content.items[r.id].plate
    local it, plate = content.items[r.id], content.items[r.plate]
    local owned = self.law.quality(state, content, r.plate)
    local species, tree = self.law.owner(content, r.plate)
    r.owned, r.tier, r.about = owned > 0, it.tier, it.text
    r.secret = plate.secret and not self.law.isSet(state, r.plate)
    r.name, r.grade, r.tree = r.owned and it.name or Page.unknown(), owned, tree
    r.icon = not r.owned and self.look.list.icon.unknown
      or species and content.species[species].race
      or self.look.list.icon.plain
  end
  self.list:set(rows, first)
end

function L:resume()
  Page.enter(self)
  Sound.music(App.content.game.lab.tune)
  self.choice = nil
  self:refresh(self.done)
  self.done = nil
  self:light()
end

function L:move()
  self.list:move()
  if self.choice then self.choice.t = self.choice.t + 1 end
end

function L:leave()
  self:sound("no")
  self:darken(0, function() Scenes.pop() end)
end

-- One plate alone, as it is found
function L:inspect()
  local row = self.list:current()
  if not row then return end
  self:sound("yes")
  self:darken(0, function()
    local data = App.content.restoration
    local plate = data.plates[row.bug]
    if plate and self.sets then plate = setmetatable(CLEAN, { __index = plate }) end
    self.picture = plate and Picture.new(Rules.new(plate, data, data.tools, {}), data)
    self.alone = row
    self:light()
  end)
end
function L:turn()
  self:sound("no")
  self:darken(0, function()
    self.alone, self.picture = nil, nil
    self:light()
  end)
end

function L:ask()
  local row = self.list:current()
  if not row then return end
  self:sound("yes")
  if self.sets then
    return self:darken(0, function()
      Scenes.push(require("src.scenes.treelist").new(self.title, function(tree)
        return require("src.scenes.plateset").new(tree, row.id, function() self.done = true end)
      end, function() return self.done end))
    end)
  end
  self:sound("box")
  self.choice = { at = 1, t = 0 }
end

function L:shut(name)
  self:sound(name)
  self.busy = true
  self:after(SHUTS, function()
    self.choice, self.busy = nil, false
  end)
end

function L:decide()
  local at, row = self.choice.at, self.list:current()
  if at == 3 then return self:shut("yes") end
  if at == 2 and not row.owned then return self:sound("no") end
  self:sound("yes")
  local function begin()
    Repair.start(row.id, at == 2, function(note)
      if not note then return end -- a page of its own was there: this one resumes
      self.choice, self.note = nil, note
      self:refresh()
      self.busy = false
    end)
  end
  if App.content.restoration.instant then return begin() end
  self:darken(BEGINS, begin)
end

function L:act(a)
  local c = self.choice
  if self.note then
    self.note = nil
  elseif self.alone then
    if a == "secondary" then self:turn() end
  elseif c then
    if a == "up" or a == "down" then
      c.at, c.t = (c.at - 1 + (a == "up" and 2 or 1)) % 3 + 1, 0
      self:sound("move")
    elseif a == "primary" then
      self:decide()
    elseif a == "secondary" then
      self:shut("no")
    end
  elseif self.list:act(a) then
    return
  elseif a == "primary" then
    self:ask()
  elseif a == "menu" then
    self:inspect()
  elseif a == "secondary" then
    self:leave()
  end
end

function L:touch(x, y)
  local look = self.look
  local list, choice = look.list, look.choice
  if self.note then
    self.note = nil
  elseif self.alone then
    if Page.on(look.look.back, x, y) then self:turn() end
  elseif self.choice then
    local i = math.floor((y - choice.first) / choice.h)
    if i < 1 or i > #choice.rows or x < choice.fill.x or x >= choice.fill.x + choice.fill.w then return end
    if i == self.choice.at then return self:decide() end
    self.choice.at, self.choice.t = i, 0
    self:sound("move")
  elseif Page.on(look.back, x, y) then
    self:leave()
  elseif y >= list.view.y and x >= list.view.x - list.view.w then
    self:inspect()
  elseif self.list:touch(x, y) then
    self:ask()
  end
end

-- Drawing -------------------------------------------------------------------------------------------------------------

-- What the upper screen says of a plate; words: which texts, from the file `what`; ink: of what is white there. In the
-- list (`what` is "menu") a plate one does not know has no name.
function L:describe(row, what, words, ink)
  local list, inks, score = self.look.list, Page.inks, self.look.score
  local function say(text, x, y, other) Two.text(0, text, { x = x, y = y, w = 256 - x, ink = other or ink }) end
  Two.sprite(self.title, 0, self.t, 0, 0)
  local title = { x = words.x, y = 40, w = 96, align = "center", ink = inks.title }
  Two.text(0, Page.text(what, words.selected), title)
  if row.owned or what ~= "menu" then say(row.name, 32, 64) end
  Two.sprite(list.icon.sprite, row.icon, 0, 16, 80)
  Two.sprite(list.rank.sprite, row.owned and row.tier or list.rank.unknown, 0, 16, 80)
  say(Page.text(what, words.grade), 16, 96, inks.title)
  if row.owned then List.number(row.grade, score.x + score.w * (score.digits - 1), 96, score.w, ink) end
  say(Page.text("menu", score.points):gsub("^%s+", ""), score.after, 96)
  say(Page.text(what, words.tree), 16, 112, inks.title)
  if not row.owned then
    if what ~= "menu" then say(row.name, 120, 112) end
    return
  end
  if row.secret then
    if what ~= "menu" then say(Page.unknown(), 120, 112) end
  elseif row.tree then
    say(row.tree.title, 120, 112)
  end
  say(row.about or "", 16, 128)
end

function L:upper()
  local look = self.look
  if self.alone then
    local o = look.look
    Two.sheet(o.ground)
    Two.sheet(o.sheet, o.x, o.y, o.part)
    return self:describe(self.alone, "view", look.view, Page.inks.plain)
  end
  Two.sheet(look.ground)
  local plate = look.list.plate
  if not self.list.shown then return Two.sprite(self.title, 0, self.t, 0, 0) end
  Two.sheet(plate.sheet, 0, plate.y, plate.part)
  self:describe(self.list.shown, "menu", self.sets and look.sets or look.menu, Page.inks.dark)
end

-- Red and green of the chosen answer, in 32nds: one after the other, two steps each
-- stylua: ignore
local BLINK = {
  { 2, 16 }, { 4, 18 }, { 6, 20 }, { 8, 22 }, { 10, 24 }, { 12, 26 }, { 14, 28 }, { 16, 30 }, { 18, 31 }, { 20, 31 },
  { 22, 31 }, { 24, 31 }, { 26, 31 }, { 28, 31 }, { 30, 31 }, { 31, 31 }, { 29, 29 }, { 27, 27 }, { 25, 25 },
  { 23, 23 }, { 21, 21 }, { 19, 19 }, { 17, 17 }, { 15, 15 }, { 13, 14 }, { 11, 14 }, { 9, 14 }, { 7, 14 }, { 5, 14 },
  { 3, 14 }, { 1, 14 }, { 0, 14 },
}
function L:drawChoice()
  local o, inks, row = self.look.choice, Page.inks, self.list:current()
  for _, part in ipairs(o.parts) do
    Two.sheet(o.sheet, o.x, part.y, part)
  end
  local place = { x = o.fill.x, y = o.first, w = o.fill.w, align = "center", ink = inks.choice }
  Two.text(0, row.name, place)
  for i, l in ipairs(o.rows) do
    place.y = o.first + o.h * i
    if i == self.choice.at then
      local c = BLINK[math.floor(self.choice.t / 2) % #BLINK + 1]
      Page.fill(o.fill.x, place.y, o.fill.w, o.h, c[1], c[2], 31)
    end
    place.ink = i == 2 and not row.owned and inks.missing or inks.choice
    Two.text(0, Page.text("lab", l.text), place)
  end
end

function L:lower()
  local look = self.look
  if self.alone then
    local o = look.look
    Two.sheet(o.behind)
    if self.picture then self.picture:draw(o.plate.x, o.plate.y, self.t) end
    return self:put(o.back)
  end
  Two.sheet(look.ground)
  self.list:draw()
  if self.note then return self:box(self.note) end
  if self.choice then return self:drawChoice() end
  self:put(look.back)
  self:put(self.sets and look.sets.view or look.list.view)
end

return L
