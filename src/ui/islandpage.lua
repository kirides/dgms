-- The menu page DigiFarm of Digimon Story: Lost Evolution (content.game.farm.page): the farm islands, and all Digimon
-- in lists by group, from which each can be moved to another group. Left and right turn the group. Same form as the
-- pages in src/ui/bag.lua. The original has a page "Owned Digimon" for the lists, behind Tamer Info.
local T = require("src.lang").text
local Rules = require("data.rules")
local App = require("src.app")
local G = require("src.gfx")
local View = require("src.core.view")
local Scenes = require("src.core.scenes")
local Sound = require("src.sound")
local St = require("src.state")
local Farm = require("src.farm")
local Layout = require("src.ui.layout")
local List = require("src.ui.list")
local Parts = require("src.ui.parts")
local Skin = require("src.ui.skin")
local Badges = require("src.ui.badges")
local Picture = require("src.ui.farmpicture")
local lg = love.graphics

local P = {}
P.__index = P
local BAR = 26 -- height of the selector

-- In which order the lists are, as in the original: the highest level first, species by their family, and whoever is
-- equal stays as it was. Kept until the game ends.
local ORDERS = { "bygroup", "bylevel", "byspecies", "byname" }
local order = 1
local BEFORE = {
  bylevel = function(a, b) return a.level > b.level end,
  byspecies = function(a, b)
    local sp = App.content.species
    return (sp[a.id].race or 99) < (sp[b.id].race or 99)
  end,
  byname = function(a, b) return a.name:lower() < b.name:lower() end,
}
local function sort(rows)
  local before, at = BEFORE[ORDERS[order]], {}
  if not before then return end
  for i, r in ipairs(rows) do
    at[r] = i
  end
  table.sort(rows, function(a, b)
    if before(a.m, b.m) then return true end
    return not before(b.m, a.m) and at[a] < at[b]
  end)
end

function P.new() return setmetatable({ at = 1, t = 0, list = List.new(nil, true) }, P) end

