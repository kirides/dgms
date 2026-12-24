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

function L.new(done)
  local self = setmetatable({ done = done, list = List.new(nil, true) }, L)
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
  local new = self.match and {} or Evolve.convertible(st, content)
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

function L:draw()
  local lg, content, small = love.graphics, App.content, App.fonts.small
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
  local dw = x + w - dx - 18
  Skin.card("green", dx - 9, y + 38, dw + 17, h - 70)
  self.ok = nil
  local match = self.match
  if row and row.match then
    small = App.fonts.small
    local text = T("lab.abouteggs")
    lg.setFont(small)
    lg.setColor(PALE)
    lg.printf(text, dx, y + 44, dw)
  elseif row and row.book then
    lg.setFont(small)
    lg.setColor(PALE)
    lg.printf(T("lab.aboutbook"), dx, y + 44, dw)
  elseif row and row.laid then
    local e, names = row.laid, {}
    G.digimon(content, e.id, dx + 50, y + 130, 80)
    title(row.label, dx + 104, y + 44, x + w - dx - 118)
    G.text(T("lab.made", e.record.count), dx + 104, y + 70, PALE, small)
    local into = content.eggs.kinds[e.id].into
    for _, h in ipairs(into) do
      if e.record.forms[h.id] then names[#names + 1] = content.species[h.id].name end
    end
    local of = e.record.of
    lg.setFont(small)
    lg.setColor(PALE)
    lg.printf(
      (of and T("lab.biggestfrom", content.species[of[1]].name, content.species[of[2]].name) .. " " or "")
        .. (#names > 0 and T("lab.hatched", table.concat(names, ", "), #names, #into) or T("lab.nonehatched")),
      dx,
      y + 142,
      dw
    )
  elseif row then
    local id = row.m and row.m.id or row.scan.id
    local known = row.m or row.scan.known
    if known then
      G.digimon(content, id, dx + 50, y + 130, 80)
    else
      G.shape(content, id, dx + 50, y + 130, 80, { 0.15, 0.2, 0.3 })
    end
    title(row.label, dx + 104, y + 44, x + w - dx - 118)
    local yy = y + 142
    local function say(text)
      for _, l in ipairs(select(2, small:getWrap(text, dw))) do
        G.text(l, dx, yy, PALE, small)
        yy = yy + 14
      end
    end
    if row.m then
      local s = row.m.stats
      G.text(T("evolve.level", row.m.level, row.m.aptitude or 99), dx + 104, y + 70, PALE, small)
      G.text(T("lab.hpmp", s.hp, s.sp), dx + 104, y + 84, PALE, small)
      G.text(T("lab.atkdef", s.atk, s.def), dx + 104, y + 98, PALE, small)
      G.text(
        App.has("spirit") and T("lab.spispd", s.spirit, s.spd) or T("stat.spd") .. " " .. s.spd,
        dx + 104,
        y + 112,
        PALE,
        small
      )
      say(
        match
            and (not match.m and T("lab.who") or match.m == row.m and T("lab.another", row.m.name) or T(
              "lab.matchask",
              match.m.name,
              row.m.name
            ))
          or row.m.egg and T("lab.hatchhint")
          or T("lab.formhint")
      )
    else
      say(T("lab.datahint"))
    end
  end
  if row and not row.laid and not (match and match.m == row.m) then
    local o = { dx, y + h - 58, 130, 24 }
    self.ok = o
    Skin.button(
      self.sure and T("really")
        or (row.match or match) and T("lab.domatch")
        or row.book and T("lab.look")
        or row.m and T("lab.change")
        or T("lab.docreate"),
      o[1],
      o[2],
      o[3],
      self.sure
    )
  end
end

return L
