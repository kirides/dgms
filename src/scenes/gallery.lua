-- What the DigiDex knows of a species, reached from its evolution tree in Digimon Story: Lost Evolution: a text about it,
-- its scan data and how often it was met, or its DigiPlate. Numbers: `gallery` of data/games/lostevo/digilab.lua.
local utf8 = require("utf8")
local Scenes = require("src.core.scenes")
local App = require("src.app")
local Quests = require("src.quests")
local World = require("src.leworld")
local Sound = require("src.sound")
local Two = require("src.ui.twoscreens")
local Page = require("src.ui.page")
local Signs = require("src.ui.digimonsigns")
local List = require("src.ui.pagelist")
local Typed = require("src.typed")

local S = Page.kind()
local SIXTHS = 6 -- of the text about it

function S.new(id)
  local self = Page.begin(S, { id = id, at = 1, shows = "about" })
  self.own = App.state.owned and App.state.owned[id] -- one of them was a friend
  self.rate = World.percent(App.state, App.content, id)
  self.plate = ((App.content.plates or {})[id] or {})[1]
  self.rows = self.plate and { "about", "scan", "plate", "stats" } or { "about", "scan", "stats" }
  local o = self.look.gallery
  self:after(o.opens[1], function() Sound.music(App.content.game.lab.tune) end)
  return self:hold(o.opens[2], o.light)
end

function S:resume()
  Page.enter(self)
  self:light(self.look.gallery.light, self.look.gallery.returns)
end

function S:grey(row)
  if row == "scan" then return not self.own end
  return row == "plate" and not World.isSet(App.state, self.plate)
end

function S:choose(i)
  if i == self.at then return end
  self.at = i
  self:sound("move")
end

function S:open()
  local o, row = self.look.gallery, self.rows[self.at]
  if self:grey(row) then return self:sound("refused") end
  if row == "stats" then
    self:sound("yes")
    self:darken(1, function() Scenes.push(require("src.scenes.speciespages").new(self.id)) end, self.look.stats.turns)
  elseif row == "plate" or self.shows == "plate" then
    self:sound("yes")
    if row == self.shows then return end
    self:darken(o.plate.dark, function()
      self.shows = row
      self:light(o.plate.fade, row == "plate" and o.plate.opens or o.plate.shuts)
    end, o.plate.fade)
  else
    self:after(o.sounds, function() self:sound("yes") end)
    self:after(o.turns, function() self.shows = row end)
  end
end

function S:leave()
  self:sound("no")
  self:darken(1, function() Scenes.pop() end)
end

