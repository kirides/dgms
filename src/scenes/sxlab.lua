-- The DigiLab of Digimon Story: Super Xros Wars: make a Digimon from its melody, let one take in others (Jogress Up),
-- fuse several by a DigiScore, or turn one back into melody. Rules: src/sxlab.lua.
local T = require("src.lang").text
local Input = require("src.core.input")
local Scenes = require("src.core.scenes")
local G = require("src.gfx")
local Skin = require("src.ui.skin")
local Layout = require("src.ui.layout")
local App = require("src.app")
local Lab = require("src.sxlab")
local List = require("src.ui.list")
local Sound = require("src.sound")

local L = {}
L.__index = L
local PALE, GOLD = { 0.8, 0.9, 1 }, { 1, 0.9, 0.5 }
local STATS = { "hp", "sp", "atk", "def", "spirit", "spd" }

function L.new(done)
  local self = setmetatable({ done = done, list = List.new(nil, true), step = "menu", was = {} }, L)
  self:refresh()
  return self
end

function L:enter()
  Input.padVisible = false
  Sound.music(App.content.game.lab.tune)
end

function L:resume()
  Input.padVisible = false
  self:refresh()
end

local function has(list, v)
  for i, o in ipairs(list) do
    if o == v then return i end
  end
end

-- The own ones, by where they are. may(m): nil leaves it out, false greys it. mark(m): what stands on the right
local function own(rows, may, mark)
  local st = App.state
  for _, l in ipairs({ { "party", T("lab.team") }, { "reserve", T("menu.reserve") }, { "farm", T("lab.farm") } }) do
    local title = { title = l[2] }
    for _, m in ipairs(st[l[1]]) do
      local ok = may(m)
      if ok ~= nil then
        if title then
          rows[#rows + 1], title = title, nil
        end
        rows[#rows + 1] = { label = m.name, right = mark and mark(m) or T("lv", m.level), m = m, dim = not ok }
      end
    end
  end
end

-- What each step shows, and what the button does with the chosen row ------------------------------------------------
local STEPS = {}

STEPS.menu = {
  rows = function(self, rows)
    for _, what in ipairs({ "melodies", "main", "scores", "unmake" }) do
      rows[#rows + 1] = { label = T("sxlab." .. what), opens = what }
    end
  end,
  take = function(self, row) self:go(row.opens) end,
}

STEPS.melodies = {
  rows = function(self, rows)
    for _, c in ipairs(Lab.melodies(App.state, App.content)) do
      rows[#rows + 1] = { label = App.content.species[c.id].name, right = "x" .. c.n, melody = c }
    end
  end,
  sure = true,
  take = function(self, row)
    local m, why = Lab.make(App.state, App.content, row.melody.id, Lab.PARTS, love.math.random)
    if not m then
      Sound.answer("no")
      self.note = T(why == "full" and "noroom" or "sxlab.nomelody")
      return
    end
    self:refresh()
    Scenes.push(require("src.scenes.naming").digimon(m, function()
      self.note = T("sxlab.born", m.name, m.level)
      self:refresh()
    end))
  end,
}

-- Jogress Up: who stays, whom it takes in, and what it knows then
STEPS.main = {
  rows = function(self, rows)
    own(rows, function() return true end)
  end,
  take = function(self, row)
    self.main, self.subs, self.known = row.m, {}, nil
    self:go("subs")
  end,
}

STEPS.subs = {
  rows = function(self, rows)
    if #self.subs > 0 then rows[1] = { label = T("sxlab.go", #self.subs), go = true } end
    own(rows, function(m)
      if m == self.main then return nil end
      return has(self.subs, m) ~= nil or #self.subs < Lab.SUBS
    end, function(m)
      local i = has(self.subs, m)
      return i and T("sxlab.nth", i)
    end)
  end,
  take = function(self, row)
    if row.go then
      self.moves = Lab.moves(self.main, self.subs)
      self.known = {}
      for i = 1, math.min(Lab.MOVES, #self.moves) do
        self.known[i] = self.moves[i]
      end
      return self:go("moves")
    end
    local i = has(self.subs, row.m)
    if i then
      table.remove(self.subs, i)
    elseif #self.subs < Lab.SUBS then
      table.insert(self.subs, row.m)
    end
    self:refresh()
    for k, r in ipairs(self.list.rows) do
      if r.m == row.m then self.list.sel = k end
    end
  end,
}

STEPS.moves = {
  rows = function(self, rows)
    if #self.known > 0 then rows[1] = { label = T("sxlab.up"), go = true } end
    rows[#rows + 1] = { title = T("sxlab.keeps", #self.known, math.min(Lab.MOVES, #self.moves)) }
    for _, id in ipairs(self.moves) do
      local on = has(self.known, id) ~= nil
      rows[#rows + 1] = { label = App.content.skills[id].name, mark = on, skill = id, dim = not on }
    end
  end,
  sure = function(row) return row.go end,
  take = function(self, row)
    if row.go then
      local m = Lab.jogress(App.state, App.content, self.main, self.subs, self.known, love.math.random)
      self.was = {}
      self.step, self.main, self.subs = "menu", nil, nil
      self.note = T("sxlab.raised", m.name)
      Sound.answer("yes")
      return self:refresh()
    end
    local i = has(self.known, row.skill)
    if i then
      table.remove(self.known, i)
    elseif #self.known < Lab.MOVES then
      table.insert(self.known, row.skill)
    end
    self:refresh()
    for k, r in ipairs(self.list.rows) do
      if r.skill == row.skill then self.list.sel = k end
    end
  end,
}

-- DigiFusion: the DigiScore, then one for each it asks for
STEPS.scores = {
  rows = function(self, rows)
    for _, s in ipairs(Lab.scores(App.state, App.content)) do
      local ready = true
      for _, c in ipairs(Lab.choices(App.state, App.content, s.item)) do
        ready = ready and #c > 0
      end
      rows[#rows + 1] = { label = s.item.name, score = s.item, dim = not ready }
    end
  end,
  take = function(self, row)
    if row.dim then return Sound.answer("no") end
    self.score, self.parts = row.score, {}
    self:go("parts")
  end,
}

STEPS.parts = {
  rows = function(self, rows)
    local id = self.score.from[#self.parts + 1]
    if not id then
      rows[1] = { label = T("sxlab.fuse"), go = true }
      return
    end
    rows[1] = { title = T("sxlab.part", #self.parts + 1, #self.score.from, App.content.species[id].name) }
    for _, m in ipairs(Lab.choices(App.state, App.content, self.score)[#self.parts + 1]) do
      if not has(self.parts, m) then rows[#rows + 1] = { label = m.name, right = T("lv", m.level), m = m } end
    end
  end,
  sure = function(row) return row.go end,
  take = function(self, row)
    if not row.go then
      table.insert(self.parts, row.m)
      return self:refresh()
    end
    local m = Lab.fuse(App.state, App.content, self.score, self.parts, love.math.random)
    self.was, self.step, self.parts, self.score = {}, "menu", nil, nil
    self:refresh()
    Scenes.push(require("src.scenes.naming").digimon(m, function()
      self.note = T("sxlab.fused", m.name)
      self:refresh()
    end))
  end,
}

STEPS.unmake = {
  rows = function(self, rows)
    own(rows, function() return true end)
  end,
  sure = true,
  take = function(self, row)
    local name = App.content.species[row.m.id].name
    if Lab.unmake(App.state, row.m) then
      self.note = T("sxlab.unmade", row.m.name, name)
    else
      Sound.answer("no")
      self.note = T("sxlab.last")
    end
    self:refresh()
  end,
}

-- Going through them ------------------------------------------------------------------------------------------------

function L:refresh()
  local rows = {}
  STEPS[self.step].rows(self, rows)
  self.sure = nil
  self.list:set(rows)
end

function L:go(step)
  table.insert(self.was, { self.step, self.list.sel })
  self.step, self.note = step, nil
  self.list.sel, self.list.top = 1, 0
  self:refresh()
end

function L:back()
  self.note = nil
  if self.sure then
    self.sure = nil
    return
  end
  if self.step == "parts" and #self.parts > 0 then
    table.remove(self.parts)
    return self:refresh()
  end
  local was = table.remove(self.was)
  if not was then return self:leave() end
  self.step, self.list.sel = was[1], was[2]
  self:refresh()
end

function L:leave()
  Scenes.pop()
  if self.done then self.done() end
end

function L:confirm()
  local row, step = self.list:current(), STEPS[self.step]
  if not row then return end
  local ask = step.sure
  if type(ask) == "function" then ask = ask(row) end
  if ask and not self.sure then
    self.sure, self.note = true, nil
    return
  end
  self.sure, self.note = nil, nil
  step.take(self, row)
end

function L:pressed(a, isRepeat)
  if a == "up" or a == "down" then
    self.list:move(a == "up" and -1 or 1)
    self.sure, self.note = nil, nil
  elseif isRepeat then
    return
  elseif a == "primary" then
    self:confirm()
  elseif a == "secondary" or a == "menu" then
    self:back()
  end
end

function L:pointer(x, y)
  if self.close and Layout.holds(self.close, x, y) then return self:back() end
  if self.ok and Layout.holds(self.ok, x, y) then return self:confirm() end
  if self.list:click(x, y) ~= nil then
    self.sure, self.note = nil, nil
  end
end

-- Pictures ----------------------------------------------------------------------------------------------------------

local function paragraph(text, o, y)
  love.graphics.setFont(App.fonts.small)
  love.graphics.setColor(PALE)
  love.graphics.printf(text, o.x, y, o.w)
  return y + 14 * #select(2, App.fonts.small:getWrap(text, o.w))
end

local function head(id, name, o)
  G.digimon(App.content, id, o.x + 50, o.y + 130, 80)
  local s, font =
    Layout.fit(name, o.right - o.x - 118, App.fonts.big, App.fonts.talk, App.fonts.normal, App.fonts.small)
  G.text(s, o.x + 104, o.y + 44, nil, font)
end

-- new: what it would have afterwards, beside it
local function numbers(s, o, new)
  for i, k in ipairs(STATS) do
    local y = o.y + 70 + 13 * i
    G.text(T("stat." .. k) .. "  " .. s[k], o.x + 104, y, PALE, App.fonts.small)
    if new then G.text("> " .. new[k], o.x + 178, y, GOLD, App.fonts.small) end
  end
end

local function single(m, o, new)
  head(m.id, m.name, o)
  G.text(
    T("evolve.level", new and 1 or m.level, new and new.top or m.aptitude or 99),
    o.x + 104,
    o.y + 68,
    PALE,
    App.fonts.small
  )
  numbers(require("src.state").baseStats(App.content, m), o, new)
end

local function detail(self, row, o)
  local content, below = App.content, o.y + 168
  if row.opens then return paragraph(T("sxabout." .. row.opens), o, o.y + 44) end
  if row.melody then
    head(row.melody.id, row.label, o)
    G.text(T("sxlab.parts", row.melody.n), o.x + 104, o.y + 70, PALE, App.fonts.small)
    return paragraph(T("sxlab.melodyhint", math.min(row.melody.n, Lab.PARTS)), o, below)
  end
  if row.score then
    local s, names = row.score, {}
    head(s.makes, content.species[s.makes].name, o)
    for i, id in ipairs(s.from) do
      names[i] = content.species[id].name
    end
    local y = paragraph(T("sxlab.needs", table.concat(names, " + "), s.level), o, below)
    for _, c in ipairs(s.wants) do
      local species = (c.what == "known" or c.what == "owned") and content.species[c.value]
      local text = species and T("sxwant." .. c.what, species.name)
        or T("sxwant.stat", T(c.what == "loyalty" and "sxlab.friend" or "stat." .. c.what), c.value)
      y = paragraph(text, o, y)
    end
    return
  end
  if row.skill then
    local s = content.skills[row.skill]
    G.text(s.name, o.x, o.y + 44, nil, App.fonts.normal)
    return paragraph(content.skillText(row.skill) or "", o, o.y + 66)
  end
  if self.step == "parts" and row.go then
    local sum = Lab.sum(content, "fusion", self.score.makes, self.parts)
    head(self.score.makes, content.species[self.score.makes].name, o)
    return numbers(sum, o)
  end
  if self.main then
    return single(self.main, o, #self.subs > 0 and Lab.sum(content, "jogress", self.main.id, {
      self.main,
      unpack(self.subs),
    }) or nil)
  end
  if row.m then single(row.m, o) end
  if self.step == "unmake" then paragraph(T("sxlab.unmakehint"), o, below) end
end

local DEEDS = { melodies = "lab.docreate", moves = "choose", unmake = "sxlab.dounmake" }

function L:draw()
  self.t = (self.t or 0) + love.timer.getDelta()
  local back = self.step == "menu" and "leave" or "back"
  local hint = self.sure and T("evolve.really") .. "\n" .. Skin.keys("primary", "yes", "secondary", "no")
    or Skin.keys("primary", "choose", "secondary", back)
  local px, py, pw, ph, back = Skin.page(T("lab.title"), hint, self.note, nil, self.t)
  local x, y, w, h = px - 10, py - 38, pw + 20, ph + 70
  self.close = back
  local lw = math.min(260, math.floor(w * 0.42))
  self.list:draw(x + 10, y + 38, lw, h - 70, true)
  local dx = x + lw + 28
  local o = { x = dx, y = y, w = x + w - dx - 18, right = x + w }
  Skin.card("green", dx - 9, y + 38, o.w + 17, h - 70)
  self.ok = nil
  local row = self.list:current()
  if not row then return paragraph(T("sxnone." .. self.step), o, y + 44) end
  detail(self, row, o)
  self.ok = { dx, y + h - 58, 130, 24 }
  Skin.button(self.sure and T("really") or T(DEEDS[self.step] or "choose"), dx, y + h - 58, 130, self.sure)
end

return L
