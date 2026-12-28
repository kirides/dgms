-- The film behind a Digimon that gets a form in the DigiLab of Digimon Story: Lost Evolution (0x020F6430), on the lower
-- screen: it turns white, a burst, and there is the new one. Words run through above and below it. The times are those of
-- a page in data/games/lostevo/digilab.lua, in steps since it began.
local App = require("src.app")
local Film = require("src.rom.film")
local Two = require("src.ui.twoscreens")
local Page = require("src.ui.page")
local F = {}
F.__index = F
local WAITS = 4 -- steps from the button until the last words go

function F.new(times)
  return setmetatable({ times = times, film = App.content.film(0), look = App.content.game.lab.menu.film }, F)
end

-- From `from` to `to`, how far, 0 to 1
function F.part(t, from, to) return math.max(0, math.min(1, (t - from) / (to - from))) end

-- How white it is at step t, of 31: up, and after the burst down again
function F:white(t)
  local c, every = self.times, self.look.every
  local v = t < c.new and 1 + math.floor((t - c.pale) / every) or 31 - math.floor((t - c.fades) / every)
  return math.max(0, math.min(31, v))
end

-- The same of the new form, which gets its colours faster
function F:form(t) return math.max(0, math.min(31, 31 - 2 * math.floor((t - self.times.form) / self.look.every))) end

function F:picture(k)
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

-- old(white) draws what is there before the burst, new(white) what is after it; white: 0 to 1
function F:draw(t, old, new)
  local c, films, lg = self.times, App.content.game.films, love.graphics
  local white = self:white(t) / 31
  local k = Film.at(self.film, math.max(0, t - c.begins), c.burst - c.begins)
  lg.setColor(1, 1, 1)
  lg.draw(self:picture(k), 0, films.y)
  -- whiter by so much, and back: as white at least (as Two.pale)
  lg.setColor(white, white, white)
  lg.setBlendMode(t < c.new and "add" or "lighten", "premultiplied")
  lg.rectangle("fill", 0, films.y, Two.W, films.h)
  lg.setBlendMode("alpha")
  if t < c.new then
    old(white)
  else
    new(self:form(t) / 31)
  end
  lg.setColor(0, 0, 0)
  lg.rectangle("fill", 0, 0, Two.W, films.y)
  lg.rectangle("fill", 0, films.y + films.h, Two.W, Two.H - films.y - films.h)
end

-- Words that come in from a side and go out again: -1 from or to the left, 1 the right; came, went: steps since. Those
-- above begin at the left edge, those below end at the right one
function F:words(text, y, side, came, went, out)
  local look = self.look
  if came < 0 then return end
  local dx = side * (look.come[came + 1] or 0)
  if went and went >= 0 then
    if went >= #look.go then return end
    dx = out * look.go[went + 1]
  end
  Two.text(
    look.font,
    text,
    { x = dx, y = y, w = Two.W, align = y == look.y.below and "right" or nil, ink = Page.inks.film }
  )
end

-- The stage of m above and what it is now below, until some steps after the button
function F:ending(what, m, t, ended)
  local c, content, went = self.times, App.content, ended and t - ended - WAITS
  local sp = content.species[m.id]
  local y = self.look.y
  self:words(
    " " .. content.filmText("stage", content.game.stages[sp.base.stage] .. " "),
    y.above,
    -1,
    t - c.over,
    went,
    1
  )
  self:words(content.filmText(what, sp.name), y.below, 1, t - c.over, went, -1)
end

return F
