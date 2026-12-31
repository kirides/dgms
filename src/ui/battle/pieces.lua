-- The pieces of the modern battle screen around the command wheel in the theme "classic": party cards, turn order, bars
-- of the enemies, the message and the frame of the lists, all made like the wheel. Another theme has its own of the
-- same names in the `battle` of its look (src/ui/look/); what it does not have is taken from here. Colours:
-- `wheel.colours` and `pieces` in data/ui/battle.lua.
local T = require("src.lang").text
local View = require("src.core.view")
local Input = require("src.core.input")
local G = require("src.gfx")
local App = require("src.app")
local Paint = require("src.ui.paint")
local Layout = require("src.ui.layout")
local Gauge = require("src.ui.battle.gauge")
local L = require("data.ui.battle")
local Portrait = require("src.ui.battle.portrait")
local C, D = L.wheel.colours, L.pieces
local lg = love and love.graphics
local TAU = 2 * math.pi
local M = { wheel = require("src.ui.battle.wheel") }

-- Places ----------------------------------------------------------------------

-- What the buttons A and B of a finger need at the right
function M.corner() return Input.device == "touch" and L.touch.corner or 0 end

-- Where the cards of n fighters are: a list of { x, y, w, h }, and whether they are stacked at the right, as on narrow
-- screens
function M.cards(n)
  local P = L.party
  local x, y = View.w * P.anchor[1] + P.offset[1], View.h * P.anchor[2] + P.offset[2]
  local w = math.min(P.width, math.floor((View.w - x - 8 - M.corner() - (n - 1) * P.gap) / n))
  if w >= (Input.device == "touch" and L.touch.least or P.least) then
    return Layout.row(n, x, y, w, P.height, P.gap), false
  end
  local top = View.h - 8 - n * (P.height + P.gap) + P.gap
  return Layout.column(n, View.w - P.width - 8 - M.corner(), top, P.width, P.height, P.gap), true
end

-- Drawing ---------------------------------------------------------------------

-- A plate of dark glass with cut corners and a bright edge around 0, 0, brighter at two of its corners like a part of a
-- machine
local function plate(w, h, big, little, edge, glow, top, low)
  Paint.halo(Paint.cut(w, h, big, little), 4, 2, glow, 0.08, 1)
  Paint.set(C.dark, 0.95)
  lg.polygon("fill", Paint.cut(w, h, big, little))
  Paint.shaded(Paint.cut(w, h, big, little, 1.8), top, low)
  Paint.outline(Paint.cut(w, h, big, little), 1.2, edge, 0.9)
  Paint.outline(Paint.cut(w, h, big, little, 2), 0.6, edge, 0.35)
  local x, y = w / 2, h / 2
  Paint.set(edge)
  lg.setLineWidth(2.2)
  lg.line(x - 16, -y, x - little, -y, x, -y + little, x, -y + 7)
  lg.line(-x + 16, y, -x + little, y, -x, y - little, -x, y - 7)
end
local ROOM = 10

-- A plate of that kind as a box; colours: its upper and its lower one
local function pane(name, x, y, w, h, big, little, colours, edge, glow, alpha)
  local top, low = colours[1], colours[2]
  Paint.box(name, x, y, w, h, ROOM, alpha or 1, plate, big, little, edge or C.bright, glow or C.glow, top, low)
end

local GROUND, SHINE = { C.dark[1], C.dark[2], C.dark[3], 0.9 }, { 0.4, 0.35 }
function M.bar(x, y, w, h, part, c) Paint.bar(x, y, w, h, part, c, GROUND, SHINE) end

local SMALL, NUMBER = { 10, 9, 8, 7, classic = { "small", "tiny" } }, { 9, classic = { "tiny" } }
-- A line "HP ------ 65"; part: how full the bar is
local function value(label, n, part, x, y, w, c)
  local f = Paint.fitting("0000", 30, Paint.TECH, NUMBER)
  Paint.line(label, x, y, "left", f, C.hint)
  local s = tostring(n)
  Paint.line(s, x + w, y, "right", f, C.letters, C.edge, 1, 0.8)
  local left = x + f:getWidth("HP") + 5
  M.bar(left, y - 2, x + w - 27 - left, 4, part, c)
end

