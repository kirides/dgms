-- The forms of a Digimon in the DigiLab of Digimon Story: Lost Evolution: one step back, itself, one step on. What the
-- chosen one asks stands on the upper screen, and before it changes what would become of its values (0x020F3B34).
-- Numbers: `forms` of data/games/lostevo/digilab.lua, the rules: src/evolve.lua.
local Scenes = require("src.core.scenes")
local App = require("src.app")
local G = require("src.gfx")
local St = require("src.state")
local Evolve = require("src.evolve")
local Two = require("src.ui.twoscreens")
local Page = require("src.ui.page")
local Menu = require("src.ui.pagemenu")
local Signs = require("src.ui.digimonsigns")
local Compare = require("src.ui.compare")
local Typed = require("src.typed")

local S = Page.kind()
local MOST = 3 -- forms below each other
-- Steps from a button to the dark: "yes", the page of a species, only the upper screen for the question and after it
local BEGINS, LOOKS, ASKS, ANSWERS = 28, 17, 17, 27
local OPENS = 3 -- from a button until the menu is there
local STAYS = 3 -- the upper screen is dark so long
local MENU = 18 -- until the menu is gone
local GONE = 28 -- from "no" until the question is gone

function S.new(m, list)
  local self = Page.begin(S, { m = m, list = list, column = 2, row = 1 })
  local state, content = App.state, App.content
  self.columns = {
    Evolve.earlier(state, content, m),
    { { id = m.id, now = true } },
    Evolve.options(state, content, m),
  }
  for _, i in ipairs({ 1, 3 }) do
    for _, form in ipairs(self.columns[i]) do
      form.lines, form.ok = Evolve.lines(state, content, m, form.id)
    end
  end
  self.labelX, self.labelY = self:labelAt()
  return self
end

function S:labelAt()
  local o = self.look.forms
  return o.x[self.column] + o.label.dx, o.y[self.row] + o.label.dy
end

function S:resume()
  if self.over then
    Page.enter(self)
    return Scenes.pop()
  end
  self:enter()
  self:light(nil, 16, 14)
end

function S:chosen() return self.columns[self.column][self.row] end

