-- A new game: boy or girl, then the name; then the story begins. The original asks the same in the same order.
-- Lost Evolution shows its own pictures (src/ui/keyboard.lua) and asks once more in the end.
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
local Parts = require("src.ui.parts")
local Keyboard = require("src.ui.keyboard")
local Typed = require("src.typed")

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
  local own = Typed.suggested(App.content, self.sel == 2)
  Scenes.push(require("src.scenes.naming").new({
    title = T("begin.name"),
    default = own,
    max = Rules.names.player,
    text = App.content.game.heroNames and own or App.state.name,
    ask = true,
    back = true,
    start = true,
    done = function(name, kept)
      if name then
        App.state.name, App.state.nameKept = name, kept
        if not Keyboard.get() then return self.done() end
        self.sure = 1
      end
    end,
  }))
end

-- "Is your name ...?" i: 1 yes, 2 no
function W:answer(i)
  self.sure = nil
  if i == 1 then self.done() end
end

function W:pressed(a, isRepeat)
  if self.sure then
    if a == "up" or a == "down" then
      self.sure = 3 - self.sure
    elseif a == "primary" and not isRepeat then
      self:answer(self.sure)
    elseif a == "secondary" and not isRepeat then
      self:answer(2)
    end
    return
  end
  if a == "left" or a == "right" or a == "up" or a == "down" then
    self.sel = 3 - self.sel
  elseif a == "primary" and not isRepeat then
    self:choose()
  end
end

function W:pointer(x, y)
  for i, r in ipairs(self.rects or {}) do
    if Layout.holds(r, x, y) then
      if self.sure then return self:answer(i) end
      self.sel = i
      return self:choose()
    end
  end
end

-- The pages of the original: the logo, the question on a strip, two pictures or two answers below it
function W:original()
  local lg, hero = love.graphics, App.content.game.maps.hero
  local k = Keyboard.zoom(256, 284)
  local x, y = View.w / 2 - 128 * k, (View.h - 284 * k) / 2
  Keyboard.ground(k)
  Keyboard.logo(y + 4 * k, k)
  self.rects = {}
  local function walker(i, cx, cy, on)
    local sp = App.content.fieldSprite(i == 1 and hero.boy or hero.girl)
    if not sp then return end
    lg.push()
    lg.translate(math.floor(cx), math.floor(cy))
    lg.scale(k)
    G.fieldSprite(sp, on and 15 or 7, self.t * 60, 0, 0)
    lg.pop()
  end
  if self.sure then
    local text = T("begin.sure", T(self.sel == 1 and "begin.isboy" or "begin.isgirl"), App.state.name)
    walker(self.sel, View.w / 2, y + 132 * k, true)
    Keyboard.strip(text, y + 137 * k, k)
    for i, answer in ipairs({ "yes", "no" }) do
      local r = { x + 4 * k, y + (180 + 44 * (i - 1)) * k, 248 * k, 34 * k }
      self.rects[i] = r
      if not Parts.draw(i == self.sure and "choice.on" or "choice", r[1], r[2], r[3], r[4]) then
        lg.setColor(1, 1, 1)
        lg.rectangle("fill", r[1], r[2], r[3], r[4])
      end
      lg.setFont(App.fonts.normal)
      lg.setColor(0.12, 0.2, 0.28)
      lg.printf(T(answer), r[1], Layout.middle(r[2], r[4], App.fonts.normal), r[3], "center")
    end
    return
  end
  Keyboard.strip(T("begin.who"), y + 133 * k, k)
  for i = 1, 2 do
    local on, px, py = i == self.sel, x + (i == 1 and 16 or 144) * k, y + 182 * k
    Keyboard.hero(i, on and 1 + math.floor(self.t * 6) % 3 or 4, px, py, k)
    self.rects[i] = { px + 8 * k, py + 8 * k, 80 * k, 80 * k }
    walker(i, px + (i == 1 and 8 or 88) * k, py + 94 * k, on)
  end
end

function W:draw()
  if Keyboard.get() then return self:original() end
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
  lg.printf(Input.named(Input.tell("primary"), T("key.choose")), 0, h * 0.3 + 176, w, "center")
end

return W
