-- The Bug Plates in the bag, in the DigiLab of Digimon Story: Lost Evolution: a list, one plate alone, and whether one
-- repairs it oneself or Lopmon does. Numbers: data/games/lostevo/digilab.lua, the repair: src/repair.lua.
local Scenes = require("src.core.scenes")
local App = require("src.app")
local Two = require("src.ui.twoscreens")
local Page = require("src.ui.page")
local Repair = require("src.repair")
local Rules = require("src.restore")
local Picture = require("src.ui.platepicture")

local L = Page.kind()
local OPENS, SHUTS, BEGINS = 31, 16, 17 -- steps: from a button to the dark, a box closes, a repair gets dark
local WIDE = {} -- the digits as wide letters
for i = 0, 9 do
  WIDE[tostring(i)] = "\239\188" .. string.char(0x90 + i)
end

function L.new()
  local self = Page.begin(L, { at = 1, top = 0, still = 0, law = require(App.content.game.special) })
  self:refresh()
  return self
end

function L:refresh()
  local state, content = App.state, App.content
  self.rows = self.law.bugs(state, content)
  for _, r in ipairs(self.rows) do
    local it = content.items[r.id]
    local owned = self.law.quality(state, content, it.plate)
    local species, tree = self.law.owner(content, it.plate)
    r.owned, r.tier, r.about = owned > 0, it.tier, it.text
    r.name, r.grade, r.tree = r.owned and it.name or Page.unknown(), owned, tree
    r.icon = not r.owned and self.look.list.icon.unknown
      or species and content.species[species].race
      or self.look.list.icon.plain
  end
  self:go(math.min(self.at, math.max(1, #self.rows)))
  self.shown = self.rows[self.at]
end

function L:resume()
  Page.enter(self)
  self.choice = nil
  self:refresh()
  self:light()
end

-- Chooses a row and brings it into view
function L:go(i)
  local count = self.look.list.rows.count
  self.at, self.still = i, 0
  self.top = math.max(i - count, math.min(self.top, i - 1, math.max(0, #self.rows - count)))
end

function L:step(by)
  local n = #self.rows
  if n == 0 then return end
  self:sound("move")
  self:go((self.at - 1 + by) % n + 1)
end

-- The next six rows, of which the last is chosen, or the six before, of which the first is; not around
function L:page(by)
  local n, count = #self.rows, self.look.list.rows.count
  if n == 0 then return end
  self:sound("move")
  self.top = math.max(0, math.min(math.max(0, n - count), self.top + by * count))
  self:go(by > 0 and math.min(n, self.top + count) or self.top + 1)
end

function L:move()
  self.still = self.still + 1
  if self.still >= self.look.list.plate.slow then self.shown = self.rows[self.at] end
  if self.choice then self.choice.t = self.choice.t + 1 end
end

function L:leave()
  self:sound("no")
  self:darken(0, function() Scenes.pop() end)
end

-- One plate alone, as it is found
function L:inspect()
  local row = self.rows[self.at]
  if not row then return end
  self:sound("yes")
  self:darken(0, function()
    local data = App.content.restoration
    local plate = data.plates[row.id]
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
  if not self.rows[self.at] then return end
  self:sound("yes")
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
  local at, row = self.choice.at, self.rows[self.at]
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
  elseif a == "up" or a == "down" then
    self:step(a == "up" and -1 or 1)
  elseif a == "left" or a == "right" then
    self:page(a == "left" and -1 or 1)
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
  else
    local i = math.floor((y - list.rows.first) / list.rows.h) + 1
    if i < 1 or i > list.rows.count or x < list.rows.x then return end
    if x >= list.rows.x + list.rows.w then return self:page(i > list.rows.count / 2 and 1 or -1) end
    i = i + self.top
    if not self.rows[i] then return end
    if i == self.at then return self:ask() end
    self:sound("move")
    self:go(i)
  end
end

-- Drawing -------------------------------------------------------------------------------------------------------------

-- A number in cells of one width, the last digit at x
local function number(n, x, y, w, ink)
  repeat
    Two.text(0, WIDE[tostring(n % 10)], { x = x, y = y, ink = ink })
    n, x = math.floor(n / 10), x - w
  until n == 0
end

-- What the upper screen says of a plate; words: which texts, from the file `what`; ink: of what is white there. In the
-- list (`what` is "menu") a plate one does not know has no name.
function L:describe(row, what, words, ink)
  local list, inks, score = self.look.list, Page.inks, self.look.score
  local function say(text, x, y, other) Two.text(0, text, { x = x, y = y, w = 256 - x, ink = other or ink }) end
  Two.sprite(list.title, 0, self.t, 0, 0)
  local title = { x = words.x, y = 40, w = 96, align = "center", ink = inks.title }
  Two.text(0, Page.text(what, words.selected), title)
  if row.owned or what ~= "menu" then say(row.name, 32, 64) end
  Two.sprite(list.icon.sprite, row.icon, 0, 16, 80)
  Two.sprite(list.rank.sprite, row.owned and row.tier or list.rank.unknown, 0, 16, 80)
  say(Page.text(what, words.grade), 16, 96, inks.title)
  if row.owned then number(row.grade, score.x + score.w * (score.digits - 1), 96, score.w, ink) end
  say(Page.text("menu", score.points):gsub("^%s+", ""), score.after, 96)
  say(Page.text(what, words.tree), 16, 112, inks.title)
  if not row.owned then
    if what ~= "menu" then say(row.name, 120, 112) end
    return
  end
  if row.tree then say(row.tree.title, 120, 112) end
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
  if not self.shown then return Two.sprite(look.list.title, 0, self.t, 0, 0) end
  Two.sheet(plate.sheet, 0, plate.y, plate.part)
  self:describe(self.shown, "menu", look.menu, Page.inks.dark)
end

local function fill(x, y, w, h, r, g, b)
  love.graphics.setColor(r / 31, g / 31, b / 31)
  love.graphics.rectangle("fill", x, y, w, h)
end

-- The chosen row gets brighter and darker: a step every two frames, the ends stay for four
local function glow(t)
  local i = math.floor(t / 2) % 32
  return 15 + (i < 16 and i or 31 - i)
end

function L:drawList()
  local list, inks = self.look.list, Page.inks
  local r, head = list.rows, list.head
  Two.sheet(head.sheet, 0, head.y, head.part)
  Two.text(0, Page.text("lab", head.text), { x = 8, y = head.words, w = 240, align = "center", ink = inks.plain })
  Two.sheet(r.sheet, 0, r.y, r.part)
  self:put(list.bag)
  local d = list.dark
  for i = 1, r.count do
    local k = i % 2 == 1 and 0 or 3
    love.graphics.setColor(d[k + 1] / 255, d[k + 2] / 255, d[k + 3] / 255)
    love.graphics.rectangle("fill", r.x, r.first + r.h * (i - 1), r.w, r.h)
  end
  if #self.rows == 0 then
    local e = list.empty
    return Two.text(0, Page.text("lab", e.text), { x = e.x, y = e.y, w = 176, ink = inks.row })
  end
  for i = 1, math.min(r.count, #self.rows - self.top) do
    local row, y = self.rows[self.top + i], r.first + r.h * (i - 1)
    if self.top + i == self.at then
      local v = glow(self.t)
      fill(r.x, y, r.w, r.h, v, v, 31)
    end
    Two.sprite(list.icon.sprite, row.icon, 0, list.icon.x, y + r.h)
    Two.text(0, row.name, { x = list.name, y = y, w = list.count.x - list.name - 4, ink = inks.row })
    local c = list.count
    Two.text(0, "×", { x = c.x, y = y, ink = inks.row })
    number(row.n, row.n < 10 and c.one or c.one + c.w - 2, y, c.w, inks.row)
  end
  if #self.rows <= r.count then return end
  local knob = list.knob
  local share = self.top / (#self.rows - r.count)
  Two.sprite(knob.sprite, 0, self.t, knob.x, math.floor(knob.from + share * (knob.to - knob.from)))
  if self.top > 0 then self:put(list.up) end
  if self.top < #self.rows - r.count then self:put(list.down) end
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
  local o, inks, row = self.look.choice, Page.inks, self.rows[self.at]
  for _, part in ipairs(o.parts) do
    Two.sheet(o.sheet, o.x, part.y, part)
  end
  local place = { x = o.fill.x, y = o.first, w = o.fill.w, align = "center", ink = inks.choice }
  Two.text(0, row.name, place)
  for i, l in ipairs(o.rows) do
    place.y = o.first + o.h * i
    if i == self.choice.at then
      local c = BLINK[math.floor(self.choice.t / 2) % #BLINK + 1]
      fill(o.fill.x, place.y, o.fill.w, o.h, c[1], c[2], 31)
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
  self:drawList()
  if self.note then return self:box(self.note) end
  if self.choice then return self:drawChoice() end
  self:put(look.back)
  self:put(look.list.view)
end

return L
