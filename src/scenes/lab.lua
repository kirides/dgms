-- The DigiLab: choose one of the Digimon to change its form (src/scenes/evolve.lua), create one from scan data, or
-- match two for a DigiEgg (src/eggs.lua).
local T = require("src.lang").text
local Input = require("src.core.input")
local Scenes = require("src.core.scenes")
local G = require("src.gfx")
local Skin = require("src.ui.skin")
local Layout = require("src.ui.layout")
local App = require("src.app")
local Evolve = require("src.evolve")
local Eggs = require("src.eggs")
local List = require("src.ui.list")
local Sound = require("src.sound")

local L = {}
L.__index = L
local PALE = { 0.8, 0.9, 1 }
-- A name beside the picture, in the largest letters that fit
local function title(text, x, y, w)
  local s, font = Layout.fit(text, w, App.fonts.big, App.fonts.talk, App.fonts.normal, App.fonts.small)
  G.text(s, x, y, nil, font)
end

-- only: "own" or "scans", where a page before this one has the choice (src/scenes/digilab.lua)
function L.new(done, only)
  local self = setmetatable({ done = done, only = only, list = List.new(nil, true) }, L)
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

function L:refresh()
  local st, content, rows = App.state, App.content, {}
  if self.book then
    rows[1] = { title = T("lab.biggest") }
    for i, e in ipairs(Eggs.records(st)) do
      rows[#rows + 1] = { label = T("lab.cm", i, e.record.size / 10), right = "x" .. e.record.count, laid = e }
    end
    self.list.sel = 2
    return self.list:set(rows)
  end
  for _, l in ipairs({ { "party", T("lab.team") }, { "reserve", T("menu.reserve") }, { "farm", T("lab.farm") } }) do
    if self.only == "scans" then break end
    if #st[l[1]] > 0 then rows[#rows + 1] = { title = l[2] } end
    for _, m in ipairs(st[l[1]]) do
      local first = self.match and self.match.m
      if not self.match or not m.egg and not m.favor then
        rows[#rows + 1] =
          { label = m.name, right = first == m and T("lab.first") or T("lv", m.level), m = m, dim = first == m }
      end
    end
  end
  if content.eggs and not self.match then
    rows[#rows + 1] = { title = T("lab.eggs") }
    rows[#rows + 1] = { label = T("lab.match"), match = true }
  end
  if content.eggs and not self.match and next(st.eggs or {}) then
    rows[#rows + 1] = { label = T("lab.biggest"), book = true }
  end
  if content.treepage and not self.match and not self.only then
    rows[#rows + 1] = { title = T("trees.title") }
    rows[#rows + 1] = { label = T("lab.trees"), trees = true }
  end
  local new = (self.match or self.only == "own") and {} or Evolve.convertible(st, content)
  if #new > 0 then rows[#rows + 1] = { title = T("lab.create") } end
  for _, c in ipairs(new) do
    rows[#rows + 1] = { label = content.species[c.id].name, right = c.scan .. "%", scan = c }
  end
  self.list:set(rows)
end

function L:leave()
  Scenes.pop()
  if self.done then self.done() end
end

function L:confirm()
  local row = self.list:current()
  if not row then return end
  if row.laid then return end
  if row.trees then return Scenes.push(require("src.scenes.trees").new()) end
  if row.book then
    self.book, self.note = true, nil
    return self:refresh()
  end
  if row.match then
    self.match, self.note = {}, nil
    return self:refresh()
  end
  if self.match then
    if not self.match.m then
      self.match.m = row.m
      return self:refresh()
    end
    if not Eggs.pairs(App.content, self.match.m, row.m) then return end
    if not self.sure then
      self.sure = true
      return
    end
    local a, b = self.match.m.id, row.m.id
    local egg = Eggs.lay(App.state, App.content, self.match.m, row.m, love.math.random)
    if egg then Scenes.push(require("src.scenes.laying").new(a, b, egg)) end
    self.match, self.sure = nil, nil
    self.note = not egg and T("noroom") or egg.farm and T("lab.eggfarm") or T("lab.eggreserve")
    return self:refresh()
  end
  if row.m then
    self.note = nil
    return Scenes.push(require("src.scenes.evolve").new(row.m, true))
  end
  if not self.sure then
    self.sure, self.note = true, nil
    return
  end
  self.sure = nil
  local m, why = Evolve.convert(App.state, App.content, row.scan.id)
  if m then
    self:refresh()
    return require("src.scenes.naming").digimon(m, function()
      self.note = T("lab.born", m.name)
      self:refresh()
    end)
  end
  self.note = why == "full" and T("noroom") or T("lab.nodata")
  Sound.answer("no")
  self:refresh()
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
    if self.sure then
      self.sure = nil
    elseif self.match or self.book then
      self.match, self.book = nil, nil
      self:refresh()
    else
      self:leave()
    end
  end
end

function L:pointer(x, y)
  local c, o = self.close, self.ok
  if c and Layout.holds(c, x, y) then return self:leave() end
  if o and Layout.holds(o, x, y) then return self:confirm() end
  if self.list:click(x, y) ~= nil then
    self.sure, self.note = nil, nil
  end
end

-- What the button below the chosen line says
function L:deed(row)
  return self.sure and T("really")
    or (row.match or self.match) and T("lab.domatch")
    or (row.book or row.trees) and T("lab.look")
    or row.m and T("lab.change")
    or T("lab.docreate")
end

-- What can be done with the chosen Digimon
function L:advice(m)
  local match = self.match
  if not match then return m.egg and T("lab.hatchhint") or T("lab.formhint") end
  if not match.m then return T("lab.who") end
  return match.m == m and T("lab.another", m.name) or T("lab.matchask", match.m.name, m.name)
end

-- What the right half shows: a text, a kind of egg, or a Digimon. o = { x, y, w of it, right = the end of the page }
local function paragraph(text, o, y)
  local small = App.fonts.small
  love.graphics.setFont(small)
  love.graphics.setColor(PALE)
  love.graphics.printf(text, o.x, y, o.w)
end

-- A kind of egg that was laid, and what hatched from it
local function drawLaid(row, o)
  local species, e = App.content.species, row.laid
  local into, of, names = App.content.eggs.kinds[e.id].into, e.record.of, {}
  G.digimon(App.content, e.id, o.x + 50, o.y + 130, 80)
  title(row.label, o.x + 104, o.y + 44, o.right - o.x - 118)
  G.text(T("lab.made", e.record.count), o.x + 104, o.y + 70, PALE, App.fonts.small)
  for _, form in ipairs(into) do
    if e.record.forms[form.id] then names[#names + 1] = species[form.id].name end
  end
  local from = of and T("lab.biggestfrom", species[of[1]].name, species[of[2]].name) .. " " or ""
  local hatched = #names > 0 and T("lab.hatched", table.concat(names, ", "), #names, #into) or T("lab.nonehatched")
  paragraph(from .. hatched, o, o.y + 142)
end

-- A Digimon of one's own, or one that is scanned
function L:drawDigimon(row, o)
  local m, content, small = row.m, App.content, App.fonts.small
  if m or row.scan.known then
    G.digimon(content, m and m.id or row.scan.id, o.x + 50, o.y + 130, 80)
  else
    G.shape(content, row.scan.id, o.x + 50, o.y + 130, 80, { 0.15, 0.2, 0.3 })
  end
  title(row.label, o.x + 104, o.y + 44, o.right - o.x - 118)
  if m then
    local s = m.stats
    for i, line in ipairs({
      T("evolve.level", m.level, m.aptitude or 99),
      T("lab.hpmp", s.hp, s.sp),
      T("lab.atkdef", s.atk, s.def),
      App.has("spirit") and T("lab.spispd", s.spirit, s.spd) or T("stat.spd") .. " " .. s.spd,
    }) do
      G.text(line, o.x + 104, o.y + 56 + 14 * i, PALE, small)
    end
  end
  local y = o.y + 142
  for _, l in ipairs(select(2, small:getWrap(m and self:advice(m) or T("lab.datahint"), o.w))) do
    G.text(l, o.x, y, PALE, small)
    y = y + 14
  end
end

function L:draw()
  self.t = (self.t or 0) + love.timer.getDelta()
  local hint = self.sure and T("evolve.really") .. "\n" .. Skin.keys("primary", "yes", "secondary", "no")
    or self.book and Skin.keys("secondary", "back")
    or Skin.keys("primary", "choose", "secondary", "leave")
  local px, py, pw, ph, back = Skin.page(T("lab.title"), hint, self.note, nil, self.t)
  local x, y, w, h = px - 10, py - 38, pw + 20, ph + 70
  self.close = back

  local lw = math.min(260, math.floor(w * 0.42))
  self.list:draw(x + 10, y + 38, lw, h - 70, true)
  local row, dx = self.list:current(), x + lw + 28
  local o = { x = dx, y = y, w = x + w - dx - 18, right = x + w }
  Skin.card("green", dx - 9, y + 38, o.w + 17, h - 70)
  self.ok = nil
  if not row then return end
  if row.match then
    paragraph(T("lab.abouteggs"), o, y + 44)
  elseif row.trees then
    paragraph(T("lab.abouttrees"), o, y + 44)
  elseif row.book then
    paragraph(T("lab.aboutbook"), o, y + 44)
  elseif row.laid then
    return drawLaid(row, o)
  else
    self:drawDigimon(row, o)
  end
  local match = self.match
  if match and match.m == row.m then return end -- not with itself
  self.ok = { dx, y + h - 58, 130, 24 }
  Skin.button(self:deed(row), dx, y + h - 58, 130, self.sure)
end

return L
