-- The Digimon of the team and the farm in the DigiLab of Digimon Story: Lost Evolution, one of which is chosen
-- (0x020F583C). Numbers: `own` of data/games/lostevo/digilab.lua.
local Scenes = require("src.core.scenes")
local App = require("src.app")
local Sound = require("src.sound")
local Farm = require("src.farm")
local Two = require("src.ui.twoscreens")
local Page = require("src.ui.page")
local List = require("src.ui.pagelist")
local Menu = require("src.ui.pagemenu")
local Order = require("src.ui.digimonorder")
local Signs = require("src.ui.digimonsigns")
local Typed = require("src.typed")

local L = Page.kind()
List.stylus(L)
local NAME = 4 -- the order by name, which changes nothing in the original
-- Steps from a button to the dark, in the dark before the next page, in the dark when one is back,
-- and when a Digimon was changed
local TURNS, HOLDS, RETURNS, ANEW = 5, 13, 11, 12
local VALUES = { { 16, "atk" }, { 17, "def" }, { 18, "spd" }, { 19, "degree" }, { 20, "aptitude" } } -- texts of `view`

-- open(m, list) -> the page of a Digimon. o: what is different in another list than that of the forms: title = a sprite,
-- head = a text, refused(m) -> why not, chosen = a Digimon that is chosen already and grey, asks = the page of a
-- Digimon comes over the list, holds = steps in the dark before that page, last = its last value, says = steps of a
-- refusal, kept = a table that keeps its order and place
function L.new(open, o)
  o = o or {}
  local self = Page.begin(L, { open = open, o = o, order = 1, by = 1 })
  self.list = List.new(self, o.head or self.look.own.head)
  self.list.sign = self.look.list.sign.group
  self.list.paint = function(row, y) self:row(row, y) end
  local kept = o.kept
  if kept and kept.by then
    self.order, self.by = kept.order, kept.by
  end
  self:refresh()
  if kept and kept.at then self.list:back(kept.at, kept.top) end
  return self
end

-- Its group and where that stands among the others: the party, the farms, the team that is away, the bank
local function group(own, m, from)
  if from ~= "farm" then return Page.text("group", own.groups.party), 0 end
  if m.away then return Page.text("group", own.groups.team), 98 end
  if m.farm then return Typed.farm(App.content, App.state, m.farm), m.farm end
  return Page.text("group", own.groups.bank), 99
end