function S:go(column, row)
  local forms = self.columns[column]
  if not forms or #forms == 0 then return end
  local n = math.min(MOST, #forms)
  row = (row - 1) % n + 1
  if column == self.column and row == self.row then return end
  self.column, self.row, self.since = column, row, 0
  self:sound("move")
end

function S:move()
  local x, y = self:labelAt()
  local by = self.since == 0 and 0.75 or 0.5
  self.since = (self.since or 1) + 1
  self.labelX, self.labelY = self.labelX + (x - self.labelX) * by, self.labelY + (y - self.labelY) * by
  if self.menu then self.menu:move() end
end

function S:ask()
  local form = self:chosen()
  if form.now or form.unknown then return end
  self:opens(OPENS, function() self:open(form) end)
end

function S:open(form)
  local o = self.look.forms.menu
  self.menu = Menu.new(self, App.content.species[form.id].name, {
    {
      text = Page.text("lab", o.look),
      act = function()
        self:darken(LOOKS, function()
          self.menu = nil
          Scenes.push(require("src.scenes.speciespages").new(form.id, true))
        end)
      end,
    },
    {
      text = Page.text("lab", form.back and o.down or o.up),
      grey = not form.ok,
      act = function()
        self:after(ASKS, function() self.menu = nil end)
        self:swap(function() self:compare(form) end, function()
          self:sound("box")
          self.question.open = true
        end, ASKS, STAYS)
      end,
    },
    { text = Page.text("lab", o.close) },
  }, function() self.menu = nil end)
  self.menu.shuts = MENU
end

-- What would become of its values: { { now, then }, ... } in the order of VALUES
function S:compare(form)
  local content, m, o = App.content, self.m, self.look.forms
  local rows = Compare.rows(m, Evolve.preview(content, m, form.id, form.back))
  local names = { content.species[m.id].name, content.species[form.id].name }
  self.question =
    { form = form, names = names, ids = { m.id, form.id }, rows = rows, at = 2, words = form.back and o.down or o.up }
end

-- Back to the forms: the question goes, then the upper screen changes
function S:unask()
  self:after(GONE, function() self.question.open = false end)
  self:swap(function() self.question = nil end, nil, ANSWERS, STAYS)
end

function S:answer()
  local q = self.question
  self:sound("yes")
  if q.at == 2 then return self:unask() end
  if q.words.gear and self.m.equip and next(self.m.equip) then -- it will be taken off (0x020F46BC)
    return self:opens(GONE, function()
      self:sound("box")
      q.words, q.at = q.words.gear, 2
    end)
  end
  self:after(BEGINS, function() q.open = false end)
  self:darken(BEGINS, function()
    local from, name = self.m.id, self.m.nick or Typed.unnamed(App.content, self.m)
    local kept = Typed.kept(App.content, self.m)
    self.over, self.list.anew = true, true
    if q.form.back then
      Evolve.back(App.state, App.content, self.m, q.form.id)
    else
      Evolve.turn(App.state, App.content, self.m, q.form.id)
    end
    St.rename(App.content, self.m, name, kept) -- it keeps the name it had
    Scenes.push(require("src.scenes.newform").new(self.m, from, q.form.back, function() self:upper() end))
  end)
end

function S:pick(i)
  if i == self.question.at then return end
  self.question.at = i
  self:after(2, function() self:sound("move") end)
end

function S:leave()
  self:sound("no")
  self:darken(2, function() Scenes.pop() end)
end

local STEP = { left = { -1, 0 }, right = { 1, 0 }, up = { 0, -1 }, down = { 0, 1 } }
function S:act(a)
  local d, q = STEP[a], self.question
  if self.menu then
    self.menu:act(a)
  elseif q then
    if a == "primary" then return self:answer() end
    if d and d[2] ~= 0 then return self:pick(d[2] < 0 and 1 or 2) end
    if a == "secondary" then
      self:sound("no")
      self:unask()
    end
  elseif d then
    self:go(self.column + d[1], d[2] ~= 0 and self.row + d[2] or 1)
  elseif a == "primary" then
    self:ask()
  elseif a == "secondary" then
    self:leave()
  end
end

function S:touch(x, y)
  local look, o = self.look, self.look.forms
  if self.menu then return self.menu:touch(x, y) end
  if self.question then
    local i = self:answerAt(y)
    if i and i == self.question.at then return self:answer() end
    return i and self:pick(i)
  end
  if Page.on(look.back, x, y) then return self:leave() end
  for c, forms in ipairs(self.columns) do
    for r = 1, math.min(MOST, #forms) do
      if math.abs(x - o.x[c]) < 32 and y >= o.y[r] - 24 and y < o.y[r] + 20 then
        if c == self.column and r == self.row then return self:ask() end
        return self:go(c, r)
      end
    end
  end
end

-- Drawing -------------------------------------------------------------------------------------------------------------

function S:asked(form)
  local o, inks = self.look.forms, Page.inks
  Signs.name(App.content.species[form.id].name, o.name.x, o.name.y, 64)
  Signs.signs(form.id, o.icons.x, o.icons.y)
  Signs.level(App.content.species[form.id].base.level or 1, o.level.x, o.level.y, true)
  local i, text = 0, App.content.gallery.text(form.id)
  for line in (text .. "\n"):gmatch("(.-)\n") do
    i = i + 1
    local ink = form.lines[i] and inks.plain or inks.grey
    Two.text(0, line, { x = o.asks.x, y = o.asks.first + 16 * (i - 1), w = 224, ink = ink })
  end
  Two.sprite(App.content.species[form.id].walker, 5, self.t, o.stands.x, o.stands.y)
  Two.sprite(o.verdict.sprite, form.ok and 1 or 0, self.t, o.verdict.x, o.verdict.y)
end

function S:compared()
  local o, q = self.look.forms, self.question
  local c, ids = o.compare, q.ids
  for i, name in ipairs(q.names) do
    local dx = (i - 1) * c.new
    Signs.name(name, o.name.x + dx, o.name.y, 64)
    Signs.signs(ids[i], c.icons.x + dx, c.icons.y, true)
  end
  Two.sprite(c.arrow.sprite, 0, self.t, c.arrow.name[1], c.arrow.name[2])
  Compare.draw(q.rows, self.t)
end

function S:upper()
  local o, form = self.look.forms, self:chosen()
  Two.sheet(self.look.ground)
  Two.sheet(o.box.sheet, 0, o.box.y, o.box.part)
  if self.question then
    self:compared()
  else
    local asks = o.asks
    Two.text(asks.font, Page.text("lab", asks.title), { x = asks.x, y = asks.y, w = 224, ink = Page.inks.head })
    if not form.now and not form.unknown then self:asked(form) end
  end
  Two.sprite(self.look.own.title, 0, self.t, 0, 0)
end

function S:each(f)
  for c, forms in ipairs(self.columns) do
    for r = 1, math.min(MOST, #forms) do
      f(forms[r], c, r)
    end
  end
end

function S:lower()
  local look, o = self.look, self.look.forms
  Two.sheet(look.ground)
  self:each(function(form, c, r)
    local g = o.ground
    local how = form.now and g.now or form.unknown and g.unknown or g.known
    Two.sprite(g.sprite, how, self.t, o.x[c] + g.dx, o.y[r] + g.dy)
  end)
  self:each(function(form, c, r)
    local l = o.lines[c]
    if not l then return end
    local below = r > 1
    local how = (below and l.more or l.first)[form.unknown and 2 or 1]
    local y = below and o.y[r - 1] - o.y[1] + l.y + 8 or l.y
    Two.sprite(o.lines.sprite, how, self.t, l.x + (below and l.dx or 0), y)
  end)
  for i, x in ipairs(o.signs.x) do
    Two.sprite(o.signs.sprite, i - 1, 0, x, 0)
  end
  self:each(function(form, c, r)
    local walker = App.content.species[form.id].walker
    local function draw() Two.sprite(walker, c == self.column and r == self.row and 0 or 5, self.t, o.x[c], o.y[r]) end
    if form.unknown then
      G.filled(o.shape, draw)
    else
      draw()
    end
  end)
  local form, l = self:chosen(), o.label
  local x, y = math.floor(self.labelX + 0.5), math.floor(self.labelY + 0.5)
  Two.sprite(l.sprite, 0, self.t, x, y)
  Signs.name(
    form.unknown and Page.text("lab", 35) or App.content.species[form.id].name,
    x + l.text[self.column],
    y,
    80
  )
  local q = self.question
  if q and not q.open then return end
  if q then
    local own = { Page.text("lab", q.words.yes), Page.text("lab", q.words.no) }
    return self:box(Page.text("lab", q.words.text), look.question.answers, q.at, own)
  end
  if self.menu then return self.menu:draw() end
  self:put(look.look.back)
end

return S