function S:act(a)
  if a == "up" or a == "down" then
    self:choose(math.max(1, math.min(#self.rows, self.at + (a == "up" and -1 or 1))))
  elseif a == "primary" then
    self:open()
  elseif a == "secondary" then
    self:leave()
  end
end

function S:touch(x, y)
  if Page.on(self.look.look.back, x, y) then return self:leave() end
  local r = self.look.gallery.rows
  local i = math.floor((y - r.y) / 16) + 1
  if i < 1 or i > #self.rows or x < r.x or x >= r.x + r.w then return end
  if i == self.at then return self:open() end
  self:choose(i)
end

-- Drawing -------------------------------------------------------------------------------------------------------------

local function word(i, x, y, ink) Two.text(0, Page.text("view", i), { x = x, y = y, ink = ink or Page.inks.plain }) end

function S:scan()
  local o, inks, state = self.look.gallery, Page.inks, App.state
  local s, sp = o.scan, App.content.species[self.id]
  for _, w in ipairs(s) do
    word(w.text, w.x, w.y)
  end
  local h = s.habitat
  local told = o.told
  local place = self.rate >= told.habitat and o.habitats[sp.habitat] or o.habitats.none
  Two.sprite(place[1], 0, self.t, h.x, h.y)
  Two.text(
    0,
    place[2] and Page.text("places", place[2]) or Page.text("view", h.unknown),
    { x = h.words.x, y = h.words.y, w = 104, ink = inks.plain }
  )
  Two.text(
    0,
    state.name and Typed.player(App.content, state) or "",
    { x = s.tamer.x, y = s.tamer.y, w = 104, ink = inks.plain }
  )
  local met, won = Quests.tallied(state, self.id)
  Page.cells(self.rate >= told.met and met or "---", s.met.x, s.met.y, inks.plain)
  Page.cells(self.rate >= told.won and won or "---", s.won.x, s.won.y, inks.plain)
  Signs.percent(s.percent, state.scan[self.id] or 0)
end

-- The text about it as far as it is told
function S:about()
  local text = App.content.gallery.about(self.id)
  local told = self.look.gallery.told
  local i = 1
  while self.rate < told[i][1] do
    i = i + 1
  end
  return told[i][2] < SIXTHS and S.cut(text, told[i][2]) or text
end

-- So many sixths of a text, always an even number of letters; line breaks do not count
function S.cut(text, share)
  local n = 2 * math.floor(share * math.floor(utf8.len((text:gsub("\n", ""))) / 2) / SIXTHS)
  local out = {}
  for c in text:gmatch("[%z\1-\127\194-\244][\128-\191]*") do
    if n == 0 then break end
    out[#out + 1] = c
    if c ~= "\n" then n = n - 1 end
  end
  return table.concat(out)
end

function S:plates()
  local o, inks, content = self.look.gallery.plate, Page.inks, App.content
  local sp, it, rank = content.species[self.id], content.items[self.plate], self.look.list.rank
  local _, tree = World.owner(content, self.plate)
  local h, s, rate = o.head, o.signs, o.rate
  Two.text(0, Page.text("view", h.text), { x = h.x, y = h.y, w = h.w, align = "center", ink = inks.title })
  Two.sprite(self.look.signs.badges, sp.race, 0, s.x, s.y)
  Signs.name(sp.name, o.name.x, o.name.y, o.name.w)
  Two.sprite(rank.sprite, it.tier or rank.unknown, 0, s.x, s.y)
  word(rate.text, rate.x, rate.y, inks.title)
  List.number(self.rate, rate.ones, rate.y, 8, inks.plain)
  Two.text(0, Page.wide("%"), { x = rate.sign, y = rate.y, ink = inks.plain })
  word(o.tree.text, o.tree.x, o.tree.y, inks.title)
  if tree then Two.text(0, tree.title, { x = o.tree.words, y = o.tree.y, w = 112, ink = inks.plain }) end
  Two.text(0, it.text or "", { x = o.about.x, y = o.about.y, w = 224, ink = inks.plain })
end

function S:upper()
  local o, inks, content = self.look.gallery, Page.inks, App.content
  local sp = content.species[self.id]
  local game, race, family = content.game, o.race, o.family
  Two.sheet(self.look.ground)
  if self.shows == "plate" then
    local box = o.plate.box
    Two.sheet(box.sheet, box.x, box.y, box.part)
    self:plates()
    return Two.sprite(o.title, 0, self.t, 0, 0)
  end
  Two.sheet(o.upper.sheet, o.upper.x, o.upper.y, o.upper.part)
  Signs.name(sp.name, o.name.x, o.name.y, 160)
  if self.shows == "scan" then
    self:scan()
  else
    local badges = self.look.signs.badges
    Two.sprite(badges, sp.race, 0, race.x, race.y)
    Two.sprite(badges, o.families[sp.base.type], 0, family.x, family.y)
    Two.text(0, game.races[sp.race] or "", { x = race.words, y = o.kinds, w = 80, ink = inks.plain })
    Two.text(
      0,
      game.families[sp.base.type] or "",
      { x = family.words - Signs.bare(sp.base.type), y = o.kinds, w = 80, ink = inks.plain }
    )
    Two.text(0, self:about(), { x = o.about.x, y = o.about.y, w = 224, ink = inks.plain })
  end
  Two.sprite(sp.walker, 0, self.t, o.walks.x, o.walks.y)
  Two.sprite(o.title, 0, self.t, 0, 0)
end

function S:lower()
  local o, inks = self.look.gallery, Page.inks
  Two.sheet(self.look.ground)
  Two.sprite(o.ring.sprite, 0, self.t, o.ring.x, o.ring.y)
  Signs.stand(self.id, self.t, o.stands.x, o.stands.y) -- a wide one is behind the box
  Two.sheet(o.lower.sheet, o.lower.x, o.lower.y, o.lower.part)
  Signs.name(App.content.species[self.id].name, o.label.x, o.label.y, 96)
  for i, row in ipairs(self.rows) do
    word(o.rows[row], o.rows.x, o.rows.y + 16 * (i - 1), self:grey(row) and inks.grey or inks.plain)
  end
  Two.sprite(o.frame.sprite, 0, self.t, o.frame.x, o.frame.y + 16 * (self.at - 1))
  self:put(self.look.look.back)
end

return S
