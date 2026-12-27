-- What a species is like at the level it begins with, on the pages of a Digimon in Digimon Story: Lost Evolution: a menu
-- and behind it its strength, its skills and its traits. Reached from the DigiLab, where nobody is there whose
-- equipment or way one could see. Numbers: `stats` of data/games/lostevo/digilab.lua.
local Scenes = require("src.core.scenes")
local App = require("src.app")
local St = require("src.state")
local Two = require("src.ui.twoscreens")
local Page = require("src.ui.page")
local List = require("src.ui.pagelist")
local Signs = require("src.ui.digimonsigns")

local S = Page.kind()
local NOTHING = "--" -- for what only a Digimon has

-- far: it is reached from the forms, not from the gallery
function S.new(id, far)
  local self = Page.begin(S, { id = id, far = far, at = 1, row = 1, since = 0 })
  local content = App.content
  local base = content.species[id].base
  self.stats = St.baseStats(content, { id = id, level = base.level })
  self.skills = {}
  for i, s in ipairs(base.skills or {}) do
    self.skills[i] = content.skills[s.id]
  end
  self.traits = {}
  for i, t in ipairs(base.traits or {}) do
    self.traits[i] = content.traits[t]
  end
  local o = self.look.stats
  return self:hold(far and o.holds.far or o.holds.menu, o.turns)
end

function S:move() self.since = self.since + 1 end

