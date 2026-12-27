-- The way of a Digimon through its forms on the page "Digivolution" of the menu, after the original: one walks along
-- the platforms, sees the conditions of the chosen form next to one's own Digimon, and a menu on it digivolves or
-- degenerates. The rules: src/evolve.lua; the change itself is shown by src/scenes/evolve.lua.
local T = require("src.lang").text
local Input = require("src.core.input")
local G = require("src.gfx")
local App = require("src.app")
local Scenes = require("src.core.scenes")
local Skin = require("src.ui.skin")
local Layout = require("src.ui.layout")
local Evolve = require("src.evolve")
local Page = require("src.ui.digimonpage")
local conditionText = require("src.ui.conditions")
local C = Skin.colours

local R = {}
R.__index = R
local ITEMS = { "route.view", "route.digivolve", "route.degenerate", "route.quit" }

-- on: one is walking along it, else it is only shown. columns: of Evolve.columns; at: the column one is in; trail: the
-- forms chosen; menu: the chosen line of the open menu; sure: asked once already; view: the species one looks at
function R.new(m)
  local self = setmetatable({ m = m, on = false }, R)
  self:refresh()
  return self
end

function R:refresh()
  self.trail, self.at = {}, 0
  self.species, self.menu, self.sure, self.view = self.m.id, nil, nil, nil
  self:layout()
  self.at = #self.columns -- the present form is the last one
  for i, c in ipairs(self.columns) do
    if c.forms[c.at].now then self.at = i end
  end
  self:layout()
  local c = self.columns[self.at + 1]
  if c and c.forms[c.at].ok then self:go(self.at + 1) end -- the first it can become now
end

function R:layout() self.columns = Evolve.columns(App.state, App.content, self.m, self.trail, self.at) end

-- To a form of a column; what was chosen behind it stays when it is the same form.
function R:go(at, row)
  local c = self.columns[at]
  local s = c and c.forms[row or c.at]
  if not s then return end
  for i = 1, at - 1 do
    self.trail[i] = self.columns[i].forms[self.columns[i].at].id
  end
  if c.forms[c.at] ~= s then
    for i = at + 1, #self.columns do
      self.trail[i] = nil
    end
  end
  self.trail[at], self.at, self.note = s.id, at, nil
  self:layout()
end

function R:open()
  self:refresh()
  self.on, self.note = true, nil
end

local function nameOf(s) return s.unknown and Page.UNKNOWN or App.content.species[s.id].name end

function R:stop()
  local c = self.columns[self.at]
  return c.forms[c.at]
end

-- Can line i of the menu be used on the chosen form?
function R:can(i)
  local s = self:stop()
  if i == 1 then
    return not s.unknown
  elseif i == 2 then
    return s.up and s.ok or false
  elseif i == 3 then
    return s.back and s.ok or false
  end
  return true
end

function R:ask()
  self.menu, self.sure, self.note = self:can(2) and 2 or self:can(3) and 3 or 1, nil, nil
end

-- Why it can't go back to an earlier form at all
local function locked()
  local game = App.content.game
  if game.evolve.oneStep then return T("route.onestep") end
  local name = game.evolve.downItem and game.items[game.evolve.downItem]
  return name and T("route.item", name) or T("route.locked")
end

function R:why(i)
  local s = self:stop()
  if s.now then return T("route.already") end
  if s.unknown then return T("route.hidden") end
  if s.side then return i == 2 and T("route.side", App.content.species[s.from].name) or T("route.never") end
  if i == 2 and s.back then return T("route.earlier") end
  if i == 3 and s.up then return T("route.later") end
  return s.locked and locked() or T("route.unmet")
end

function R:confirm()
  local i, s = self.menu, self:stop()
  if i == 4 then
    self.menu = nil
  elseif i == 1 then
    self.menu, self.view = nil, s.id
  elseif not self:can(i) then
    self.note = self:why(i)
  elseif not self.sure then
    self.sure, self.note = true, nil
  else
    self.menu, self.sure = nil, nil
    Scenes.push(require("src.scenes.evolve").new(self.m, false, { id = s.id, back = s.back }))
  end
end

function R:back()
  self.note = nil
  if self.view then
    self.view = nil
  elseif self.sure then
    self.sure = nil
  elseif self.menu then
    self.menu = nil
  else
    self.on = false
  end
end

-- Returns true when the action was meant for this page.
function R:pressed(a, isRepeat)
  if not self.on then return false end
  if a == "tab_prev" or a == "tab_next" then
    self.on, self.menu, self.view = false, nil, nil
    return false
  end
  if a == "secondary" or a == "menu" then
    self:back()
  elseif self.view then
    if a == "primary" and not isRepeat then self.view = nil end
  elseif self.menu then
    if a == "up" or a == "down" then
      self.menu, self.sure, self.note = (self.menu - 1 + (a == "up" and -1 or 1)) % #ITEMS + 1, nil, nil
    elseif a == "primary" and not isRepeat then
      self:confirm()
    end
  elseif a == "left" or a == "right" then
    self:go(self.at + (a == "left" and -1 or 1))
  elseif a == "up" or a == "down" then
    self:go(self.at, self.columns[self.at].at + (a == "up" and -1 or 1))
  elseif a == "primary" and not isRepeat then
    self:ask()
  end
  return true