-- The groups: { kind, farm = number }
local function groups()
  local st, out = App.state, { { "islands" }, { "all" }, { "party" } }
  for i in ipairs(st.farms or {}) do
    out[#out + 1] = { "farm", farm = i }
  end
  out[#out + 1] = { "bank" }
  out[#out + 1] = { "team" }
  return out
end

local function groupName(g)
  if g[1] == "farm" then return Farm.name(App.state, App.content, g.farm) end
  return T("islands." .. g[1])
end

-- Where m is, in a word
local function whereabouts(m, list)
  if list ~= "farm" then return T("islands.party") end
  if m.away then return T("islands.team") end
  return m.farm and T("farm.number", m.farm) or T("islands.bank")
end

function P:refresh()
  local st, content, rows = App.state, App.content, {}
  self.all = groups()
  self.at = Layout.clamp(self.at, 1, #self.all)
  local g = self.all[self.at]
  if g[1] == "islands" then
    for i in ipairs(st.farms or {}) do
      rows[i] = { label = Farm.name(st, content, i), right = T("farmpage.count", #Farm.digimon(st, i)), i = i }
    end
  else
    local signs = Badges.has()
    for _, l in ipairs({ "party", "reserve", "farm" }) do
      for _, m in ipairs(st[l]) do
        local here = g[1] == "all"
          or g[1] == "party" and l ~= "farm"
          or g[1] == "team" and m.away
          or g[1] == "bank" and l == "farm" and not m.farm and not m.away
          or g[1] == "farm" and l == "farm" and m.farm == g.farm
        if here then
          local right = T("lv", m.level) .. "  " .. whereabouts(m, l)
          rows[#rows + 1] = { label = m.name, m = m, from = l, right = right, sign = signs and m.id or nil }
        end
      end
    end
    sort(rows)
    if #rows > 1 then
      table.insert(rows, 1, { label = T("islands.order"), right = T("islands." .. ORDERS[order]), order = true })
    end
  end
  self.list:set(rows)
end

-- To where m can go: { label, act() -> done }
local function ways(m, from)
  local st, content, rows = App.state, App.content, {}
  local function add(label, act) rows[#rows + 1] = { label = label, act = act } end
  local function onFarm() return from == "farm" or St.swap(st, m, nil, "farm", content) end
  if from ~= "party" and not m.egg and #st.party < Rules.partySize.front then
    add(T("farm.joinfight"), function() return St.swap(st, m, nil, "party", content) end)
  end
  if from ~= "reserve" and #st.reserve < Rules.partySize.reserve then
    add(T("farm.joinreserve"), function() return St.swap(st, m, nil, "reserve", content) end)
  end
  for i in ipairs(st.farms or {}) do
    if not (from == "farm" and m.farm == i) and Farm.room(st, content, i) > 0 then
      add(Farm.name(st, content, i), function() return onFarm() and Farm.place(st, content, m, i) end)
    end
  end
  if not m.away and not m.egg and #st.farms > 0 then
    add(T("farm.send"), function() return onFarm() and Farm.send(st, content, m, true) end)
  end
  return rows
end

function P:turn(by)
  Sound.answer("turn")
  self.at = (self.at - 1 + by) % #self.all + 1
  self.ask, self.list.sel, self.list.top = nil, 1, 0
  self:refresh()
  if #self.list.rows > 1 and self.list.rows[1].order then self.list.sel = 2 end
end

function P:pressed(a)
  local row = self.list:current()
  if a == "up" or a == "down" then
    (self.ask or self.list):move(a == "up" and -1 or 1)
    return true
  elseif a == "left" or a == "right" then
    self:turn(a == "left" and -1 or 1)
    return true
  elseif a == "secondary" and self.ask then
    self.ask = nil
    return true
  elseif a == "primary" and row then
    if row.order then
      order = order % #ORDERS + 1
      Sound.answer("choose")
      self:refresh()
    elseif row.i then
      Scenes.push(require("src.scenes.farm").new(row.i))
    elseif self.ask then
      local way = self.ask:current()
      self.ask = nil
      if way then Sound.answer(way.act() and "choose" or "no") end
      self:refresh()
    else
      local rows = ways(row.m, row.from)
      self.ask = #rows > 0 and List.new(rows, true) or nil
    end
    return true
  end
  return false
end

function P:pointer(x, y)
  for i, r in ipairs(self.arrows or {}) do
    if Layout.holds(r, x, y) then return self:turn(i == 1 and -1 or 1) end
  end
  if self.ask then
    local again = self.ask:click(x, y)
    if again ~= nil then return self:pressed("primary") end
    self.ask = nil
  end
  if self.list:click(x, y) then self:pressed("primary") end
end

function P:hint()
  local islands = self.all and self.all[self.at][1] == "islands"
  return T(islands and "islands.hint" or "islands.listhint")
    .. "\n"
    .. Skin.keys("primary", islands and "go" or "choose", "secondary", "back")
end

-- The group between the two keys, as in the original
function P:selector(x, y, w)
  local text, small = groupName(self.all[self.at]), App.fonts.small
  local key = 46
  self.arrows = { { x, y, key, BAR }, { x + w - key, y, key, BAR } }
  local bx, bw = x + key + 8, w - 2 * key - 16
  local own = Parts.draw("select", bx, y, bw, BAR)
  if own then
    Parts.draw("select.left", x, y + 5)
    Parts.draw("select.right", x + w - key, y + 5)
  else
    Skin.button("<", x, y + 2, key, false)
    Skin.button(">", x + w - key, y + 2, key, false)
    Skin.card("list", bx, y, bw, BAR)
  end
  local label, f = Layout.fit(text, bw - 14, small, App.fonts.tiny)
  G.text(
    label,
    bx + math.floor((bw - f:getWidth(label)) / 2),
    Layout.middle(y, BAR, f),
    own and { 0.16, 0.06, 0 } or nil,
    f
  )
end

-- The map and the places of island i, read from the ROM only when another island is chosen
function P:land(i)
  local n = Picture.number(i)
  if not self.seen or self.seen.n ~= n then
    if self.seen and self.seen.map then Picture.free(self.seen.map) end
    local map, places = Picture.load(n)
    self.seen = { n = n, map = map, places = places }
  end
  return self.seen.map, self.seen.places
end

-- The picture of island i in a frame
function P:picture(i, x, y, w, h)
  if h < 40 then return end
  local map, places = self:land(i)
  if not map then return end
  Skin.card("list", x, y, w, h)
  local ix, iy, iw, ih = x + 5, y + 5, w - 10, h - 10
  local spots = places and Picture.spots(i, places) or {}
  View.scissor(ix, iy, iw, ih)
  lg.push()
  lg.translate(ix, iy)
  local cx, cy = math.floor((map.w - iw) / 2), math.floor((map.h - ih) / 2)
  lg.setColor(1, 1, 1)
  Picture.draw(map, spots, cx, cy, math.floor(love.timer.getTime() * 60))
  lg.pop()
  View.scissor()
end

-- The families that learn most on an island, up to `right`: their signs, or their names where the game has none
function P:best(i, right, y, w)
  local races = App.content.game.races
  local exp, most = {}, 0
  for race = 0, #races do
    exp[race] = (Farm.exp(App.state, App.content, i, race) or {})[0] or 0
    most = math.max(most, exp[race])
  end
  local names, x = {}, right - 16
  for race = #races, 0, -1 do
    if exp[race] == most and most > 0 then
      if Badges.race(race, x, y) then
        x = x - 20
      else
        table.insert(names, 1, races[race])
      end
    end
  end
  local line, f = Layout.fit(table.concat(names, ", "), w, App.fonts.small, App.fonts.tiny)
  G.text(line, right - f:getWidth(line), y + 1, nil, f)
end

-- What an island is like, and who lives there
function P:island(i, x, y, w, h)
  local st, content, small = App.state, App.content, App.fonts.small
  local f, all = st.farms[i], Farm.digimon(st, i)
  local ground, music = content.farm.types[f.type], content.farm.music and content.farm.music[f.music]
  local rows = {
    { T("islands.digimon"), tostring(#all) },
    { T("islands.goods"), tostring(#Farm.goods(st, i)) },
    { T("islands.ground"), ground.name },
    { T("islands.music"), music and music.name or "-" },
    { T("islands.best"), signs = true },
  }
  local top = Skin.card("green", x, y, w, 23 + #rows * 18 + 4, Farm.name(st, content, i))
  for k, r in ipairs(rows) do
    local ry = top + (k - 1) * 18
    G.text(r[1], x + 9, ry + 1, nil, small)
    if r[2] then G.text(r[2], x + w - 10 - small:getWidth(r[2]), ry + 1, nil, small) end
    if r.signs then self:best(i, x + w - 10, ry, w - 110) end
  end
  local by = y + 23 + #rows * 18 + 12
  local bh = y + h - by
  if bh < 40 then return end
  top = Skin.card("blue", x, by, w, bh)
  local cw = math.floor((w - 20) / 2)
  for k, m in ipairs(all) do
    local rx, ry = x + 8 + (k - 1) % 2 * (cw + 4), top + 2 + math.floor((k - 1) / 2) * 18
    if ry + 16 > by + bh then break end
    local sign, level = Badges.draw("race", m.id, rx, ry), T("lv", m.level)
    local name, nf = Layout.fit(m.name, cw - 24 - small:getWidth(level), small, App.fonts.tiny)
    G.text(name, rx + (sign and 19 or 0), Layout.middle(ry, 16, nf), nil, nf)
    G.text(level, rx + cw - small:getWidth(level), Layout.middle(ry, 16, small), nil, small)
  end
  if #all == 0 then G.text(T("report.growthnone"), x + 9, top + 2, nil, small) end
end

function P:draw(x, y, w, h)
  if not self.all then self:refresh() end
  local lw = math.min(290, math.floor(w * 0.46))
  local row, dx = self.list:current(), x + lw + 12
  local dw = x + w - dx
  self:selector(x, y, lw)
  local ly, lh = y + BAR + 6, h - BAR - 6
  if self.all[self.at][1] == "islands" then
    local high = math.min(lh, math.max(1, #self.list.rows) * List.row() + 2 * List.FRAME)
    self.list:draw(x, ly, lw, high)
    if not row then return G.text(T("farmpage.none"), x + 10, ly + 6, nil, App.fonts.small) end
    self:picture(row.i, x, ly + high + 6, lw, math.min(lh - high - 6, 150))
    return self:island(row.i, dx, y, dw, h)
  end
  self.list:draw(x, ly, lw, lh, not self.ask)
  if not row then return G.text(T("islands.nobody"), x + 10, ly + 8, nil, App.fonts.small) end
  require("src.ui.digimonpage").brief(row.m or self.list.rows[2].m, dx, y, dw, h)
  if self.ask then
    local high = math.min(#self.ask.rows * List.row() + 2 * List.FRAME, h - 30)
    local px, pw = dx + math.max(0, math.floor((dw - 220) / 2)), math.min(dw, 220)
    local py = y + h - high - 27
    local top = Skin.popup(px, py - 4, pw, high + 31)
    G.text(T("islands.where", row.m.name), px + 9, py + 2, nil, App.fonts.small)
    self.ask:draw(px + 4, py + 19, pw - 8, high, true)
    return top
  end
end

return P
