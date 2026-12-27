-- The forms of a Digimon in the DigiLab of Digimon Story: Lost Evolution: one step back, itself, one step on. What the
-- chosen one asks stands on the upper screen, and before it changes what would become of its values (0x020F3B34).
-- Numbers: `forms` of data/games/lostevo/digilab.lua, the rules: src/evolve.lua.
local Scenes = require("src.core.scenes")
local App = require("src.app")
local G = require("src.gfx")
local Sound = require("src.sound")
local Evolve = require("src.evolve")
local St = require("src.state")
local Two = require("src.ui.twoscreens")
local Page = require("src.ui.page")
local Menu = require("src.ui.pagemenu")
local Signs = require("src.ui.digimonsigns")

local S = Page.kind()
local MOST, STEPS = 3, 16 -- forms below each other; steps in which the upper screen gets dark
local BEGINS = 28 -- steps from "yes" to the dark
local VALUES =
  { { 41, "hp" }, { 42, "sp" }, { 16, "atk" }, { 17, "def" }, { 18, "spd" }, { 19, "degree" }, { 20, "aptitude" } }

function S.new(m)
  local self = Page.begin(S, { m = m, column = 2, row = 1, veil = 0, veilTo = 0 })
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
  self:light()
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

-- The upper screen gets dark, f(), and light again
function S:turn(f)
  self.busy, self.veilTo = true, 1
  self:after(STEPS, function()
    f()
    self.veilTo = 0
  end)
  self:after(2 * STEPS, function() self.busy = false end)
end

function S:move()
  local x, y = self:labelAt()
  local by = self.since == 0 and 0.75 or 0.5
  self.since = (self.since or 1) + 1
  self.labelX, self.labelY = self.labelX + (x - self.labelX) * by, self.labelY + (y - self.labelY) * by
  self.veil = self.veilTo > self.veil and math.min(1, self.veil + 1 / STEPS)
    or math.max(self.veilTo, self.veil - 1 / STEPS)
  if self.menu then self.menu:move() end
end

function S:ask()
  local form, o = self:chosen(), self.look.forms.menu
  if form.now or form.unknown then return end
  self:sound("yes")
  self.menu = Menu.new(self, App.content.species[form.id].name, {
    {
      text = Page.text("lab", o.look),
      act = function()
        self:darken(0, function()
          self.menu = nil
          Scenes.push(require("src.scenes.speciespages").new(form.id))
        end)
      end,
    },
    {
      text = Page.text("lab", form.back and o.down or o.up),
      grey = not form.ok,
      act = function()
        self.menu = nil
        self:turn(function() self:compare(form) end)
      end,
    },
    { text = Page.text("lab", o.close) },
  }, function() self.menu = nil end)
end

-- What would become of its values: { { now, then }, ... } in the order of VALUES
function S:compare(form)
  local content, m, o = App.content, self.m, self.look.forms
  local old, new, rows = St.baseStats(content, m), Evolve.preview(content, m, form.id, form.back), {}
  for i, v in ipairs(VALUES) do
    rows[i] = { old[v[2]] or m[v[2]] or 0, new[v[2]] }
  end
  local names = { m.name, content.species[form.id].name }
  self.question =
    { form = form, names = names, ids = { m.id, form.id }, rows = rows, at = 2, words = form.back and o.down or o.up }
end

function S:answer()
  local q = self.question
  self:sound("yes")
  if q.at == 2 then
    return self:turn(function() self.question = nil end)
  end
  self:darken(BEGINS, function()
    local from = self.m.id
    self.over = true
    if q.form.back then
      Evolve.back(App.state, App.content, self.m, q.form.id)
    else
      Evolve.turn(App.state, App.content, self.m, q.form.id)
    end
    Scenes.push(require("src.scenes.newform").new(self.m, from, q.form.back, function() self:upper() end))
  end)
end

function S:pick(i)
  self.question.at = i
  self:sound("move")
end

function S:leave()
  self:sound("no")
  self:darken(0, function() Scenes.pop() end)
end

local STEP = { left = { -1, 0 }, right = { 1, 0 }, up = { 0, -1 }, down = { 0, 1 } }
function S:act(a)
  local d, q = STEP[a], self.question
  if self.menu then
    self.menu:act(a)
  elseif q then
    if a == "primary" then return self:answer() end
    if d and d[2] ~= 0 then return self:pick(3 - q.at) end
    if a == "secondary" then
      self:sound("no")
      self:turn(function() self.question = nil end)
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
    for i, a in ipairs(look.question.answers) do
      if y >= a.y and y < a.y + 32 then
        if i == self.question.at then return self:answer() end
        return self:pick(i)
      end
    end
    return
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
  Signs.level(App.content.species[form.id].base.level or 1, o.level.x, o.level.y)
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
  local o, q, inks = self.look.forms, self.question, Page.inks
  local c, ids = o.compare, q.ids
  for i, name in ipairs(q.names) do
    local dx = (i - 1) * c.new
    Signs.name(name, o.name.x + dx, o.name.y, 64)
    Signs.signs(ids[i], c.icons.x + dx, c.icons.y, true)
  end
  Two.sprite(c.arrow.sprite, 0, self.t, c.arrow.name[1], c.arrow.name[2])
  for i, v in ipairs(VALUES) do
    local y, old, new = c.y + 16 * (i - 1), q.rows[i][1], q.rows[i][2]
    Two.text(0, Page.text("view", v[1]), { x = c.label, y = y, w = 56, ink = inks.value })
    Two.sprite(c.arrow.sprite, 0, self.t, c.arrow.x, y)
    local ink = new > old and inks.higher or new < old and inks.lower or inks.plain
    if v[2] == "degree" then
      local most = "/" .. (self.m.degreeMost or App.content.game.evolve.degrees)
      Page.cells(old .. most, c.of[1] + 8 * #most, y, inks.plain)
      Page.cells(new .. most, c.of[2] + 8 * #most, y, ink)
    else
      Page.cells(old, c.right[1], y, inks.plain)
      Page.cells(new, c.right[2], y, ink)
    end
  end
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
  if self.veil > 0 then
    love.graphics.setColor(0, 0, 0, math.floor(self.veil * STEPS + 0.5) / STEPS)
    love.graphics.rectangle("fill", 0, 0, Two.W, Two.H)
  end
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
    form.unknown and Page.text("lab", 35) or form.now and self.m.name or App.content.species[form.id].name,
    x + l.text.x,
    y + l.text.y,
    80
  )
  local q = self.question
  if q then
    local answers = look.question.answers
    return self:box(Page.text("lab", q.words.text), {
      { text = q.words.yes, y = answers[1].y, words = answers[1].words },
      { text = q.words.no, y = answers[2].y, words = answers[2].words },
    }, q.at)
  end
  if self.menu then return self.menu:draw() end
  self:put(look.back)
end

return S