end

local on = Layout.holds
function R:pointer(x, y)
  if self.view then
    self.view = nil
    return true
  end
  if self.menu then
    for i, r in ipairs(self.menuRects or {}) do
      if on(r, x, y) then
        if self.menu ~= i then
          self.menu, self.sure = i, nil
        end
        self.note = nil
        self:confirm()
        return true
      end
    end
    self.menu, self.sure, self.note = nil, nil, nil
    return true
  end
  for _, r in ipairs(self.rects or {}) do
    if on(r, x, y) then
      if self.on and r.chosen then
        self:ask()
      else
        self.on = true
        self:go(r.column, r.row)
      end -- the second click asks
      return true
    end
  end
  return false
end

function R:hint()
  local name = nameOf(self:stop())
  if self.view then return T("route.about", name) .. "\n" .. Skin.keys("secondary", "back") end
  if self.sure then
    local gear = not App.content.game.evolve.keepsGear and self.m.equip and next(self.m.equip)
    return T(
      (self.menu == 2 and "route.updo" or "route.downdo") .. (gear and "gear" or ""),
      name,
      App.content.species[self:stop().id].base.level or 1
    ) .. "\n" .. Skin.keys("primary", "yes", "secondary", "no")
  end
  if self.menu then return name .. "\n" .. Skin.keys("primary", "choose", "secondary", "back") end
  if self.on then return T("route.choose") .. "\n" .. Skin.keys("primary", "digivolve", "secondary", "back") end
  return Skin.keys("primary", "form") .. (Input.touchMode and "" or "\n" .. T("menu.hint.more"))
end

local function star(x, y, r, met)
  local p = {}
  for i = 0, 9 do
    local a, d = math.pi * (i / 5 - 0.5), i % 2 == 0 and r or r * 0.45
    p[#p + 1], p[#p + 2] = x + math.cos(a) * d, y + math.sin(a) * d
  end
  love.graphics.setColor(met and { 1, 0.85, 0.25 } or { 0.55, 0.62, 0.8 })
  for _, t in ipairs(love.math.triangulate(p)) do
    love.graphics.polygon("fill", t)
  end
end

-- The chosen form: its name and what it takes, a golden star for what is met
function R:drawCard(x, y, w, h)
  local s, content, small = self:stop(), App.content, App.fonts.small
  Skin.card(Skin.colours.cards.route and "route" or "blue", x, y, w, h, nameOf(s))
  local known = s.now or not s.unknown and (s.back or s.open or Evolve.known(App.state, s.id))
  local pw = w > 190 and 64 or 0
  if pw > 0 then
    if known then
      G.digimon(content, s.id, x + w - 38, y + h - 12, 60)
    else
      G.shape(content, s.id, x + w - 38, y + h - 12, 60, Skin.colours.shape)
    end
  end
  local yy, tw = y + 24, w - 30 - pw
  Skin.label(
    s.now and T("route.current")
      or s.back and T("route.before")
      or s.side and T("route.from", content.species[s.from].name)
      or T("route.conditions"),
    x + 8,
    yy
  )
  yy = yy + 16
  local function line(text, met)
    local lines = select(2, small:getWrap(text, tw))
    if yy + #lines * 13 > y + h - 2 then return end
    if met ~= nil then star(x + 13, yy + 6.5, 5, met) end
    for _, l in ipairs(lines) do
      G.text(l, x + 22, yy, met == false and { 0.86, 0.9, 1 } or nil, small)
      yy = yy + 13
    end
  end
  if s.unknown then return line(T("route.hidden")) end
  for _, n in ipairs(s.needs or {}) do
    local text = conditionText(n)
    if n.have and not n.ok then text = T("route.now", text, n.have) end
    line(text, n.ok)
  end
  if s.now then
    line(T("route.level", self.m.level, self.m.aptitude or 99))
  elseif s.locked then
    line(locked())
  elseif s.back then
    line(T("route.weaker", s.aptitude))
  end
end

-- x, y, w, h: the place inside the lower card
function R:draw(x, y, w, h) self.rects = Page.route(self.columns, x, y, w, h, self.on and self.at, 3) end

function R:drawMenu(x, w, bottom)
  self.menuRects = nil
  if not self.menu then return end
  local at
  for _, r in ipairs(self.rects) do
    if r.chosen then at = r end
  end
  if not at then return end
  local row = Input.touchMode and 28 or 18
  local mw, mh = Input.touchMode and 124 or 104, #ITEMS * row + 10
  local mx = at[1] + at[3] + 2
  if mx + mw > x + w then mx = at[1] - mw - 2 end
  local my = math.min(at[2] - 4, bottom - mh)
  Skin.popup(mx, my, mw, mh)
  self.menuRects = Layout.column(#ITEMS, mx + 5, my + 5, mw - 10, row, 0)
  for i, label in ipairs(ITEMS) do
    label = T(label)
    local r = self.menuRects[i]
    if i == self.menu then Skin.chosen(r[1], r[2], r[3], r[4], not self:can(i)) end
    G.text(
      i == self.menu and self.sure and T("really") or label,
      r[1] + 6,
      Layout.middle(r[2], row, App.fonts.small),
      not self:can(i) and C.dim or i == self.menu and self.sure and C.note or nil,
      App.fonts.small
    )
  end
end

return R
