-- The pieces of the modern battle screen around the command wheel in the theme "classic": party cards, turn order, bars of the enemies, the
-- message and the frame of the lists, all made like the wheel. Another theme has its own of the same names in the `battle` of its look
-- (src/ui/look/); what it does not have is taken from here. Colours: `wheel.colours` and `pieces` in data/ui/battle.lua.
local T = require("src.lang").text
local View = require("src.core.view")
local G = require("src.gfx")
local App = require("src.app")
local Paint = require("src.ui.paint")
local L = require("data.ui.battle")
local C, D = L.wheel.colours, L.pieces
local lg = love and love.graphics
local TAU = 2 * math.pi
local M = { wheel = require("src.ui.battle.wheel") }

-- Places ----------------------------------------------------------------------------------------------------------------------

-- Where the cards of n fighters are: a list of { x, y, w, h }, and whether they are stacked at the right, as on narrow screens
function M.cards(n)
  local P = L.party
  local x, y = View.w * P.anchor[1] + P.offset[1], View.h * P.anchor[2] + P.offset[2]
  local w = math.min(P.width, math.floor((View.w - x - 8 - (n - 1) * P.gap) / n))
  if w >= P.least then return M.row(n, x, y, w, P.height, P.gap), false end
  return M.stack(n, P.width, P.height, P.gap), true
end
function M.row(n, x, y, w, h, gap)
  local out = {}
  for i = 1, n do out[i] = { x + (i - 1) * (w + gap), y, w, h } end
  return out
end
function M.stack(n, w, h, gap)
  local out = {}
  for i = 1, n do out[i] = { View.w - w - 8, View.h - 8 - (n - i + 1) * (h + gap) + gap, w, h } end
  return out
end

-- Drawing -----------------------------------------------------------------------------------------------------------------------

-- A plate of dark glass with cut corners and a bright edge around 0, 0, brighter at two of its corners like a part of a machine
local function plate(w, h, big, little, edge, glow, top, low)
  for i = 4, 1, -1 do Paint.outline(Paint.cut(w, h, big, little), 1 + i * 2, glow, 0.08) end
  Paint.set(C.dark, 0.95); lg.polygon("fill", Paint.cut(w, h, big, little))
  Paint.shaded(Paint.cut(w, h, big, little, 1.8), top, low)
  Paint.outline(Paint.cut(w, h, big, little), 1.2, edge, 0.9)
  Paint.outline(Paint.cut(w, h, big, little, 2), 0.6, edge, 0.35)
  local x, y = w / 2, h / 2
  Paint.set(edge); lg.setLineWidth(2.2)
  lg.line(x - 16, -y, x - little, -y, x, -y + little, x, -y + 7)
  lg.line(-x + 16, y, -x + little, y, -x, y - little, -x, y - 7)
end
local ROOM = 10

function M.bar(x, y, w, h, part, c)
  Paint.set(C.dark, 0.9); lg.rectangle("fill", x - 1, y - 1, w + 2, h + 2)
  part = math.max(0, math.min(1, part))
  Paint.set(c); lg.rectangle("fill", x, y, w * part, h)
  lg.setColor(1, 1, 1, 0.4); lg.rectangle("fill", x, y, w * part, h * 0.35)
end

local SMALL, NUMBER = { 10, 9, 8, 7, classic = { "small", "tiny" } }, { 9, classic = { "tiny" } }
-- A line "HP ------ 65"
local function value(label, n, most, x, y, w, c)
  local f = Paint.fitting("0000", 30, Paint.TECH, NUMBER)
  Paint.print(label, x, y - f:getHeight() / 2, f, C.hint)
  local s = tostring(n)
  Paint.print(s, x + w - f:getWidth(s), y - f:getHeight() / 2, f, C.letters, C.edge, 1, 0.8)
  local left = x + f:getWidth("HP") + 5
  M.bar(left, y - 2, x + w - 27 - left, 4, n / math.max(1, most), c)
end

-- The ring with the picture of a fighter
local function ring(r, edge, glow)
  Paint.disc(r + 1, C.dark, C.dark)
  Paint.disc(r, C.glass[1], C.glass[2])
  for _, k in ipairs({ 0.55, 0.8 }) do Paint.arc(r * k, 0.6, 0, TAU, C.line, 0.4) end
  Paint.ticks(32, r * 0.84, r * 0.94, 4, C.line, 0.6)
  for i = 0, 3 do local a = (i + 0.5) * TAU / 4; Paint.lit(r, 1.8, a + 0.16, a + TAU / 4 - 0.16, edge, glow) end
end

-- m on its card at r = { x, y, w, h }; active: it is its turn
function M.card(m, r, active)
  local x, y, w, h = r[1], r[2], r[3], r[4]
  local edge, glow = active and C.hot[1] or C.bright, active and C.hot[2] or C.glow
  local kind = active and "on" or "off"
  Paint.box("card." .. kind, x + 12, y, w - 12, h, ROOM, 1, function(bw, bh)
    plate(bw, bh, 8, 4, edge, glow, active and D.active[1] or D.card[1], active and D.active[2] or D.card[2])
    Paint.set(edge, 0.5); lg.rectangle("fill", -bw / 2 + 28, -bh / 2 + 14.5, bw - 34, 0.7)
  end)
  local cy = y + h / 2
  Paint.put(Paint.picture("ring." .. kind, 60, 60, function() ring(19, edge, glow) end), x + 19, cy)
  G.digimon(App.content, m.id, x + 19, cy + 13, 27, true, m.hp > 0 and 1 or 0.3)
  local tx, tw = x + 42, w - 48
  local level = Paint.fitting("0", 30, Paint.TECH, NUMBER)
  local lv = T("lv", m.level)
  local name = Paint.fitting(m.name, tw - level:getWidth(lv) - 5, Paint.TECH, SMALL)
  local text = require("src.ui.skin").fit(m.name, tw - level:getWidth(lv) - 5, name)
  Paint.print(text, tx, y + 8 - name:getHeight() / 2, name, C.letters, active and C.hotEdge or C.edge, 1, 0.9)
  Paint.print(lv, tx + tw - level:getWidth(lv), y + 8 - level:getHeight() / 2, level, active and C.hot[1] or C.hint)
  value(T("stat.hp"), m.hp, m.stats.hp, tx, y + 21, tw, m.hp > m.stats.hp * D.low and D.hp or D.danger)
  value(T("stat.sp"), m.sp or 0, m.stats.sp, tx, y + 31, tw, D.sp)
