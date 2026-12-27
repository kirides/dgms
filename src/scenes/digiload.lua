-- Digimon Load in the DigiLab of Digimon Story: Lost Evolution: one Digimon gets a little of what another has, which is
-- lost then. Two lists (src/scenes/digimonlist.lua), two questions with what would become of its values, a bar that gets
-- full. Numbers: `loads` of data/games/lostevo/digilab.lua, the rules: src/evolve.lua.
local Scenes = require("src.core.scenes")
local App = require("src.app")
local G = require("src.gfx")
local Evolve = require("src.evolve")
local Two = require("src.ui.twoscreens")
local Page = require("src.ui.page")
local Signs = require("src.ui.digimonsigns")
local Compare = require("src.ui.compare")
local DigimonList = require("src.scenes.digimonlist")
local Typed = require("src.typed")

local function look() return App.content.game.lab.menu.loads end

local function refused(main)
  return function(m)
    local why = Evolve.loadRefused(App.state, m, main)
    return why and Page.text("lab", look().refused[why])
  end
end

-- A text with both names
local function both(text, main, sub)
  return App.content.restoration.text("lab", text, Typed.mon(App.content, main), Typed.mon(App.content, sub))
end

-- The bar that gets full ----------------------------------------------------------------------------------------------
local Run = Page.kind()
local DARK = 17 -- steps in which a page gets dark

-- upper(): draws what stays on the upper screen; done(): it was changed
function Run.new(main, sub, upper, done)
  local self = Page.begin(Run, { main = main, sub = sub, above = upper, done = done })
  self:await()
  local c = look().times
  self.t = c.dark + DARK
  local function at(step, f) self:after(step - self.t, f) end
  at(c.light, function() self.to = 0 end)
  at(c.sound, function() self:sound("loads") end)
  at(c.complete, function() self:sound("loaded") end)
  at(c.says, function()
    self:sound("box")
    self.says, self.busy = true, false
  end)
  return self
end

function Run:act(a)
  if a ~= "primary" then return end
  self:sound("yes")
  self:darken(look().times.ends, function()
    Evolve.load(App.state, App.content, self.main, self.sub)
    self.done()
    Scenes.pop()
  end)
end

function Run:touch() self:act("primary") end
function Run:upper() self.above() end

-- How far the bar is, 0 to 1: a hundredth every other step; and how white what is full, and in which way (Two.pale)
function Run:far()
  local c = look().times
  if self.t >= c.complete then return 1 end
  return math.max(0, math.floor((self.t - c.runs) / 2) / 100)
end
function Run:white()
  local p = self.t - look().times.flash
  if p <= 0 or p >= 16 then return 0 end
  p = p % 8
  if p > 0 and p <= 4 then return math.min(31, 8 * p) / 31, "add" end
  return p == 0 and 0 or (8 * (8 - p) - 1) / 31, "lighten"
end

local function put(o, x, y, alpha) Two.sheet(o.sheet, x or o.x, y or o.y, o.part, alpha) end

-- m in its bar; gone: how much of it, it goes into the ground; white, how: its picture
function Run:row(i, m, gone, white, how)
  local o, p = look().rows, look().rows.plain
  local y = o[i].y
  local function bar(alpha)
    put(o, 0, y, alpha)
    Page.fill(p[1], y + p[2], p[3], p[4], p[5], p[6], p[7], alpha)
  end
  bar()
  if gone < 1 then
    Signs.name(Typed.mon(App.content, m), o.name.x, y + o.name.y, 64)
    Signs.signs(m.id, o.signs.x, y + o.signs.y)
    Signs.level(m.level, o.level.x, y + o.level.y, true)
    local function walks() Two.sprite(App.content.species[m.id].walker, 5, self.t, o.walks.x, y + o.walks.y) end
    walks()
    if white > 0 then Two.pale(walks, white, how) end
    if gone > 0 then
      Two.sheet(self.look.ground, 0, 0, nil, gone)
      bar(gone)
    end
  end
  Two.text(0, Page.text("lab", o[i].text), { x = o.word.x, y = y + o.word.y, w = 80, ink = Page.inks.plain })
end

-- What is full of the bar comes in from the left
function Run:bar(far)
  local b, lg = look().bar, love.graphics
  local w = math.floor(b.w * far)
  if w == 0 then return end
  local image = G.picture(App.content.battleParts.panel(b.sheet))
  self.quad = self.quad or lg.newQuad(0, 0, 1, 1, image:getDimensions())
  self.quad:setViewport(8 * b.part[1] + b.w - w, 8 * b.part[2], w, b.h, image:getDimensions())
  lg.setColor(1, 1, 1)
  lg.draw(image, self.quad, b.x, b.y)