-- The rows of a page that can be chosen: { text or skill, y }
function S:rows()
  local o, out, content = self.look.stats, {}, App.content
  if self.page == "skills" then
    for i, s in ipairs(self.skills) do
      if i <= o.skills.rows.count then out[i] = { skill = s, y = o.skills.rows.y + o.skills.rows.h * (i - 1) } end
    end
  elseif self.page == "traits" then
    local base = content.species[self.id].base
    for i, t in ipairs(self.traits) do
      out[#out + 1] = { of = t, y = o.traits.rows[i][2] }
    end
    local support, ability = content.traits[base.support], content.abilities[base.ability]
    if support then out[#out + 1] = { of = support, y = o.traits.support[2] } end
    if base.ability > 0 and ability then out[#out + 1] = { of = ability, y = o.traits.skill[2] } end
  end
  return out
end

-- Another page, or the menu: gets dark and light again
function S:turn(page, steps)
  local fade = self.look.stats.turns
  self.pushed = page ~= nil
  self.since = 0
  self:darken(steps, function()
    self.page, self.row, self.pushed = page, 1, nil
    self:light(fade, self.look.stats.holds[page or "back"])
  end, fade)
end

function S:open()
  local b, o = self.look.stats.menu.buttons[self.at], self.look.stats
  if not b.opens then return self:sound("refused") end
  self:sound("yes")
  self:turn(b.opens, o.begins)
end

function S:leave()
  self:sound("no")
  if self.page then return self:turn(nil, 2) end
  if self.far then
    return self:darken(0, function() Scenes.pop() end)
  end
  self:darken(1, function() Scenes.pop() end, self.look.stats.turns)
end

function S:step(by)
  local what = self.page and "row" or "at"
  local n = self.page and #self:rows() or #self.look.stats.menu.buttons
  local to = math.max(1, math.min(n, self[what] + by))
  if to == self[what] or n == 0 then return end
  self[what], self.since = to, 0
  if not self.page then return self:sound("move") end
  self:after(2, function() self:sound("move") end)
end

function S:act(a)
  if a == "up" or a == "down" then
    self:step(a == "up" and -1 or 1)
  elseif a == "primary" and not self.page then
    self:open()
  elseif a == "secondary" then
    self:leave()
  end
end

function S:touch(x, y)
  if Page.on(self.look.look.back, x, y) then return self:leave() end
  local b = self.look.stats.menu.button
  if not self.page then
    local i = math.floor((y - b.y) / b.h) + 1
    if i < 1 or i > #self.look.stats.menu.buttons or x < b.x or x >= b.x + b.w then return end
    if i == self.at then return self:open() end
    return self:step(i - self.at)
  end
  for i, r in ipairs(self:rows()) do
    if y >= r.y and y < r.y + 16 then self:step(i - self.row) end
  end
end

-- Drawing -------------------------------------------------------------------------------------------------------------

local function put(o) Two.sheet(o.sheet, o.x, o.y, o.part) end
local function word(i, x, y, ink) Two.text(0, Page.text("view", i), { x = x, y = y, ink = ink }) end

local KEYS = { [16] = "atk", [17] = "def", [18] = "spd" } -- the values by the text beside them
function S:value(text)
  local base = App.content.species[self.id].base
  if text == 27 then return base.level end
  return KEYS[text] and self.stats[KEYS[text]] or NOTHING
end

function S:values(o)
  for i, text in ipairs(o) do
    local y = o.y + 16 * (i - 1)
    word(text, o.x, y, Page.inks.answer)
    Page.cells(self:value(text), o.right, y, Page.inks.plain)
  end
end

-- HP and MP, both full
function S:bars(o)
  Two.sprite(self.look.stats.bars, o.anim, 0, o.x, o.y)
  for i, k in ipairs({ "hp", "sp" }) do
    Signs.fill(i, 1, 1, o.fill[i], o.fill.y)
    Signs.small(self.stats[k], self.stats[k], o.numbers[i], o.numbers.y)
  end
end

-- The line over a list, two rows at most
function S:line(o)
  Two.sheet(o.sheet, 0, 0, o.part)
  Two.text(0, Page.text("view", o.text), { x = o.x, y = o.y, w = 240, ink = Page.inks.plain })
end

local upper, lower = {}, {}

function upper.menu(self, o)
  local sp = App.content.species[self.id]
  Signs.stand(self.id, self.t, o.stands.x, o.stands.y) -- a wide one is behind the box
  put(o.box)
  Signs.name(sp.name, o.name.x, o.name.y, 64)
  self:bars(o.bars)
  Signs.signs(self.id, o.signs.x, o.signs.y, true)
  Signs.level(sp.base.level, o.level.x, o.level.y)
  self:values(o.labels)
end

function lower.menu(self, o)
  self:line(o.line)
  local b, w = o.button, o.words
  put(b)
  for i, button in ipairs(o.buttons) do
    local dy = b.h * (i - 1)
    local place = { x = w.x, y = w.y + dy, w = w.w, align = "center" }
    place.ink = Page.inks.plain
    Two.text(0, Page.text("view", button.text), place)
  end
  Two.sprite(o.frame.sprite, self.pushed and 1 or 0, self.since, o.frame.x, o.frame.y + b.h * (self.at - 1))
end

function upper.strength(self, o)
  local content, inks = App.content, Page.inks
  local sp, game = content.species[self.id], content.game
  put(o.upper)
  Signs.name(sp.name, o.name.x, o.name.y, 88)
  self:bars(o.bars)
  self:values(o.labels)
  local k, signs = o.kinds, self.look.signs
  local kinds = {
    { signs.stage + sp.base.stage, game.stages[sp.base.stage] },
    { sp.race, game.races[sp.race] },
    { self.look.gallery.families[sp.base.type], game.families[sp.base.type] },
  }
  for i, text in ipairs(k) do
    local y = k.y + k.h * (i - 1)
    word(text, k.x, y, inks.plain)
    Two.sprite(signs.badges, kinds[i][1], 0, k.x, k.sign + k.h * (i - 1))
    local x = k.words - (i == #k and Signs.bare(sp.base.type) or 0)
    Two.text(0, kinds[i][2] or "", { x = x, y = y + 16, w = 80, ink = inks.plain })
  end
end

function lower.strength(self, o)
  local content, inks = App.content, Page.inks
  local sp, r = content.species[self.id], o.rows
  put(o.lower)
  for i, text in ipairs(r) do
    word(text, r.x, r.y + 16 * (i - 1), inks.answer)
  end
  local function value(text, dx, row)
    Two.text(0, Page.wide(text), { x = r.values + dx, y = r.y + 16 * row, ink = inks.plain })
  end
  value("---/---", 0, 0)
  value(NOTHING, 8, 1)
  value(#self.traits, 8, 2)
  value("------", 4, 5)
  Two.text(0, content.game.statTypes[sp.base.statType] or "", { x = r.values, y = r.y + 96, w = 56, ink = inks.plain })
  Signs.elements(self.id, o.elements)
  local e = o.right
  local ability = content.abilities[sp.base.ability]
  word(e.skill, e.x, e.y, inks.plain)
  if sp.base.ability > 0 and ability then
    Two.text(0, ability.name, { x = e.x, y = e.y + 16, w = 96, ink = inks.plain })
  end
  for i, text in ipairs({ e.exp, e.next }) do
    local y = e.y + 40 * i
    word(text, e.x, y, inks.plain)
    Two.text(0, Page.wide("------"), { x = e.x, y = y + 16, ink = inks.plain })
    word(e.unit, e.x + 52, y + 16, inks.plain)
  end
end

-- How strong a skill is: what its first effect says
local function power(s)
  local e = s.effects and s.effects[1]
  return e and e.value or 0
end

function S:range(s, x, y)
  local r = self.look.stats.range
  Two.sprite(r.sprite, 0, 0, x, y)
  for i = 0, 4 do
    if math.floor((s.targets or 0) / 2 ^ i) % 2 == 1 then
      local cx, cy, a, b = x + r.x + r.step * i, y + r.y, r.rim, r.inside
      love.graphics.setColor(a[1] / 255, a[2] / 255, a[3] / 255)
      love.graphics.rectangle("fill", cx, cy, 5, 7)
      love.graphics.setColor(b[1] / 255, b[2] / 255, b[3] / 255)
      love.graphics.rectangle("fill", cx + 1, cy + 1, 3, 5)
    end
  end
end

local function sign(element) return App.content.game.classic.elements[element] end

function S:heading(o)
  put(o.upper)
  local h = o.head
  Two.text(0, Page.text("view", h.text), { x = h.x, y = h.y, w = h.w, align = "center", ink = Page.inks.title })
end

function upper.skills(self, o)
  local inks, chosen = Page.inks, self:rows()[self.row]
  self:heading(o)
  for _, l in ipairs(o.labels) do
    word(l[1], l[2], l[3], inks.title)
  end
  if not chosen then return end
  local s = chosen.skill
  Two.text(0, s.name, { x = o.name.x, y = o.name.y, w = 200, ink = inks.plain })
  Page.cells(power(s), o.power.x, o.power.y, inks.plain)
  local kinds = App.content.game.skillKinds
  Two.text(0, kinds[s.kind] or "", { x = o.kind.x, y = o.kind.y, w = 48, ink = inks.plain })
  Page.cells(s.sp, o.cost.x, o.cost.y, inks.plain)
  Page.cells(s.level, o.level.x, o.level.y, inks.plain)
  Two.text(0, s.text, { x = o.about.x, y = o.about.y, w = 200, ink = inks.plain })
  if sign(s.element) then Two.sprite(sign(s.element), 0, 0, o.element.x, o.element.y) end
  self:range(s, o.range.x, o.range.y)
end

-- The chosen row gets brighter and darker
function S:glow(r, y)
  local v = List.glow(self.since)
  Page.fill(r.x, y, r.w, 16, v, v, 31)
end

function lower.skills(self, o)
  local inks, r = Page.inks, o.rows
  self:line(o.line)
  put(o.lower)
  for _, h in ipairs(o.heads) do
    word(h[1], h[2], h[3], inks.plain)
  end
  for i, row in ipairs(self:rows()) do
    local s = row.skill
    if i == self.row then self:glow(r, row.y) end
    Two.text(0, s.name, { x = r.name, y = row.y, w = 96, ink = inks.plain })
    Page.cells(power(s), r.power, row.y, inks.plain)
    Page.cells(s.sp, r.cost, row.y, inks.plain)
    if sign(s.element) then Two.sprite(sign(s.element), 0, 0, r.element, row.y + 16) end
    self:range(s, r.range, row.y)
  end
end

function upper.traits(self, o)
  self:heading(o)
  local chosen = self:rows()[self.row]
  if not chosen then return end
  Two.text(0, chosen.of.name, { x = o.name.x, y = o.name.y, w = 208, ink = Page.inks.plain })
  Two.text(0, chosen.of.text or "", { x = o.about.x, y = o.about.y, w = 208, ink = Page.inks.plain })
end

function lower.traits(self, o)
  local inks, r = Page.inks, o.rows
  self:line(o.line)
  put(o.lower)
  local rows = self:rows()
  if rows[self.row] then self:glow(r, rows[self.row].y) end
  for i = 1, math.max(2, #self.traits) do -- the first two always have their label
    word(r[i][1], r.x, r[i][2], inks.title)
  end
  for _, l in ipairs({ o.support, o.skill }) do
    word(l[1], r.x, l[2], inks.title)
  end
  for _, row in ipairs(rows) do
    Two.text(0, row.of.name, { x = r.names, y = row.y, w = 112, ink = inks.plain })
  end
end

function S:upper()
  local page = self.page or "menu"
  Two.waves(self.t)
  upper[page](self, self.look.stats[page])
  Two.sprite(self.look.stats.title, 0, self.t, 0, 0)
  local walks = self.look.stats[page].walks
  if walks then Two.sprite(App.content.species[self.id].walker, 5, self.t, walks.x, walks.y) end
end

function S:lower()
  local page = self.page or "menu"
  Two.waves(self.t)
  lower[page](self, self.look.stats[page])
  self:put(self.look.look.back)
end

return S