-- The ring with the picture of a fighter
local function ring(r, edge, glow)
  Paint.disc(r + 1, C.dark, C.dark)
  Paint.disc(r, C.glass[1], C.glass[2])
  for _, k in ipairs({ 0.55, 0.8 }) do
    Paint.arc(r * k, 0.6, 0, TAU, C.line, 0.4)
  end
  Paint.ticks(32, r * 0.84, r * 0.94, 4, C.line, 0.6)
  for i = 0, 3 do
    local a = (i + 0.5) * TAU / 4
    Paint.lit(r, 1.8, a + 0.16, a + TAU / 4 - 0.16, edge, glow)
  end
end

-- The ground of a card
local function strip(w, h, edge, glow, colours)
  plate(w, h, 8, 4, edge, glow, colours[1], colours[2])
  Paint.fill(-w / 2 + 28, -h / 2 + 14.5, w - 34, 0.7, edge, 0.5)
end

-- m on its card at r = { x, y, w, h }; active: it is its turn
function M.card(m, r, active)
  local x, y, w, h = r[1], r[2], r[3], r[4]
  local edge, glow = active and C.hot[1] or C.bright, active and C.hot[2] or C.glow
  local kind = active and "on" or "off"
  Paint.box("card." .. kind, x + 12, y, w - 12, h, ROOM, 1, strip, edge, glow, active and D.active or D.card)
  local cy = y + h / 2
  Paint.put(Paint.picture("ring." .. kind, 60, 60, ring, 19, edge, glow), x + 19, cy)
  G.digimon(App.content, m.id, x + 19, cy + 13, 27, true, m.hp > 0 and 1 or 0.3)
  local tx, tw = x + 42, w - 48
  local level = Paint.fitting("0", 30, Paint.TECH, NUMBER)
  local lv = T("lv", m.level)
  local name = Paint.fitting(m.name, tw - level:getWidth(lv) - 5, Paint.TECH, SMALL)
  local text = Layout.fit(m.name, tw - level:getWidth(lv) - 5, name)
  Paint.line(text, tx, y + 8, "left", name, C.letters, active and C.hotEdge or C.edge, 1, 0.9)
  Paint.line(lv, tx + tw, y + 8, "right", level, active and C.hot[1] or C.hint)
  local hp = Gauge.share(m, "hp")
  value(T("stat.hp"), m.hp, hp, tx, y + 21, tw, hp > D.low and D.hp or D.danger)
  value(T("stat.sp"), m.sp or 0, Gauge.share(m, "sp"), tx, y + 31, tw, D.sp)
end

-- A plate of the page "Relief Digimon", r = { x, y, w, h }: m with its portrait, nil: nobody stands there; on: how strong
-- the light is on a chosen one, 0 to 1
function M.place(m, r, on)
  local x, y, w, h = r[1], r[2], r[3], r[4]
  pane(m and "place" or "place.empty", x, y, w, h, 9, 4, m and D.card or D.empty, nil, nil, m and 1 or 0.6)
  if on > 0 then pane(m and "place.on" or "place.empty.on", x, y, w, h, 9, 4, D.active, C.hot[1], C.hot[2], on) end
  local cx = x + w / 2
  if not m then return end
  local kind = on > 0 and "on" or "off"
  local edge, glow = on > 0 and C.hot[1] or C.bright, on > 0 and C.hot[2] or C.glow
  Paint.put(Paint.picture("ring.large." .. kind, 60, 60, ring, 19, edge, glow), cx, y + 23)
  Portrait.draw(m, cx, y + 23)
  local lv = T("lv", m.level)
  Paint.line(lv, x + w - 5, y + 9, "right", Paint.fitting(lv, w / 2 - 20, Paint.TECH, NUMBER), C.hint, C.edge, 1, 0.7)
  local tx, tw = x + 6, w - 12
  local name = Paint.fitting(m.name, tw, Paint.TECH, SMALL)
  Paint.line(
    Layout.fit(m.name, tw, name),
    cx,
    y + 48,
    "center",
    name,
    C.letters,
    on > 0 and C.hotEdge or C.edge,
    1,
    0.9
  )
  local hp = Gauge.share(m, "hp")
  value(T("stat.hp"), m.hp, hp, tx, y + 58, tw, hp > D.low and D.hp or D.danger)
  value(T("stat.sp"), m.sp or 0, Gauge.share(m, "sp"), tx, y + 67, tw, D.sp)
end

-- How far the turn order of n reaches from the right edge and from the top, with its light and room for the word
function M.railRoom(n)
  local R = L.turnRail
  return R.size - R.offset[1] + 40, View.h * R.anchor[2] + R.offset[2] + 60 + n * (R.size + 3)
end