end

-- The turn order: order[1] is next or has its turn
function M.rail(order)
  local R = L.turnRail
  local x, y = View.w * R.anchor[1] + R.offset[1], View.h * R.anchor[2] + R.offset[2]
  local mid = x + R.size / 2
  local down = y + 18 + #order * (R.size + 3)
  lg.setLineWidth(1)
  Paint.set(C.glow, 0.35); lg.rectangle("fill", mid - 2, y + 10, 4, down - y - 10)
  Paint.set(C.bright, 0.8); lg.rectangle("fill", mid - 0.5, y + 10, 1, down - y - 6)
  lg.circle("fill", mid, down - 2, 1.8)
  local word = T("battle.turn")
  Paint.box("rail.head", x - 6, y - 1, R.size + 12, 15, ROOM, 1, function(w, h) plate(w, h, 5, 2, C.bright, C.glow, D.card[1], D.card[2]) end)
  Paint.label(word, mid, y + 6.5, R.size + 6, Paint.TECH, { 10, 9, 8, 7, classic = { "tiny" } }, C.letters, C.edge)
  y = y + 18
  for i, m in ipairs(order) do
    local s = i == 1 and R.size + 7 or R.size
    local bx = mid - s / 2
    local kind = (i == 1 and "first" or "next") .. (m.enemy and "foe" or "own")
    Paint.box("tile." .. kind, bx, y, s, s, ROOM, 1, function(w, h)
      local c = m.enemy and D.foe or { edge = C.bright, glow = C.glow, plate = D.tile }
      if i == 1 and not m.enemy then c = { edge = C.hot[1], glow = C.hot[2], plate = D.active } end
      plate(w, h, 6, 2.5, c.edge, c.glow, c.plate[1], c.plate[2])
    end)
    G.digimon(App.content, m.id, mid, y + s - 3, s - 5, not m.enemy)
    y = y + s + 3
  end
end

-- The bar of the only enemy, w px wide
function M.enemy(e, x, y, w)
  Paint.box("enemy", x, y, w, 27, ROOM, 1, function(bw, bh) plate(bw, bh, 9, 4, D.foe.edge, D.foe.glow, D.card[1], D.card[2]) end)
  local f = Paint.fitting(e.name, w - 60, Paint.TECH, { 11, 10, 9, classic = { "small", "tiny" } })
  Paint.print(e.name, x + 12, y + 9 - f:getHeight() / 2, f, C.letters, C.edge, 1, 0.9)
  local lv = T("lv", e.level)
  Paint.print(lv, x + w - 10 - f:getWidth(lv), y + 9 - f:getHeight() / 2, f, C.hint)
  M.bar(x + 12, y + 18, w - 22, 4, e.hp / e.stats.hp, D.enemy)
end
-- The small bar above one of several
function M.small(x, y, w, part)
  Paint.set(D.foe.edge, 0.9); lg.polygon("fill", x - 2, y - 2.5, x + w + 5, y - 2.5, x + w + 2, y + 6, x - 5, y + 6)
  M.bar(x, y, w, 3.5, part, D.enemy)
end

-- What is said at the top left
function M.banner(text, x, y, w)
  Paint.box("banner", x, y, w, 24, ROOM, 0.95, function(bw, bh) plate(bw, bh, 10, 4, C.bright, C.glow, D.card[1], D.card[2]) end)
  local f, font = require("src.ui.skin").fit(text, w - 20, App.fonts.normal, App.fonts.small)
  lg.setFont(font); lg.setColor(1, 1, 1); lg.printf(f, x, y + 12 - font:getHeight() / 2, w, "center")
end

-- Who is aimed at: x, y are its feet, h its height. o: `top`, the word must stay below it; `right`, where cards begin at the right, or nil;
-- `crowd`, others stand beside it; `part`, the middle { x, y } of what is aimed at of a large one, or nil
function M.target(x, y, h, word, t, o)
  local font = App.fonts.small
  local w = font:getWidth(word)
  local ty = math.max(o.top, y - h - 26 + math.sin(t * 6) * 3)
  lg.setColor(1, 0.8, 0.2)
  lg.polygon("fill", x - 8, ty, x + 8, ty, x, ty + 10)
  lg.setColor(0, 0, 0, 0.55); lg.rectangle("fill", x - w / 2 - 5, ty - 14, w + 10, font:getHeight() + 1, 4, 4)
  G.text(word, x - w / 2, ty - 13, { 1, 0.85, 0.3 }, font)
end

-- The frame of a list, and the bar behind its chosen row
function M.frame(x, y, w, h)
  Paint.box("frame", x, y, w, h, ROOM, 1, function(bw, bh) plate(bw, bh, 8, 4, C.bright, C.glow, D.list[1], D.list[2]) end)
end
function M.chosen(x, y, w, h)
  Paint.shaded({ x, y, x + w, y, x + w, y + h, x, y + h }, D.row[1], D.row[2], true)
  Paint.set(C.hot[1]); lg.rectangle("fill", x, y, 2, h)
end

return M
