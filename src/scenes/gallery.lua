-- What the DigiDex knows of a species, reached from its evolution tree in Digimon Story: Lost Evolution: a text about it,
-- or its scan data and how often it was met. Numbers: `gallery` of data/games/lostevo/digilab.lua.
local Scenes = require("src.core.scenes")
local App = require("src.app")
local Quests = require("src.quests")
local Sound = require("src.sound")
local Two = require("src.ui.twoscreens")
local Page = require("src.ui.page")
local Signs = require("src.ui.digimonsigns")

local S = Page.kind()
local ABOUT, SCAN, STATS = 1, 2, 3 -- the rows

function S.new(id)
  local self = Page.begin(S, { id = id, at = ABOUT, shows = ABOUT })
  self.own = App.state.owned and App.state.owned[id] -- one of them was a friend
  local o = self.look.gallery
  self:after(o.opens[1], function() Sound.music(App.content.game.lab.tune) end)
  return self:hold(o.opens[2], o.light)
end

function S:resume()
  Page.enter(self)
  self:light(self.look.gallery.light, self.look.gallery.returns)
end

function S:grey(i) return i == SCAN and not self.own end

function S:choose(i)
  if i == self.at then return end
  self.at = i
  self:sound("move")
end

function S:open()
  if self:grey(self.at) then return self:sound("refused") end
  local o = self.look.gallery
  if self.at == STATS then
    self:sound("yes")
    self:darken(1, function() Scenes.push(require("src.scenes.speciespages").new(self.id)) end, self.look.stats.turns)
    return
  end
  local at = self.at
  self:after(o.sounds, function() self:sound("yes") end)
  self:after(o.turns, function() self.shows = at end)
end

function S:leave()
  self:sound("no")
  self:darken(1, function() Scenes.pop() end)
end

function S:act(a)
  if a == "up" or a == "down" then
    self:choose(math.max(1, math.min(#self.look.gallery.rows, self.at + (a == "up" and -1 or 1))))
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
  if i < 1 or i > #r or x < r.x or x >= r.x + r.w then return end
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
  local place = o.habitats[sp.habitat] or o.habitats.none
  Two.sprite(place[1], 0, self.t, h.x, h.y)
  Two.text(
    0,
    place[2] and Page.text("places", place[2]) or Page.text("view", h.unknown),
    { x = h.words.x, y = h.words.y, w = 104, ink = inks.plain }
  )
  Two.text(0, state.name or "", { x = s.tamer.x, y = s.tamer.y, w = 104, ink = inks.plain })
  local met, won = Quests.tallied(state, self.id)
  Page.cells(met, s.met.x, s.met.y, inks.plain)
  Page.cells(won, s.won.x, s.won.y, inks.plain)
  Signs.percent(s.percent, state.scan[self.id] or 0)
end

function S:upper()
  local o, inks, content = self.look.gallery, Page.inks, App.content
  local sp = content.species[self.id]
  local game, race, family = content.game, o.race, o.family
  Two.sheet(self.look.ground)
  Two.sheet(o.upper.sheet, o.upper.x, o.upper.y, o.upper.part)
  Signs.name(sp.name, o.name.x, o.name.y, 160)
  if self.shows == SCAN then
    self:scan()
  else
    local badges = self.look.signs.badges
    Two.sprite(badges, sp.race, 0, race.x, race.y)
    Two.sprite(badges, o.families[sp.base.type], 0, family.x, family.y)
    Two.text(0, game.races[sp.race] or "", { x = race.words, y = o.kinds, w = 80, ink = inks.plain })
    Two.text(0, game.families[sp.base.type] or "", { x = family.words, y = o.kinds, w = 80, ink = inks.plain })
    Two.text(0, content.gallery.about(self.id), { x = o.about.x, y = o.about.y, w = 224, ink = inks.plain })
  end
  Two.sprite(sp.walker, 0, self.t, o.walks.x, o.walks.y)
  Two.sprite(o.title, 0, self.t, 0, 0)
end

function S:lower()
  local o, inks = self.look.gallery, Page.inks
  Two.sheet(self.look.ground)
  Two.sheet(o.lower.sheet, o.lower.x, o.lower.y, o.lower.part)
  Signs.name(App.content.species[self.id].name, o.label.x, o.label.y, 96)
  for i, text in ipairs(o.rows) do
    word(text, o.rows.x, o.rows.y + 16 * (i - 1), self:grey(i) and inks.grey or inks.plain)
  end
  Two.sprite(o.frame.sprite, 0, self.t, o.frame.x, o.frame.y + 16 * (self.at - 1))
  Two.sprite(o.ring.sprite, 0, self.t, o.ring.x, o.ring.y)
  Signs.stand(self.id, self.t, o.stands.x, o.stands.y)
  self:put(self.look.look.back)
end

return S
