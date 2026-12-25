-- The Digimon pages in the look of Digimon Story: Lost Evolution: values in tables of two colours, techniques and
-- traits as bars in a tray. src/ui/digimonpage.lua takes them where the skin of a game has a `table`.
local T = require("src.lang").text
local G = require("src.gfx")
local App = require("src.app")
local Rules = require("data.rules")
local Combat = require("src.combat")
local Skin = require("src.ui.skin")
local Parts = require("src.ui.parts")
local Badges = require("src.ui.badges")
local Layout = require("src.ui.layout")
local C = Skin.colours
-- kinds: the cards the pages lie on, where not the usual one
local M = { pages = {}, kinds = { [2] = "tray", [3] = "tray", [4] = "tray" } }

local STATS =
  { { "atk", "digimon.atk" }, { "def", "digimon.def" }, { "spirit", "digimon.spirit" }, { "spd", "digimon.spd" } }

-- A text of the ROM without the line breaks that fit its small windows
local function flat(text) return ((text or ""):gsub("%s*\n%s*", " ")) end
local function wrap(text, w, font) return select(2, (font or App.fonts.small):getWrap(text, w)) end
local function right(text, x, y, w, color, font)
  font = font or App.fonts.small
  G.text(text, x + w - font:getWidth(text), y, color, font)
end

-- One line of a table: the name in a cell of its own, the value in another. i: its number, they take turns
local function cell(i, name, value, x, y, w, h, split, more)
  local lg, t, small = love.graphics, C.table, App.fonts.small
  local a, b = t.names[(i - 1) % 2 + 1], t.values[(i - 1) % 2 + 1]
  lg.setColor(a)
  lg.rectangle("fill", x, y, split, h - 1)
  lg.setColor(b)
  lg.rectangle("fill", x + split, y, w - split, h - 1, 2, 2)
  local text, f = Layout.fit(name, split - 6, small, App.fonts.tiny)
  lg.setFont(f)
  lg.setColor(t.ink)
  lg.print(text, x + 4, Layout.middle(y, h - 1, f))
  local yy = Layout.middle(y, h - 1, small)
  if value then
    local room = more and 34 or 8
    local v, vf = Layout.fit(tostring(value), w - split - (more and room or 4) - 2, small, App.fonts.tiny)
    right(
      v,
      x,
      vf == small and yy or Layout.middle(y, h - 1, vf),
      w - (vf == small and room or more and room or 4),
      nil,
      vf
    )
  end
  if more and more ~= 0 then right(("%+d"):format(more), x, yy, w - 6, C.bonus) end
end