function L:refresh(first)
  local rows, state = {}, App.state
  for _, from in ipairs({ "party", "reserve", "farm" }) do
    for _, m in ipairs(state[from]) do
      local row = { m = m }
      row.group, row.place = group(self.look.own, m, from)
      rows[#rows + 1] = row
    end
  end
  Order.at = self.by
  Order.sort(rows, true)
  self.list:set(rows, first)
end

function L:resume()
  Page.enter(self)
  if self.over then return Scenes.pop() end
  Sound.music(App.content.game.lab.tune)
  self:refresh(self.anew)
  self:light(nil, self.anew and ANEW or RETURNS)
  self.anew = nil
end

-- What the next list of this kind begins with
function L:keep()
  local kept = self.o.kept
  if kept then
    kept.order, kept.by, kept.at, kept.top = self.order, self.by, self.list.at, self.list.top
  end
end

function L:move()
  self.list:move()
  if self.sorting then self.sorting:move() end
end

function L:leave()
  self:keep()
  self:sound("no")
  self:darken(TURNS, function() Scenes.pop() end)
end

-- What the list of the forms says
local function refused(own, m)
  for _, r in ipairs(own.refused) do
    if m[r[1]] then return Page.text("lab", r[2]) end
  end
end

-- Says why not, for as long as until a button
function L:refuses(why)
  local says = self.o.says or self.look.own.says
  if says.sound then self:after(says.sound, function() self:sound("refused") end) end
  self:after(says.box, function() self:sound("box") end)
  self:opens(says.there, function() self.note = why end)
end

function L:ask()
  local row = self.list:current()
  if not row then return end
  self:sound("yes")
  local why
  if self.o.refused then
    why = self.o.refused(row.m)
  else
    why = refused(self.look.own, row.m)
  end
  if why then return self:refuses(why) end
  if self.o.asks then return Scenes.push(self.open(row.m, self)) end
  self:darken(TURNS, function() Scenes.push(self.open(row.m, self):hold(self.o.holds or HOLDS)) end)
end

function L:sort()
  local o = self.look.own.sort
  self:opens(5, function()
    self.sorting = Menu.sorts(self, "group", o, self.order, function(i)
      self.sorting = nil
      if not i then return end
      self.order = i
      if i ~= NAME then self.by = i end
      self:refresh(true)
    end)
  end)
end

function L:act(a)
  if self.note then
    if a == "primary" or a == "secondary" then
      self:sound("yes")
      self:opens(self.look.own.says.gone, function() self.note = nil end)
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
    self.closes = true -- when the stylus is lifted
  elseif self.sorting then
    self.sorting:touch(x, y)
  elseif Page.on(self.look.back, x, y) then
    self:leave()
  elseif y >= sort.y and x >= sort.x - sort.w then
    self:sort()
  else
    self.list:down(x, y)
  end
end

local up = L.up
function L:up(x, y)
  if not self.closes then return up(self, x, y) end
  self.closes = nil
  self:act("primary")
end

function L:row(row, y)
  local o, m, inks = self.look.own.row, row.m, Page.inks
  local own = self.look.own -- those that are refused are grey
  local off = m == self.o.chosen or not self.o.refused and refused(own, m)
  local sign = m.job and own.signs.job or m.favor and own.signs.favor
  Signs.name(Typed.mon(App.content, m), o.name, y, o.signs - o.name, off and inks.off)
  if sign then
    Signs.busy(sign, o.signs, y + 16)
  else
    Signs.signs(m.id, o.signs, y + 16)
    Signs.level(m.level, o.level, y + 8, false, off and inks.off)
  end
  Two.text(0, row.group, { x = o.group, y = y, w = 88, ink = off and inks.offRow or inks.row })
end

function L:upper()
  local o, inks = self.look.own, Page.inks
  local u = o.upper
  Two.sheet(self.look.ground)
  local row = self.list.shown
  if row then
    local m = row.m
    Signs.stand(m.id, self.t, u.stands.x, u.stands.y)
    Two.sheet(u.sheet, u.x, u.y, u.part)
    Signs.name(Typed.mon(App.content, m), u.name.x, u.name.y, 64)
    Signs.signs(m.id, u.signs.x, u.signs.y)
    Signs.level(m.level, u.level.x, u.level.y, true)
    for i, k in ipairs({ "hp", "sp" }) do
      local bar, at, now, most = u.bars[i], u.numbers[i], m[k], m.stats[k]
      Signs.bar(i, now, most, bar.x, bar.y)
      Signs.small(now, most, at.x, at.y)
    end
    for i, v in ipairs(VALUES) do
      if i == #VALUES then v = self.o.last or v end
      local at = u.values
      local y = at.y + 16 * (i - 1)
      local n = m[v[2]] or m.stats[v[2]] or 0
      Two.text(0, Page.text("view", v[1]), { x = at.x, y = y, w = 56, ink = inks.value })
      local most = v[2] == "degree" and (m.degreeMost or App.content.game.evolve.degrees) or nil
      if v[2] == "loyalty" then
        Two.text(0, Page.wide(("%3d%%"):format(n)), { x = at.numbers, y = y, ink = inks.plain })
      else
        Page.places(n, at.numbers, y, inks.plain, most)
      end
    end
  end
  Two.sprite(self.o.title or o.title, 0, self.t, 0, 0)
end

function L:lower()
  local look, own = self.look, self.look.own
  Two.sheet(look.ground)
  self.list:draw()
  local c = own.count
  Two.sheet(c.sheet, c.x, c.y, c.part)
  Page.cells(#self.list.rows .. "/" .. c.of, c.right, c.y, Page.inks.row)
  if self.asked then return end
  if self.note then return self:refuse(self.note, self.look.refusal.arrow) end
  if self.sorting then return self.sorting:draw() end
  self:put(look.back)
  self:put(own.sort)
end

return L
