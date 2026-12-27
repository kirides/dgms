-- The film in which a Digimon comes from scan data, then a name for it. The upper screen shows the scan data
-- and what the Digimon will be like. Numbers: `scans` of data/games/lostevo/digilab.lua, in steps.
local Scenes = require("src.core.scenes")
local App = require("src.app")
local Sound = require("src.sound")
local Two = require("src.ui.twoscreens")
local Film = require("src.ui.formfilm")
local Page = require("src.ui.page")
local Signs = require("src.ui.digimonsigns")

local S = Page.kind()

-- m: the new one; row: its species in the list, with the scan data there was; about(...): draws the box with its values,
-- page(): the upper screen beside its new name
function S.new(m, row, about, page)
  local self = Page.begin(S, { m = m, row = row, about = about, page = page })
  self:await()
  local c, films = self.look.scans.film, App.content.game.films
  self.film = Film.new(c)
  self:after(c.tune, function() Sound.music(films.tune) end)
  self:after(c.light, function() self.to = 0 end)
  self:after(c.words, function() Sound.effect(films.effect) end)
  self:after(c.over, function() Sound.effect(films.effect) end)
  self:after(c.over + #self.film.look.come, function() self.busy = false end)
  return self
end

function S:resume()
  Page.enter(self)
  Scenes.pop()
end

function S:act(a)
  if a ~= "primary" then return end
  if not self.ended then
    self.ended, self.busy = self.t, true
    self:after(self.look.scans.made.slow[3], function() self.busy = false end)
    return
  end
  self:darken(2, function()
    local o = self.look.scans.naming
    Scenes.push(require("src.scenes.nickname").new(self.m, self.look.scans.title, self.page):opens(o))
  end)
end

function S:touch() self:act("primary") end

function S:upper()
  local o = self.look.scans.made
  local since = self.ended and self.t - self.ended or -1
  local slow, scan = o.slow, self.row.scan
  local there = since >= slow[2]
  if there then
    scan = 0
  elseif since >= slow[1] then
    scan = math.max(0, scan - math.max(0, since - slow[1] - 1))
  end
  Two.sheet(self.look.ground)
  Two.sheet(o.frame.sheet, o.frame.x, o.frame.y, o.frame.part)
  Signs.percent(o.percent, scan)
  self.about(self.m.id, o.dx, o.dy, true, there and self.m or nil)
  local white = since >= slow[1]
      and math.min(Film.part(since, slow[1], slow[2]), 1 - Film.part(since, slow[2], slow[3]))
    or 0
  white = math.floor(white * 31 / 2) * 2 / 31
  for _, from in ipairs(o.flashes) do
    local k = math.floor((since - from) / 2)
    if k >= 0 and k <= 2 then white = k == 1 and 1 or 0.5 end
  end
  love.graphics.setColor(1, 1, 1, white)
  love.graphics.rectangle("fill", 0, 0, Two.W, Two.H)
end

function S:lower()
  local c, t = self.look.scans.film, self.t
  self.film:draw(t, function(white)
    if t < c.star.at then return end
    Two.sprite(c.star.sprite, 0, t - c.star.at, c.star.x, c.star.y)
    if white > 0 then
      love.graphics.setColor(1, 1, 1, white)
      love.graphics.rectangle("fill", 0, 24, Two.W, 144)
    end
  end, function(white) Signs.stand(self.m.id, t, 128, c.feet, white) end)
  self.film:words(App.content.filmText("hatching"), self.film.look.y.above, -1, t - c.words, t - c.leave, 1)
  self.film:ending("born", self.m, t, self.ended)
end

return S
