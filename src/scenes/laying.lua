-- Two Digimon make a DigiEgg: both come together before the film of the original, then the egg with its size in
-- centimetres (Dawn 0x02034774; the words and numbers are sprites of the game, places and pictures before that are
-- ours).
local View = require("src.core.view")
local Input = require("src.core.input")
local Scenes = require("src.core.scenes")
local G = require("src.gfx")
local App = require("src.app")
local Sound = require("src.sound")
local Eggs = require("src.eggs")
local Film = require("src.rom.film")
local Layout = require("src.ui.layout")

local L = {}
L.__index = L
local WHITE = 31 -- ticks until the white after the burst is gone

-- a, b = species of the parents; egg = the new Digimon record; done() is called when the player goes on
function L.new(a, b, egg, done)
  return setmetatable({ parents = { a, b }, id = egg.id, digits = Eggs.digits(egg.egg.size), done = done, t = 0 }, L)
end

function L:enter()
  Input.padVisible = false
  local films, born = App.content.game.films, App.content.game.eggs.born
  self.tune = Sound.playing()
  self.film = App.content.film and films and App.content.film(films.stage[0])
  self.burst = born.wait - (self.film and (self.film.count - self.film.round) * self.film.ticks or 0)
  if films then
    Sound.music(films.tune)
    Sound.effect(films.effect)
  end
end

function L:over() return self.t * 60 >= App.content.game.eggs.born.wait end

function L:update(dt)
  local before = self:over()
  self.t = self.t + dt
  if not before and self:over() and App.content.game.films then Sound.effect(App.content.game.films.effect) end
end

function L:quiet() return true end
function L:pressed(a, isRepeat)
  if isRepeat or a ~= "primary" and a ~= "secondary" then return end
  if not self:over() then
    self.t = App.content.game.eggs.born.wait / 60
    return
  end
  Sound.music(self.tune)
  Scenes.pop()
  if self.done then self.done() end
end

function L:pointer() self:pressed("primary") end

function L:draw()
  local lg, content, W, H = love.graphics, App.content, View.w, View.h
  local ticks, born = self.t * 60, content.game.eggs.born
  lg.setColor(0.04, 0.06, 0.16)
  lg.rectangle("fill", 0, 0, W, H)
  if self.film then
    local k = Film.at(self.film, ticks, self.burst)
    if self.shown ~= k then
      local data = love.image.newImageData(self.film.w, self.film.h, "rgba8", self.film.picture(k))
      if self.image then
        self.image:replacePixels(data)
      else
        self.image = lg.newImage(data)
        self.image:setFilter("nearest", "nearest")
      end
      self.shown = k
    end
    local s = math.max(W / self.film.w, H / self.film.h)
    lg.setColor(1, 1, 1)
    lg.draw(self.image, (W - self.film.w * s) / 2, (H - self.film.h * s) / 2, 0, s)
  end
  local feet = H * 0.62
  if not self:over() then
    local k = math.min(1, ticks / self.burst)
    local apart, pale = W * 0.28 * (1 - k * k * (3 - 2 * k)), math.max(0, (k - 0.5) * 2)
    for i, id in ipairs(self.parents) do
      local x = W / 2 + (i == 1 and -apart or apart)
      G.digimon(content, id, x, feet, 128)
      if pale > 0 then G.shape(content, id, x, feet, 128, { 1, 1, 1, pale }) end
    end
    lg.setColor(1, 1, 1, Layout.clamp((ticks - self.burst) / (born.wait - self.burst + 1), 0, 1))
    lg.rectangle("fill", 0, 0, W, H)
    return
  end
  G.digimon(content, self.id, W / 2, feet, 128)
  local banner, numbers = content.menuSprite(born.banner), content.menuSprite(born.numbers)
  if banner and numbers then
    lg.push()
    lg.translate(math.floor(W / 2 - 160), math.floor(H * 0.14))
    lg.scale(2)
    G.fieldSprite(banner, 0, 0, 0, 16)
    lg.pop()
    lg.push()
    lg.translate(math.floor(W / 2 - 2 * 116), math.floor(H * 0.76))
    lg.scale(2)
    G.fieldSprite(banner, 1, 0, 72, 0)
    for _, d in ipairs(self.digits) do
      G.fieldSprite(numbers, d[1], 0, d[2], 0)
    end
    lg.pop()
  end
  lg.setColor(1, 1, 1, math.max(0, 1 - (ticks - born.wait) / WHITE))
  lg.rectangle("fill", 0, 0, W, H)
end

return L
