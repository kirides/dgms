-- The film while a Digimon gets another form in the DigiLab of Digimon Story: Lost Evolution (0x020F6430), then a name
-- for the new form. Numbers: `change` of data/games/lostevo/digilab.lua, in steps.
local Scenes = require("src.core.scenes")
local App = require("src.app")
local Sound = require("src.sound")
local Film = require("src.ui.formfilm")
local Page = require("src.ui.page")
local Signs = require("src.ui.digimonsigns")

local S = Page.kind()

-- m has its new form already; from: the species it was; upper(): draws what stays on the upper screen
function S.new(m, from, back, upper)
  local self = Page.begin(S, { m = m, from = from, above = upper, name = App.content.species[from].name })
  self.say = back and "degenerated" or "digivolved"
  self:await()
  local c = self.look.change
  local films = App.content.game.films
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
  self.film:clear()
  Scenes.pop()
end

function S:act(a)
  if a ~= "primary" then return end
  local c = self.look.change
  self.ended = self.t
  self:darken(c.ends, function()
    local own = self.look.own
    Scenes.push(require("src.scenes.nickname").new(self.m, own.title):rises(own.naming))
  end)
end

function S:touch() self:act("primary") end

function S:lower()
  local c, content, t = self.look.change, App.content, self.t
  self.film:draw(t, function(white)
    if t < c.shape then return end
    if white > 0 then return Signs.stand(self.from, t, 128, c.feet, white, "add") end
    Signs.stand(self.from, t, 128, c.feet, 1 - self.film.part(t, c.shape, c.shown), "lighten")
  end, function(white) Signs.stand(self.m.id, t, 128, c.feet, white, "lighten") end)
  self.film:words(content.filmText(self.say, self.name), self.film.look.y.below, -1, t - c.words, t - c.leave, 1)
  self.film:ending("newform", self.m, t, self.ended)
end

function S:upper() self.above() end

return S