-- What the tiles themselves cover at the right edge, for the enemies beside them (M.crowd in modern.lua)
function M.railWidth() return L.enemyLine.right - 40 end

-- The turn order: order[1] is next or has its turn
local TURN = { 10, 9, 8, 7, classic = { "tiny" } }
function M.rail(order)
  local R = L.turnRail
  local x, y = View.w * R.anchor[1] + R.offset[1], View.h * R.anchor[2] + R.offset[2]
  local mid = x + R.size / 2
  local down = y + 18 + #order * (R.size + 3)
  lg.setLineWidth(1)
  Paint.fill(mid - 2, y + 10, 4, down - y - 10, C.glow, 0.35)
  Paint.fill(mid - 0.5, y + 10, 1, down - y - 6, C.bright, 0.8)
  lg.circle("fill", mid, down - 2, 1.8)
  local word = T("battle.turn")
  pane("rail.head", x - 6, y - 1, R.size + 12, 15, 5, 2, D.card)
  Paint.label(word, mid, y + 6.5, R.size + 6, Paint.TECH, TURN, C.letters, C.edge)
  y = y + 18
  for i, m in ipairs(order) do
    local s = i == 1 and R.size + 7 or R.size
    local bx = mid - s / 2
    local kind = (i == 1 and "first" or "next") .. (m.enemy and "foe" or "own")
    local ground, edge, glow = D.tile, C.bright, C.glow
    if m.enemy then
      ground, edge, glow = D.foe.plate, D.foe.edge, D.foe.glow
    elseif i == 1 then
      ground, edge, glow = D.active, C.hot[1], C.hot[2]
    end
    pane("tile." .. kind, bx, y, s, s, 6, 2.5, ground, edge, glow)
    G.digimon(App.content, m.id, mid, y + s - 3, s - 5, not m.enemy)
    y = y + s + 3
  end
end

-- The bar of the only enemy, w px wide
function M.enemy(e, x, y, w)
  pane("enemy", x, y, w, 27, 9, 4, D.card, D.foe.edge, D.foe.glow)
  local f = Paint.fitting(e.name, w - 60, Paint.TECH, { 11, 10, 9, classic = { "small", "tiny" } })
  Paint.line(e.name, x + 12, y + 9, "left", f, C.letters, C.edge, 1, 0.9)
  local lv = T("lv", e.level)
  Paint.line(lv, x + w - 10, y + 9, "right", f, C.hint)
  M.bar(x + 12, y + 18, w - 22, 4, Gauge.share(e, "hp"), D.enemy)
end

-- The small bar above one of several
function M.small(x, y, w, part)
  Paint.set(D.foe.edge, 0.9)
  lg.polygon("fill", x - 2, y - 2.5, x + w + 5, y - 2.5, x + w + 2, y + 6, x - 5, y + 6)
  M.bar(x, y, w, 3.5, part, D.enemy)
end

-- What is said at the top left
function M.banner(text, x, y, w)
  pane("banner", x, y, w, 24, 10, 4, D.card, nil, nil, 0.95)
  local f, font = Layout.fit(text, w - 20, App.fonts.normal, App.fonts.small)
  lg.setFont(font)
  lg.setColor(1, 1, 1)
  lg.printf(f, x, y + 12 - font:getHeight() / 2, w, "center")
end

-- Who is aimed at: x, y are its feet, h its height. o: `top`, the word must stay below it; `right`, where cards begin
-- at the right, or nil; `crowd`, others stand beside it; `part`, the middle { x, y } of what is aimed at of a large
-- one, or nil
function M.target(x, y, h, word, t, o)
  local font = App.fonts.small
  local w = font:getWidth(word)
  local ty = math.max(o.top, y - h - 26 + math.sin(t * 6) * 3)
  lg.setColor(1, 0.8, 0.2)
  lg.polygon("fill", x - 8, ty, x + 8, ty, x, ty + 10)
  lg.setColor(0, 0, 0, 0.55)
  lg.rectangle("fill", x - w / 2 - 5, ty - 14, w + 10, font:getHeight() + 1, 4, 4)
  G.text(word, x - w / 2, ty - 13, { 1, 0.85, 0.3 }, font)
end

-- The frame of a list, and the bar behind its chosen row
function M.frame(x, y, w, h) pane("frame", x, y, w, h, 8, 4, D.list) end

function M.chosen(x, y, w, h)
  Paint.band(x, y, w, h, D.row[1], D.row[2], true)
  Paint.fill(x, y, 2, h, C.hot[1])
end

return M
