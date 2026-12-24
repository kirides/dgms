-- A new game: boy or girl, then the name; then the story begins. The original asks the same in the same order.
-- NewGame.new(done): done() is called when both are chosen and stored in App.state.
local T = require("src.lang").text
local View = require("src.core.view")
local Input = require("src.core.input")
local Scenes = require("src.core.scenes")
local G = require("src.gfx")
local Skin = require("src.ui.skin")
local Layout = require("src.ui.layout")
local App = require("src.app")
local Rules = require("data.rules")
local Sound = require("src.sound")

local W = {}
W.__index = W
local CHOICES = { "begin.boy", "begin.girl" }

function W.new(done) return setmetatable({ sel = 1, t = 0, done = done }, W) end
function W:enter()
  Input.padVisible = false
  Sound.scene("title")
end

function W:resume() Input.padVisible = false end
function W:update(dt) self.t = self.t + dt end

function W:choose()
  local hero = App.content.game.maps.hero
  App.state.flags[hero.girlFlag] = self.sel == 2 or nil
  Scenes.push(require("src.scenes.naming").new({
    title = T("begin.name"),
    max = Rules.names.player,
    text = App.state.name,
    back = true,
    done = function(name)
      if name then
        App.state.name = name
        self.done()
      end
    end,
  }))
end

function W:pressed(a, isRepeat)
  if a == "left" or a == "right" or a == "up" or a == "down" then
    self.sel = 3 - self.sel
  elseif a == "primary" and not isRepeat then
    self:choose()
  end
end

function W:pointer(x, y)
  for i, r in ipairs(self.rects or {}) do
    if Layout.holds(r, x, y) then
      self.sel = i
      return self:choose()
    end
  end
end

function W:draw()
  local lg, w, h, hero = love.graphics, View.w, View.h, App.content.game.maps.hero
  local look = Skin.dress()
  if look then look.background(self.t) end
  for i = 0, look and -1 or 35 do
    local k = i / 35
    lg.setColor(0.05 + 0.1 * k, 0.08 + 0.15 * k, 0.2 + 0.2 * k)
    lg.rectangle("fill", 0, i * h / 36, w, h / 36 + 1)
  end
  lg.setFont(App.fonts.big)
  lg.setColor(1, 1, 1)
  lg.printf(T("begin.who"), 0, h * 0.16, w, "center")
  self.rects = {}
  for i, label in ipairs(CHOICES) do
    label = T(label)
    local bw, bh = 130, 160
    local x, y, on = w / 2 + (i == 1 and -bw - 12 or 12), h * 0.3, i == self.sel
    self.rects[i] = { x, y, bw, bh }
    G.panel(x, y, bw, bh, 0.95)
    if on and look then
      look.chosen(x, y, bw, bh)
    elseif on then
      lg.setColor(1, 0.85, 0.3)
      lg.setLineWidth(2)
      lg.rectangle("line", x, y, bw, bh, 6, 6)
      lg.setLineWidth(1)
    end
    local sp = App.content.fieldSprite and App.content.fieldSprite(i == 1 and hero.boy or hero.girl)
    if sp then
      lg.push()
      lg.translate(x + bw / 2, y + bh - 44)
      lg.scale(2)
      G.fieldSprite(sp, on and 15 or 7, self.t * 60, 0, 0) -- the chosen one walks
      lg.pop()
    end
    lg.setFont(App.fonts.talk)
    lg.setColor(1, 1, 1)
    lg.printf(label, x, y + bh - 28, bw, "center")
  end
  lg.setFont(App.fonts.small)
  lg.setColor(0.7, 0.8, 0.9)
  lg.printf(Input.tell("primary") .. ": " .. T("key.choose"), 0, h * 0.3 + 176, w, "center")
end

return W
