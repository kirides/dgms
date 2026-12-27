-- Dawn and Dusk: which three Digimon to begin with. The names, words and members of the packs come from the ROM
-- (content.packs). Packs.new(done): done() is called when the chosen ones are in App.state.party and have their names.
local T = require("src.lang").text
local View = require("src.core.view")
local Input = require("src.core.input")
local Scenes = require("src.core.scenes")
local Rules = require("data.rules")
local G = require("src.gfx")
local App = require("src.app")
local St = require("src.state")
local Skin = require("src.ui.skin")
local Layout = require("src.ui.layout")
local U = require("data.ui.packs")

local P = {}
P.__index = P

function P.new(done) return setmetatable({ sel = 1, t = 0, done = done, answer = 1 }, P) end
function P:enter() Input.padVisible = false end
function P:update(dt) self.t = self.t + dt end

function P:take()
  local s = App.state
  s.party = {}
  for _, m in ipairs(App.content.packs[self.sel].members) do
    s.party[#s.party + 1] = St.newMon(App.content, m.species, m.level)
  end
  local team = {}
  for _, i in ipairs({ 2, 1, 3 }) do
    team[#team + 1] = s.party[i]
  end -- the original asks for the one in the middle first
  if #team < #s.party then team = { unpack(s.party) } end
  St.arrange(s.party)
  self:nickname(team, 1)
end

-- A nickname for each. The name of the species stands there, as far as it fits; left like that, the Digimon is called
-- after its species, with the fix "names" by its whole name.
function P:nickname(team, i)
  local m = team[i]
  if not m then return self.done() end
  local own, max = App.content.species[m.id].name, Rules.names.digimon
  local short = require("src.scenes.naming").cut(own, max)
  Scenes.push(require("src.scenes.naming").new({
    title = T("begin.nickname", own),
    max = max,
    text = short,
    ask = own,
    back = true,
    done = function(name)
      if name and name ~= short then St.rename(App.content, m, name) end
      self:nickname(team, i + 1)
    end,
  }))
end

function P:pressed(a, isRepeat)
  if self.asking then -- "Choose this pack?"
    if a == "up" or a == "down" or a == "left" or a == "right" then
      self.answer = 3 - self.answer
    elseif isRepeat then
      return
    elseif a == "secondary" then
      self.asking = nil
    elseif a == "primary" then
      self.asking = nil
      if self.answer == 1 then self:take() end
    end
    return
  end
  local n = #App.content.packs
  if a == "up" or a == "left" then
    self.sel = (self.sel - 2) % n + 1
  elseif a == "down" or a == "right" then
    self.sel = self.sel % n + 1
  elseif a == "primary" and not isRepeat then
    self.asking, self.answer = true, 1
  end
end

local hit = Layout.holds
function P:pointer(x, y)
  for i, r in ipairs(self.rects or {}) do
    if hit(r, x, y) then
      if self.asking then
        self.answer = i
        return self:pressed("primary")
      end
      if self.sel == i then return self:pressed("primary") end -- the first tap shows it, the second takes it
      self.sel = i
    end
  end
end

local function button(self, i, label, x, y, w, h, on)
  local lg = love.graphics
  self.rects[i] = { x, y, w, h }
  G.panel(x, y, w, h, 0.95)
  local look = Skin.dress()
  if on and look then
    look.chosen(x, y, w, h)
  elseif on then
    lg.setColor(1, 0.85, 0.3)
    lg.setLineWidth(2)
    lg.rectangle("line", x, y, w, h, 6, 6)
    lg.setLineWidth(1)
  end
  local text, font = Layout.fit(label, w - 12, App.fonts.talk, App.fonts.normal, App.fonts.small, App.fonts.tiny)
  lg.setFont(font)
  lg.setColor(1, 1, 1)
  lg.printf(text, x, Layout.middle(y, h, font), w, "center")
end

function P:draw()
  local lg, w, h, content = love.graphics, View.w, View.h, App.content
  local packs = content.packs
  local look = Skin.dress()
  if look then
    look.background(love.timer.getTime())
  else
    lg.setColor(U.back)
    lg.rectangle("fill", 0, 0, w, h)
  end
  lg.setFont(App.fonts.big)
  lg.setColor(1, 1, 1)
  local width, down = math.min(U.width, w - 24), math.floor((h - 360) * 0.4)
  local list, top = math.floor(U.list * width / U.width), U.top + down
  lg.printf(packs.title, 0, U.title + down, w, "center")
  self.rects = {}
  local pack, x0 = packs[self.sel], (w - width) / 2
  if self.asking then
    for i = 1, 2 do
      button(self, i, packs.answers[i], x0, top + 40 + (i - 1) * U.step, list, U.button, i == self.answer)
    end
    lg.setFont(App.fonts.small)
    lg.setColor(0.8, 0.9, 1)
    lg.printf(packs.ask, x0, top + 14, list, "center")
  else
    for i, p in ipairs(packs) do
      button(self, i, p.name, x0, top + (i - 1) * U.step, list, U.button, i == self.sel)
    end
  end
  local x, bw = x0 + list + 16, width - list - 16
  G.panel(x, top, bw, U.box, 0.95)
  for i, m in ipairs(pack.members) do
    local cx = x + bw * (2 * i - 1) / 6
    lg.setColor(1, 1, 1)
    G.digimon(content, m.species, cx, top + U.ground, U.character)
    lg.setFont(App.fonts.small)
    lg.setColor(1, 1, 1)
    lg.printf(content.species[m.species].name, cx - bw / 6, top + U.ground + 10, bw / 3, "center")
    lg.setColor(0.7, 0.8, 0.9)
    lg.printf(T("lv", m.level), cx - bw / 6, top + U.ground + 24, bw / 3, "center")
  end
  lg.setColor(1, 1, 1)
  lg.printf(pack.text, x + 10, top + U.words, bw - 20, "center")
end

return P