end

function Run:lower()
  local o = look()
  local far, white, how = self:far(), self:white()
  Two.sheet(self.look.ground)
  -- the Sub Digimon first, as the ground is drawn over it: 15 steps, of 16 that it would need
  local left = far < 0.02 and 16 or 15 - math.floor(15 * far + 1e-6)
  self:row(2, self.sub, 1 - left / 16, 0)
  self:row(1, self.main, 0, white, how)
  put(o.box)
  if far == 1 then put(o.ready) end
  self:bar(far)
  if white > 0 then Two.pale(function() self:bar(far) end, white, how) end
  if self.says then self:refuse(both(o.says.text, self.main, self.sub), self.look.refusal.arrow) end
end

-- The questions, over the list -----------------------------------------------------------------------------------------
local Ask = Page.kind()

function Ask.new(list, main, sub, done)
  local self = Page.begin(Ask, { list = list, main = main, sub = sub, done = done })
  self:await()
  self.dark, self.to = 0, 0 -- it is light already
  list.asked = true
  self.rows = Compare.rows(main, Evolve.loaded(App.content, main, sub))
  local o = look().asks
  self:swap(function() self.compares = true end, function() self:ask(1) end, o.opens, o.holds)
  return self
end

function Ask:ask(i)
  self:sound("box")
  self.at, self.chosen, self.busy = i, 2, false -- the second answer is chosen at first
end

-- The box goes, then the upper screen changes
function Ask:leave()
  local o = look().asks
  self.busy = true
  self:after(o.gone, function() self.at = nil end)
  self:swap(function() self.compares = false end, function()
    self.list.asked = nil
    Scenes.pop()
  end, o.back, o.holds)
end

function Ask:answer()
  local o = look()
  self:sound("yes")
  if self.chosen == 2 then return self:leave() end
  if self.at == 1 then
    return self:opens(o.asks.gone, function() self:ask(2) end)
  end
  self:after(o.times.dark, function() self.at = nil end)
  self:darken(o.times.dark, function()
    Scenes.push(Run.new(self.main, self.sub, function() self:upper() end, function()
      self.over = true
      self.done()
    end))
  end)
end

function Ask:resume()
  Page.enter(self)
  if self.over then Scenes.pop() end
end

function Ask:pick(i)
  if i == self.chosen then return end
  self.chosen = i
  self:after(2, function() self:sound("move") end)
end

function Ask:act(a)
  if a == "primary" then
    self:answer()
  elseif a == "up" or a == "down" then
    self:pick(a == "up" and 1 or 2)
  elseif a == "secondary" then
    self:sound("no")
    self:leave()
  end
end

function Ask:touch(_, y)
  local i = self:answerAt(y)
  if i and i == self.chosen then return self:answer() end
  if i then self:pick(i) end
end

function Ask:upper()
  if not self.compares then return self.list:upper() end
  local o, f = look(), self.look.forms
  local m = self.main
  Two.sheet(self.look.ground)
  Two.sheet(f.box.sheet, 0, f.box.y, f.box.part)
  Signs.name(Typed.mon(App.content, m), f.name.x, f.name.y, 64)
  Signs.signs(m.id, o.icons.x, o.icons.y)
  Signs.level(m.level, o.level.x, o.level.y, true)
  Two.sprite(App.content.species[m.id].walker, 5, self.t, o.walks.x, o.walks.y)
  Compare.draw(self.rows, self.t)
  Two.sprite(o.title, 0, self.t, 0, 0)
end

function Ask:lower()
  self.list:lower()
  local q = self.at and look().asks[self.at]
  if not q then return end
  local words = self.at == 1 and both(q.text, self.main, self.sub) or Page.text("lab", q.text)
  self:box(words, self.look.question.answers, self.chosen, { Page.text("lab", q.yes), Page.text("lab", q.no) })
end

local D = {}
local FRIEND = { 21, "loyalty" } -- a text of `view` and the value

function D.new()
  local o, kept = look(), {}
  return DigimonList.new(function(main, first)
    return DigimonList.new(function(sub, second)
      return Ask.new(second, main, sub, function()
        second.over, first.anew = true, true
        for k in pairs(kept) do -- the next one begins at the top again
          kept[k] = nil
        end
      end)
    end, {
      title = o.title,
      head = o.sub,
      refused = refused(main),
      chosen = main,
      asks = true,
      last = FRIEND,
      kept = kept,
      says = { sound = 4, box = 5, there = 7 },
    })
  end, {
    title = o.title,
    head = o.main,
    refused = refused(),
    last = FRIEND,
    says = { sound = 2, box = 3, there = 5 },
    holds = o.holds,
  })
end

return D
