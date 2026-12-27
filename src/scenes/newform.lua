-- The film while a Digimon gets another form in the DigiLab of Digimon Story: Lost Evolution (0x020F6430), then a name
-- for the new form. Numbers: `change` of data/games/lostevo/digilab.lua, in steps.
local Scenes = require("src.core.scenes")
local App = require("src.app")
local Sound = require("src.sound")
local Film = require("src.rom.film")
local Two = require("src.ui.twoscreens")
local Page = require("src.ui.page")
local Signs = require("src.ui.digimonsigns")

local S = Page.kind()

-- m has its new form already; from: the species it was; upper(): draws what stays on the upper screen
function S.new(m, from, back, upper)
  local self = Page.begin(S, { m = m, from = from, above = upper, name = App.content.species[from].name })
  self.say = back and "degenerated" or "digivolved"
  self.events, self.busy, self.to = {}, true, 1 -- not light at once
  local c = self.look.change
  local films = App.content.game.films
  self.film = App.content.film(films.stage[App.content.species[from].base.stage] or 0)
  self:after(c.tune, function() Sound.music(films.tune) end)
  self:after(c.light, function() self.to = 0 end)
  self:after(c.words, function() Sound.effect(films.effect) end)
  self:after(c.over, function()
    Sound.effect(films.effect)
    self.busy = false
  end)
  return self
end

function S:resume()
  Page.enter(self)
  Scenes.pop()
end

function S:act(a)
  if a ~= "primary" then return end
  local c = self.look.change
  self:sound("yes")
  self.ended = self.t
  self:darken(c.ends, function()
    Sound.music(App.content.game.lab.tune)
    Scenes.push(require("src.scenes.nickname").new(self.m))
  end)
end

function S:touch() self:act("primary") end

-- How white it is at step t, of 31: before the burst, after it
local function white(c, t)
  if t < c.new then return math.max(0, math.min(30, 1 + math.floor((t - c.pale) / c.every))) end
  local n = 30
  for _, s in ipairs(c.clear) do
    if t >= s[1] then n = s[2] end
  end
  return n
end

-- From `from` to `to`, how far, 0 to 1
local function part(t, from, to) return math.max(0, math.min(1, (t - from) / (to - from))) end

function S:picture(k)
  if self.k ~= k then
    local film = self.film
    local data = love.image.newImageData(film.w, film.h, "rgba8", film.picture(k))
    if self.image then
      self.image:replacePixels(data)
    else
      self.image = love.graphics.newImage(data)
      self.image:setFilter("nearest", "nearest")
    end
    self.k = k
  end
  return self.image
end

-- Words that come in from a side and go out again; side: -1 from the left, 1 from the right; came, went: steps since
function S:words(text, y, side, came, went, out)
  local c = self.look.change
  if came < 0 then return end
  local dx = side * (c.come[came + 1] or 0)
  if went and went >= 0 then
    if went >= #c.go then return end
    dx = out * c.go[went + 1]
  end
  Two.text(c.font, text, { x = dx, y = y, w = 256, align = "center", ink = Page.inks.film })
end

function S:lower()
  local c, films, content, t = self.look.change, App.content.game.films, App.content, self.t
  local lg, alpha = love.graphics, white(c, t) / 31
  local at = math.max(0, t - c.begins)
  lg.setColor(1, 1, 1)
  lg.draw(self:picture((Film.at(self.film, at, c.burst - c.begins))), 0, films.y)
  lg.setColor(1, 1, 1, alpha)
  lg.rectangle("fill", 0, films.y, Two.W, films.h)
  if t >= c.new then
    Signs.stand(self.m.id, t, 128, c.feet, 1 - part(t, c.form[1], c.form[2]))
  elseif t >= c.shape then
    Signs.stand(self.from, t, 128, c.feet, math.max(alpha, 1 - part(t, c.shape, c.shown)))
  end
  lg.setColor(0, 0, 0)
  lg.rectangle("fill", 0, 0, Two.W, films.y)
  lg.rectangle("fill", 0, films.y + films.h, Two.W, Two.H - films.y - films.h)
  self:words(content.filmText(self.say, self.name), c.y.below, -1, t - c.words, t - c.leave, 1)
  local went = self.ended and t - self.ended - 3
  local own = content.species[self.m.id]
  self:words(content.filmText("stage", content.game.stages[own.base.stage]), c.y.above, -1, t - c.over, went, -1)
  self:words(content.filmText("newform", own.name), c.y.below, 1, t - c.over, went, 1)
end

function S:upper() self.above() end

return S
