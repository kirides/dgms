-- DigiConvert in the DigiLab of Digimon Story: Lost Evolution: the species one has met with their scan data, of which a
-- Digimon can be made. Numbers: `scans` of data/games/lostevo/digilab.lua, the rules: src/evolve.lua.
local Scenes = require("src.core.scenes")
local App = require("src.app")
local Sound = require("src.sound")
local Evolve = require("src.evolve")
local Quests = require("src.quests")
local St = require("src.state")
local Rules = require("data.rules")
local Two = require("src.ui.twoscreens")
local Page = require("src.ui.page")
local List = require("src.ui.pagelist")
local Menu = require("src.ui.pagemenu")
local Signs = require("src.ui.digimonsigns")

local L = Page.kind()
local BEGINS = 28 -- steps from "yes" to the dark

local function race(r) return App.content.species[r.id].race or 99 end
local ORDERS = {
  { function(r) return -r.scan end, race },
  { function(r) return r.number end },
  { function(r) return r.name end },
  { race },
}

function L.new()
  local self = Page.begin(L, { order = 1 })
  self.list = List.new(self, self.look.scans.head)
  self.list.paint = function(row, y) self:row(row, y) end
  self:refresh()
  return self
end

function L:refresh()
  local rows, state, content = {}, App.state, App.content
  for _, g in ipairs((Quests.gallery(state, content))) do
    if Quests.tallied(state, g.id) > 0 then
      rows[#rows + 1] = {
        id = g.id,
        number = g.number,
        name = content.species[g.id].name,
        scan = state.scan[g.id] or 0,
        why = Evolve.refused(state, content, g.id),
      }
    end
  end
  table.sort(rows, function(a, b)
    for _, key in ipairs(ORDERS[self.order]) do
      local va, vb = key(a), key(b)
      if va ~= vb then return va < vb end
    end
    return a.number < b.number
  end)
  self.list:set(rows, true)
end

function L:resume()
  Page.enter(self)
  Sound.music(App.content.game.lab.tune)
  self.question = nil
  self:refresh()
  self:light()
end

function L:move()
  self.list:move()
  if self.sorting then self.sorting:move() end
end

function L:leave()
  self:sound("no")
  self:darken(0, function() Scenes.pop() end)
end

function L:ask()
  local row = self.list:current()
  if not row then return end
  self:sound("yes")
  if row.why then
    self:sound("refused")
    self.note = Page.text("lab", self.look.scans.refused[row.why])
  else
    self.question = 1 -- "Yes"
  end
  self:sound("box")
end

function L:answer()
  if self.question == 2 then
    self:sound("yes")
    self.question = nil
    return
  end
  self:sound("yes")
  local row = self.list:current()
  self:darken(BEGINS, function()
    local m = Evolve.convert(App.state, App.content, row.id)
    Scenes.push(require("src.scenes.converted").new(m, row, function(...) self:about(...) end))
  end)
end