-- The card with the values of m, 118 px high: a head with stage, race and level, then a table
function M.card(m, x, y, w)
  local lg, small = love.graphics, App.fonts.small
  Skin.card("green", x, y, w, 118)
  lg.setColor(C.table.head)
  lg.rectangle("fill", x + 5, y + 5, w - 10, 36, 2, 2)
  local level = T("lv", m.level)
  local free = w - 58 - small:getWidth(level)
  local name, f = Layout.fit(m.name, free, App.fonts.normal, small, App.fonts.tiny)
  G.text(name, x + 9, Layout.middle(y + 6, 16, f), nil, f)
  right(level, x, Layout.middle(y + 6, 16, small), w - 9)
  Badges.draw("stage", m.id, x + w - 46 - small:getWidth(level), y + 5)
  Badges.draw("race", m.id, x + w - 29 - small:getWidth(level), y + 6)
  local half = (w - 24) / 2
  Skin.gauge(T("stat.hp"), m.hp, m.stats.hp, x + 9, y + 23, half, C.hp)
  Skin.gauge(T("stat.sp"), m.sp, m.stats.sp, x + 15 + half, y + 23, half, C.mp)
  local rows, split = App.known(STATS), math.floor((w - 10) * 0.5)
  for i, s in ipairs(rows) do
    local more = m.gear and m.gear[s[1]] or 0
    cell(i, T(s[2]), (m.stats[s[1]] or 0) - more, x + 5, y + 43 + (i - 1) * 17, w - 10, 17, split, more)
  end
  cell(#rows + 1, T("digimon.aptitude"), m.aptitude or 99, x + 5, y + 43 + #rows * 17, w - 10, 17, split, 0)
end

-- The first page: a table, and beside it what kind of Digimon it is
M.pages[1] = function(m, x, y, w, h)
  local lg, small, game, sp = love.graphics, App.fonts.small, App.content.game, App.content.species[m.id]
  local base, left = sp.base or {}, math.floor(w * 0.56) - 4
  local names = game.quests and game.quests.personalities or {}
  local strong, weak = {}, {}
  for e in pairs(game.elements or {}) do
    local r = base.resist and base.resist[e]
    if r and r > 500 then strong[#strong + 1] = e end
    if r and r < 500 then weak[#weak + 1] = e end
  end
  table.sort(strong)
  table.sort(weak)
  local blocks = {
    { T("digimon.stage"), game.stages and game.stages[base.stage], "stage" },
    { T("digimon.species"), game.races and game.races[sp.race], "race" },
    { T("digimon.family"), game.families and game.families[base.type] },
    {
      T("digimon.ability"),
      App.content.abilities and App.content.abilities[base.ability] and App.content.abilities[base.ability].name
        or T("digimon.noability"),
    },
  }
  local rows = {
    { T("digimon.friendship"), (m.loyalty or Rules.loyalty) .. "%" },
    { T("digimon.strong"), signs = strong },
    { T("digimon.weak"), signs = weak },
    { T("digimon.personality"), names[m.personality] },
    { T("digimon.stattype"), game.statTypes and game.statTypes[base.statType] },
  }
  if m.name ~= sp.name then table.insert(rows, 1, { T("digimon.form"), sp.name }) end
  local high = math.min(20, math.floor(h / #rows))
  local split = math.floor(left * 0.52)
  for i, r in ipairs(rows) do
    local yy = y + (i - 1) * high
    cell(i, r[1], r[2], x, yy, left, high, split)
    for k, e in ipairs(r.signs or {}) do
      Badges.element(e, x + split + 6 + (k - 1) * 20, yy + math.floor((high - 17) / 2))
    end
  end
  local bx, bw, bh = x + left + 8, w - left - 8, math.min(36, math.floor((h + 4) / #blocks))
  local half = math.floor((bh - 4) / 2)
  for i, b in ipairs(blocks) do
    local yy = y + (i - 1) * bh
    lg.setColor(C.table.title)
    lg.rectangle("fill", bx, yy, bw, half)
    lg.setColor(C.table.values[1])
    lg.rectangle("fill", bx, yy + half, bw, half, 2, 2)
    G.text(b[1], bx + 5, Layout.middle(yy, half, small), nil, small)
    local sign = b[3] and Badges.draw(b[3], m.id, bx + 2, yy + half + math.floor((half - 16) / 2))
    local text, f = Layout.fit(tostring(b[2] or "-"), bw - 26, small, App.fonts.tiny)
    G.text(text, bx + (sign and 22 or 8), Layout.middle(yy + half, half, f), nil, f)
  end
  local yy = y + math.max(#rows * high, #blocks * bh) + 3
  for _, l in ipairs(wrap(flat(sp.dex), w)) do
    if yy + 13 > y + h then break end
    G.text(l, x, yy, { 0.88, 1, 0.92 }, small)
    yy = yy + 13
  end
end

-- A bar of the tray; they take turns in two blues
local function bar(i, x, y, w, h)
  if Parts.draw("bar." .. (i - 1) % 2 + 1, x, y, w, h) then return end
  love.graphics.setColor(C.table.bars[(i - 1) % 2 + 1])
  love.graphics.rectangle("fill", x, y, w, h, 2, 2)
end

-- The techniques: element, name, power, range and MP; what the technique does, where there is room for it
M.pages[2] = function(m, x, y, w, h)
  local small, tiny, list = App.fonts.small, App.fonts.tiny, m.skills or {}
  local head, gap, n = 13, 3, math.max(1, #list)
  local pairs_ = n > math.floor((h - head) / 17) and 2 or 1 -- more than fit below each other: two columns
  local cw, rows = math.floor((w - (pairs_ - 1) * 8) / pairs_), math.ceil(n / pairs_)
  local high = math.floor((h - head) / rows) - gap
  local tall = pairs_ == 1 and high >= 31
  high = tall and math.min(high, 45) or math.min(high, 19)
  local power, range, mp = cw - 82, cw - 72, cw - 6
  love.graphics.setColor(C.table.title)
  love.graphics.rectangle("fill", x, y - 3, w, head, 2, 2)
  for c = 0, pairs_ - 1 do
    local cx = x + c * (cw + 8)
    right(T("digimon.power"), cx, y - 2, power, C.table.over, tiny)
    G.text(T("digimon.range"), cx + range, y - 2, C.table.over, tiny)
    right(T("stat.sp"), cx, y - 2, mp, C.table.over, tiny)
  end
  for i, s in ipairs(list) do
    local cx, yy = x + (i - 1) % pairs_ * (cw + 8), y + head + math.floor((i - 1) / pairs_) * (high + gap)
    bar(pairs_ == 1 and i or math.floor((i + 1) / 2), cx, yy, cw, high)
    local line = tall and 17 or high
    Badges.element(s.element, cx + 4, yy + math.floor((line - 16) / 2))
    local name, f = Layout.fit(s.name, power - 52, small, tiny)
    G.text(name, cx + 24, Layout.middle(yy, line, f), nil, f)
    local ty, e = Layout.middle(yy, line, small), s.effects and s.effects[1]
    right(e and e.value and e.value ~= 0 and tostring(e.value) or "-", cx, ty, power)
    Skin.range(s.targets == 0 and 4 or s.targets, cx + range, yy + math.floor((line - 9) / 2), s.own)
    right(tostring(Combat.cost(m, s)), cx, ty, mp)
    if tall then
      for k, l in ipairs(wrap(flat(s.text), cw - 32, small)) do
        if 17 + k * 13 > high then break end
        G.text(l, cx + 24, yy + 3 + k * 13, C.table.soft, small)
      end
    end
  end
  if #list == 0 then
    bar(1, x, y + head, w, 19)
    G.text(T("digimon.nothing"), x + 8, y + head + 3, nil, small)
  end
end

-- The traits, the support skill of the kind and what it can do on the way, each with its words
M.pages[3] = function(m, x, y, w, h)
  local content, rows = App.content, {}
  local sp = content.species[m.id]
  for i, id in ipairs(m.traits or {}) do
    local t = content.traits and content.traits[id]
    if t then rows[#rows + 1] = { T("digimon.trait", i), t.name, t.text } end
  end
  local a = content.abilities and content.abilities[sp.base and sp.base.ability]
  rows[#rows + 1] = { T("digimon.ability"), a and a.name or T("digimon.noability"), a and a.text }
  local gap = 3
  local high = math.min(45, math.floor((h + gap) / #rows) - gap)
  local small, tiny = App.fonts.small, App.fonts.tiny
  local font, line, first = small, 13, 17
  if high < 30 then
    font, line, first = tiny, 9, 12
  end
  local nw = math.min(96, math.floor(w * 0.3))
  for _, r in ipairs(rows) do -- all of its words, if need be in small letters
    if first + #wrap(flat(r[3]), w - nw - 12, font) * line > high + 1 then
      font, line, first = tiny, 9, 12
    end
  end
  for i, r in ipairs(rows) do
    local yy = y + (i - 1) * (high + gap)
    bar(i, x, yy, w, high)
    local text = wrap(flat(r[3]), w - nw - 12, font)
    local label, f = Layout.fit(r[1], nw - 10, small, tiny)
    G.text(label, x + 6, Layout.middle(yy, 17, f), C.table.over, f)
    G.text(r[2], x + nw, Layout.middle(yy, first, font), nil, font)
    for k, l in ipairs(text) do
      if first + k * line > high + 1 then break end
      G.text(l, x + nw, yy + first + (k - 1) * line - 1, C.table.soft, font)
    end
  end
end

-- What it has learnt of the races, and how far the next level is
M.pages[4] = function(m, x, y, w, h)
  local content, small, rows = App.content, App.fonts.small, {}
  local need, top = Rules.expPerLevel(m.level, content.species[m.id], content.growth), m.level >= (m.aptitude or 99)
  local first = {
    { T("digimon.exphere"), m.exp },
    { T("digimon.expnext"), top and "-" or math.max(0, math.ceil(need - m.exp)) },
    { T("digimon.limit"), T("digimon.upto", (m.aptitude or 99)) },
  }
  local races = m.raceExp and content.game.races or {}
  for i = 0, 8 do
    if races[i] then rows[#rows + 1] = { races[i], m.raceExp[i] or 0, i } end
  end
  local high = math.min(19, math.floor((h - 4) / (#first + math.ceil(#rows / 2))) - 1)
  local function line(i, r, cx, cy, cw)
    bar(i, cx, cy, cw, high)
    local ty = Layout.middle(cy, high, small)
    G.text(r[1], cx + 6, ty, C.table.over, small)
    right(tostring(r[2]), cx, ty, cw - 6)
  end
  for i, r in ipairs(first) do
    line(i, r, x, y + (i - 1) * (high + 1), w)
  end
  local yy, cw = y + #first * (high + 1) + 4, math.floor((w - 4) / 2)
  for i, r in ipairs(rows) do
    line(math.floor((i + 1) / 2), r, x + (i - 1) % 2 * (cw + 4), yy + math.floor((i - 1) / 2) * (high + 1), cw)
  end
end

return M
