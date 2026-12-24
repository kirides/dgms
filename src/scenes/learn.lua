-- A Digimon that knows four skills could learn another one: which one shall it forget? Data: m.wants, see E.undecided
-- in src/evolve.lua. Goes on with the next one until nobody has to decide any more.
local T = require("src.lang").text
local View = require("src.core.view")
local Input = require("src.core.input")
local Scenes = require("src.core.scenes")
local G = require("src.gfx")
local Skin = require("src.ui.skin")
local Layout = require("src.ui.layout")
local App = require("src.app")
local Evolve = require("src.evolve")
local List = require("src.ui.list")

local L = { overlay = true }
L.__index = L
local GOLD, PALE = { 1, 0.9, 0.5 }, { 0.8, 0.9, 1 }

function L.new()
  local self = setmetatable({ list = List.new(nil, true) }, L)
  self:next()
  return self
end

function L:enter() Input.padVisible = false end

-- Returns false when there is nothing left to decide.
function L:next()
  self.sure = nil
  self.m, self.id = Evolve.undecided(App.state)
  if not self.m then return false end
  local skills = App.content.skills
  local rows = {
    { title = T("learn.new") },
    { label = skills[self.id].name, skill = skills[self.id] },
    { title = T("learn.known") },
  }
  for i, id in ipairs(self.m.moves) do
    rows[#rows + 1] = { label = skills[id].name, skill = skills[id], slot = i }
  end
  self.list.sel = 4
  self.list:set(rows)
  return true
end

function L:confirm()
  local row = self.list:current()
  if not row then return end
  if not self.sure then
    self.sure = true
    return
  end
  Evolve.decide(App.content, self.m, row.slot)
  if not self:next() then Scenes.pop() end
end

function L:pressed(a, isRepeat)
  if a == "up" or a == "down" then
    self.list:move(a == "up" and -1 or 1)
    self.sure = nil
  elseif isRepeat then
    return
  elseif a == "primary" then
    self:confirm()
  elseif a == "secondary" or a == "menu" then
    self.sure = nil
  end
end

function L:pointer(x, y)
  local o = self.ok
  if o and Layout.holds(o, x, y) then return self:confirm() end
  if self.list:click(x, y) ~= nil then self.sure = nil end
end

function L:draw()
  local W, H, lg = View.w, View.h, love.graphics
  lg.setColor(0, 0, 0, 0.55)
  lg.rectangle("fill", 0, 0, W, H)
  local x, y, w, h = 24, 20, W - 48, H - 40
  Skin.card("blue", x, y, w, h)
  if not self.m then return end
  local small, row = App.fonts.small, self.list:current()
  local new = App.content.skills[self.id].name
  G.text(T("learn.can", self.m.name, new), x + 14, y + 10, GOLD, App.fonts.normal)
  local lw = math.floor(w * 0.45)
  self.list:draw(x + 12, y + 34, lw, h - 66, true)
  local dx, dw = x + lw + 28, w - lw - 40
  if row then
    G.text(row.skill.name, dx, y + 34, nil, App.fonts.big)
    local yy = y + 60
    local function say(text, color)
      for _, l in ipairs(select(2, small:getWrap(text, dw))) do
        G.text(l, dx, yy, color or PALE, small)
        yy = yy + 14
      end
    end
    local element = (App.content.game.elements or {})[row.skill.element]
    say(element and T("learn.elementmp", element, row.skill.sp or 0) or T("learn.mp", row.skill.sp or 0))
    yy = yy + 8
    say(row.slot and T("learn.replace", row.skill.name, new) or T("learn.without", new), GOLD)
    local o = { dx, y + h - 58, 110, 22 }
    self.ok = o
    Skin.button(self.sure and T("yes") or T("learn.choose"), o[1], o[2], o[3], self.sure)
  end
  G.text(
    self.sure and Skin.keys("primary", "yes", "secondary", "no") or Skin.keys("primary", "choose"),
    x + 14,
    y + h - 20,
    PALE,
    small
  )
end

return L