function L:sort()
  local o, rows = self.look.scans.sort, {}
  for i, text in ipairs(o.rows) do
    rows[i] = {
      text = Page.text("lab", text),
      act = function()
        self.order, self.sorting = i, nil
        self:refresh()
      end,
    }
  end
  rows[#rows + 1] = { text = Page.text("lab", o.close) }
  self.sorting = Menu.new(self, Page.text("lab", o.title), rows, function() self.sorting = nil end, self.order)
  self.sorting.ends = true
end

function L:act(a)
  if self.note then
    if a == "primary" then
      self:sound("yes")
      self.note = nil
    end
  elseif self.question then
    if a == "primary" then
      self:answer()
    elseif a == "secondary" then
      self:sound("no")
      self.question = nil
    elseif a == "up" or a == "down" then
      self.question = 3 - self.question
      self:sound("move")
    end
  elseif self.sorting then
    self.sorting:act(a)
  elseif self.list:act(a) then
    return
  elseif a == "primary" then
    self:ask()
  elseif a == "menu" then
    self:sort()
  elseif a == "secondary" then
    self:leave()
  end
end

function L:touch(x, y)
  local sort = self.look.own.sort
  if self.note then
    self:act("primary")
  elseif self.question then
    local i = self:answerAt(y)
    if i and i == self.question then
      self:answer()
    elseif i then
      self.question = i
      self:sound("move")
    end
  elseif self.sorting then
    self.sorting:touch(x, y)
  elseif Page.on(self.look.back, x, y) then
    self:leave()
  elseif y >= sort.y and x >= sort.x - sort.w then
    self:sort()
  elseif self.list:touch(x, y) then
    self:ask()
  end
end

-- Drawing -------------------------------------------------------------------------------------------------------------

function L:row(row, y)
  local o, inks = self.look.scans.row, Page.inks
  local ink = row.why and inks.offRow or inks.row
  Two.sprite(self.look.list.icon.sprite, App.content.species[row.id].race, 0, o.icon, y + 16)
  Two.text(3, row.name, { x = o.name, y = y, w = 96, ink = row.why and inks.off or inks.place })
  Page.cells(row.number, o.number, y, ink)
  Page.cells(row.scan .. "%", o.rate, y, ink)
end

-- The box with the values of a species at the level it begins with. m: those of one that is there, and what is raised
-- stands out; dx, dy: how far from its place in the list
local VALUES = { { 16, "atk" }, { 17, "def" }, { 18, "spd" }, { 19, "degree" }, { 20, "aptitude" } } -- texts of `view`
function L:about(id, dx, dy, made, m)
  local u, sp, inks = self.look.own.upper, App.content.species[id], Page.inks
  local usual = St.baseStats(App.content, { id = id, level = sp.base.level })
  local s = m and m.stats or usual
  Two.sheet(u.sheet, u.x + dx, u.y + dy, u.part)
  Signs.name(sp.name, u.name.x + dx, u.name.y + dy, 64)
  Signs.signs(id, u.signs.x + dx, u.signs.y + dy)
  Signs.level(sp.base.level, u.level.x + dx, u.level.y + dy)
  for i, k in ipairs({ "hp", "sp" }) do
    Signs.bar(i, 1, 1, u.bars[i].x + dx, u.bars[i].y + dy)
    Signs.small(s[k], s[k], u.numbers[i].x + dx, u.numbers[i].y + dy)
  end
  local v = u.values
  for i, o in ipairs(made and VALUES or { VALUES[1], VALUES[2], VALUES[3], { 25 }, { 26 } }) do
    local y, k = v.y + 16 * (i - 1) + dy, o[2]
    Two.text(0, Page.text("view", o[1]), { x = v.x + dx, y = y, w = 56, ink = inks.value })
    local text, ink = nil, inks.plain
    if k == "degree" then
      text = m and "0/" .. m.degreeMost or "---/---"
    elseif k then
      local now, was = m and m[k] or s[k], usual[k]
      if k == "aptitude" then
        now, was = m and m.aptitude or sp.base.aptitude, sp.base.aptitude
      end
      text, ink = now, now > was and inks.value or ink
    end
    if text then Page.cells(text, v.right + dx, y, ink) end
  end
end

-- The signs of what it is strong and weak against
function L:elements(id)
  local e, resist = self.look.scans.elements, App.content.species[id].base.resist or {}
  local signs = App.content.game.classic.elements
  local at = { 0, 0 }
  for i = 1, #signs do
    local r = resist[i] or 500
    local k = r > 500 and 1 or r < 500 and 2
    if k then
      Two.sprite(signs[i], 0, 0, e.x + e.step * at[k], e.y + 16 * (k - 1))
      at[k] = at[k] + 1
    end
  end
end

function L:upper()
  local o, row = self.look.scans, self.list.shown
  Two.sheet(self.look.ground)
  if row then
    self:about(row.id, 0, 0)
    self:elements(row.id)
    Two.sprite(o.ring.sprite, 0, self.t, o.ring.x, o.ring.y)
    Signs.stand(row.id, self.t, o.stands.x, o.stands.y)
  end
  Two.sprite(o.title, 0, self.t, 0, 0)
end

function L:lower()
  local look, own, o = self.look, self.look.own, self.look.scans
  Two.sheet(look.ground)
  self.list:draw()
  for _, s in ipairs(o.signs) do
    Two.text(0, Page.text("lab", s.text), { x = s.x, y = o.signs.y, w = 48, ink = Page.inks.row })
  end
  local c, state = own.count, App.state
  Two.sheet(c.sheet, c.x, c.y, c.part)
  Page.cells(#state.party + #state.reserve + #state.farm .. "/" .. Rules.partySize.all, c.right, c.y, Page.inks.row)
  if self.note then return self:refuse(self.note) end
  if self.question then
    local own = { Page.text("lab", o.ask.yes), Page.text("lab", o.ask.no) }
    return self:box(Page.text("lab", o.ask.text), look.question.answers, self.question, own)
  end
  if self.sorting then return self.sorting:draw() end
  self:put(look.back)
  self:put(own.sort)
end

return L
