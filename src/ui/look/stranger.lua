-- The look "Time Stranger": numbers and colours in data/themes/stranger.lua; what a look has: README.md beside this
-- file.
local T = require("src.lang").text
local View = require("src.core.view")
local Input = require("src.core.input")
local Pads = require("src.core.pads")
local Scenes = require("src.core.scenes")
local App = require("src.app")
local G = require("src.gfx")
local Paint = require("src.ui.paint")
local Layout = require("src.ui.layout")
local Skin = require("src.ui.skin")
local Gauge = require("src.ui.battle.gauge")
local U = require("data.themes.stranger")
local C = U.colours
local Reuse = require("src.reuse")
local set, fill, box, put, picture = Paint.set, Paint.fill, Paint.box, Paint.put, Paint.picture
local lg = love and love.graphics
local TAU = 2 * math.pi
local M = { HP = C.amber, battle = {} }

-- Pieces used all over --------------------------------------------------------

-- Four small dots around a box
local function dots(x, y, w, h, a)
  set(C.white, a or 0.9)
  for i = 0, 3 do
    lg.rectangle("fill", x + i % 2 * w - 0.8, y + math.floor(i / 2) * h - 0.8, 1.6, 1.6)
  end
end

-- The glass of a slab
local function slabGround(bw, bh, alpha, around)
  local l, t, _, b = Paint.edges(bw, bh)
  Paint.shaded(Paint.rect(bw, bh), { 0.075, 0.085, 0.11, alpha }, { 0.035, 0.042, 0.06, alpha })
  fill(l, t, bw, 0.7, C.line, 0.55)
  fill(l, b - 0.7, bw, 0.7, C.line, 0.55)
  if around then
    set({ 0.8, 0.84, 0.9 }, 0.85 * alpha)
    lg.setLineWidth(1)
    lg.rectangle("line", l + 0.5, t + 0.5, bw - 1, bh - 1)
  end
  dots(l, t, bw, bh)
end

-- A slab of dark glass: thin lines above and below, dots around it
-- around: a line on all four sides, for what stands over other things
local function slab(name, x, y, w, h, alpha, around)
  alpha = Paint.glass(alpha)
  box("ts." .. name, x, y, w, h, 4, 1, slabGround, alpha, around)
end

-- Two boxes, one in the other, as around everything that is chosen
local function frame(x, y, w, h, a)
  lg.setLineWidth(1)
  lg.setLineStyle("smooth")
  set(C.white, a)
  lg.rectangle("line", x + 0.5, y + 0.5, w - 1, h - 1)
  set(C.white, 0.4 * a)
  lg.rectangle("line", x + 2, y + 2, w - 4, h - 4)
end

local LETTER = "^[%z\1-\127\194-\244][\128-\191]*"
-- A title: the first letter in amber, a faint copy behind it, two bars before it. Returns its width.
local function title(text, x, y, w)
  local f = Paint.fitting(text, w - 16, Paint.BOLD, { 21, 19, 17, 15, 13, classic = { "big", "talk", "small" } })
  local first = text:match(LETTER) or ""
  y = y - f:getHeight() / 2
  fill(x, y + 4, 1.5, f:getHeight() - 7, C.white, 0.35)
  fill(x + 4, y + 4, 0.8, f:getHeight() - 7, C.white, 0.35)
  Paint.print(text, x + 14, y + 0.5, f, C.white, nil, 0.16)
  Paint.print(text, x + 10, y, f, C.white, C.dark, 1, 0.8)
  Paint.print(first, x + 10, y, f, C.amber)
  return 10 + f:getWidth(text)
end

-- The titles of the largest pages: blocky capitals under a thin line
local function banner(text, x, y, w)
  text = Paint.upper(text)
  local f = Paint.fitting(text, w, Paint.TECH, { 25, 22, 19, 16, 13, classic = { "big", "talk", "small" } })
  local wide = f:getWidth(text)
  fill(x, y, wide + 8, 0.8, C.amber, 0.9)
  Paint.print(text, x + 5, y + 4, f, C.white, nil, 0.16)
  Paint.print(text, x, y + 3, f, C.white, C.dark, 1, 0.8)
  return wide
end

-- A key and what it does, x: its left end. Without draw only the width is told.
local function key(k, word, x, y, h, draw)
  local small, f = Paint.font(Paint.BOLD, 8, "tiny"), App.fonts.small
  if Pads.isSign(k) then -- the button of a controller is a picture already
    local big = App.fonts.normal
    local bw = big:getWidth(k)
    if draw then
      G.text(k, x, Layout.middle(y, h, big), C.white, big)
      G.text(word, x + bw + 4, Layout.middle(y, h, f), nil, f)
    end
    return bw + 4 + f:getWidth(word)
  end
  local kw = math.max(12, small:getWidth(k) + 6)
  if draw then
    set(C.dark, 0.8)
    lg.rectangle("fill", x - 1, y + h / 2 - 7, kw + 2, 14, 3, 3)
    set(C.white)
    lg.rectangle("fill", x, y + h / 2 - 6, kw, 12, 2.5, 2.5)
    set(C.dark)
    lg.setFont(small)
    lg.print(k, Layout.centred(k, small, x, kw), Layout.middle(y + h / 2 - 6, 12, small))
    G.text(word, x + kw + 4, Layout.middle(y, h, f), nil, f)
  end
  return kw + 4 + f:getWidth(word)
end

-- The map one is on, darkened: painted once when a page opens. Other scenes at the bottom have this background
-- themselves.
local behind = {}
local function place()
  local top, at = Scenes.top(), Scenes.stack[1]
  if not top or top == at or not at.map then return nil end
  if behind.page ~= top or behind.k ~= View.zoom() or behind.w ~= View.w or behind.h ~= View.h then
    local later = #View.later
    local it = View.offscreen(behind.it, View.w, View.h, function()
      lg.clear(0, 0, 0, 1)
      at.backdrop = true
      at:draw()
      at.backdrop = nil
    end)
    for i = #View.later, later + 1, -1 do
      View.later[i] = nil
    end -- the farm's window would lie above the menu
    behind = { page = top, k = View.zoom(), w = View.w, h = View.h, it = it }
  end
  return behind.it
end

function M.background(t)
  local W, H, S = View.w, View.h, U.behind
  local it = place()
  fill(0, 0, W, H, S.shade)
  if it then
    lg.setBlendMode("add")
    lg.setColor(S.light, S.light, S.light, 1)
    View.drawOffscreen(it, 0, 0)
    lg.setBlendMode("alpha")
  end
  -- pairs of dashes that hang above a floor, nearer ones further down, and drift
  for i = 0, 44 do
    local far = (i * 0.618034 % 1)
    local near = far * far
    local x = ((i * 0.7549 + t * 0.006 * (1 + 2 * near)) % 1 * 1.2 - 0.1) * W
    local y = H * (0.62 + 0.29 * near) + 2 * math.sin(t * 0.8 + i)
    local a = (0.25 + 0.4 * near) * (0.6 + 0.4 * math.sin(t * 1.3 + i * 2.1))
    fill(x, y, 1 + 1.6 * near, 0.7 + near, i % 3 == 0 and C.white or C.dash, a)
    fill(x, y + 2 + 3 * near, 1 + 1.6 * near, 0.7 + near, i % 3 == 0 and C.white or C.dash, a * 0.4)
  end
end

-- Frame of a page -------------------------------------------------------------

-- What the header was told: the words go to the lower left and the keys to the lower right, as far as there is room.
local told = { words = "", keys = {} }
local function back()
  local _, _, word = Skin.back()
  return Input.hint("secondary") or "X", word
end
local function backWidth()
  local k, word = back()
  return key(k, word, 0, 0, 0)
end

local function keysWidth(keys)
  local w = 0
  for _, k in ipairs(keys) do
    if k.action ~= "secondary" then w = w + key(k.key, k.word, 0, 0, 0) + 12 end
  end
  return w
end

function M.header(name, hint, note)
  local words, keys = Skin.hint(hint)
  if note then words = note end
  local wide = title(name, 12, 22, View.w * 0.6)
  local f = App.fonts.small
  local fits = f:getWidth(words) <= View.w - 2 * 14 - 44 - keysWidth(keys) - backWidth()
  told = { words = fits and words or "", keys = keys, note = note }
  if not fits then -- else beside the title, in up to two lines
    local x = 12 + wide + 22
    Skin.twoLines(words, x, 8, View.w - x - 14, 28, note and U.skin.note)
  end
end

-- The keys between two brackets, "Back" at the end. Returns its place.
function M.footer(name)
  local W, H, h, f = View.w, View.h, 26, App.fonts.small
  local y, bw = H - h, backWidth()
  local x = W - 24 - bw
  local where, sign, word = { x - 6, y, bw + 12, h }, back()
  key(sign, word, x, y, h - 4, true)
  for i = #told.keys, 1, -1 do
    local k = told.keys[i]
    if k.action ~= "secondary" then
      x = x - 12 - key(k.key, k.word, 0, 0, 0)
      key(k.key, k.word, x, y, h - 4, true)
    end
  end
  fill(x - 11, y + 3, 1.2, h - 10, C.line, 0.8)
  fill(W - 13, y + 3, 1.2, h - 10, C.line, 0.8)
  fill(x - 8, y + 3, 0.8, 5, C.amber, 0.8)
  fill(W - 16, y + h - 12, 0.8, 5, C.amber, 0.8)
  if told.words ~= "" then
    fill(13, y + 9, 2, 2, C.white, 0.7)
    fill(16, y + 12, 1.4, 1.4, C.white, 0.7)
    G.text(told.words, 22, Layout.middle(y, h - 4, f), told.note and U.skin.note or nil, f)
  end
  if name and Pads.isSign(name) then -- it lies beside others: the buttons that turn to them
    local left, wide = told.words ~= "" and 36 + f:getWidth(told.words) or 13, f:getWidth(name)
    if left + wide <= x - 20 then G.text(name, x - 20 - wide, Layout.middle(y, h - 4, f), nil, f) end
  end
  told = { words = "", keys = {} }
  return where
end

function M.card(_, x, y, w, h, name, icon, rest)
  slab("card", x, y, w, h, 0.93)
  if not name then return y + 5 end
  Paint.band(x + 2, y + 2, w - 4, 17, { 0.21, 0.22, 0.24 }, { 0.13, 0.14, 0.16 })
  fill(x, y, w, 1.2, C.amber)
  if icon then require("src.ui.icons").draw(icon, x + 5, y + 2.5, 16) end
  local tx, bold, less = icon and 25 or 8, Paint.font(Paint.BOLD, 11, "small"), Paint.font(Paint.BOLD, 9, "tiny")
  local text, f = Layout.fit(name, w - tx - 6 - (rest or 0), bold, less)
  G.text(text, x + tx, Layout.middle(y + 2, 17, f), C.white, f)
  return y + 23
end

function M.tab(text, x, y, w, h, on)
  fill(x, y, w, h, on and { 0.2, 0.21, 0.24, 0.95 } or { 0.03, 0.035, 0.05, 0.85 })
  fill(x, y + h - 1.2, w, 1.2, on and C.amber or C.line, on and 1 or 0.6)
  if on then frame(x, y, w, h, 0.9) end
  local f = App.fonts.small
  if f:getWidth(text) > w - 8 then f = App.fonts.tiny end
  G.text(text, Layout.centred(text, f, x, w), Layout.middle(y, h, f), on and C.white or { 0.78, 0.81, 0.85 }, f)
end

-- White with dark letters, as the original's fields that one can press
function M.button(text, x, y, w, on)
  local function bold(size, classic) return Paint.font(Paint.BOLD, size, classic) end
  local font
  text, font = Layout.fit(text, w - 8, bold(12, "normal"), bold(10, "small"), bold(8, "tiny"))
  fill(x - 1, y + 1, w + 2, 20, C.dark, 0.7)
  fill(x, y + 2, w, 18, on and C.amber or { 0.92, 0.93, 0.95 })
  if on then frame(x - 2, y, w + 4, 22, 0.9) end
  set(C.dark)
  lg.setFont(font)
  lg.print(text, Layout.centred(text, font, x, w), Layout.middle(y, 22, font))
end

local LIGHT, DARK = { 0.24, 0.25, 0.28, 1 }, { 0.12, 0.13, 0.16, 1 }
function M.chosen(x, y, w, h, faint)
  local a = faint and 0.45 or 1
  LIGHT[4], DARK[4] = a, a
  Paint.band(x, y, w, h, LIGHT, DARK, true)
  frame(x, y, w, h, a)
end

function M.panel(x, y, w, h, a) slab("panel" .. math.floor(a * 20 + 0.5), x, y, w, h, a, true) end
function M.popup(x, y, w, h)
  slab("popup", x, y, w, h, 1, true)
  return y + 5
end

-- The main page: the commands on a wheel at the left, the team at the right ---

local glyph = require("src.ui.look.signs")(C.dark)

-- A ring with dotted light, as around the faces; c: its colour
local function ringed(r, c)
  Paint.disc(r, { 0.12, 0.2, 0.21 }, { 0.03, 0.05, 0.06 })
  Paint.lit(r, 1.6, 0, TAU, c, c)
  Paint.ticks(40, r - 3.4, r - 2.4, 41, C.white, 0.7)
  Paint.arc(r + 3, 1.6, -0.55, 0.55, c, 0.9)
end

local function face(m, x, y, r, c, name)
  put(picture("ts.face" .. name .. r, 2 * r + 24, 2 * r + 24, ringed, r, c), x, y)
  G.digimon(App.content, m.id, x, y + r * 0.72, r * 1.45, false, m.hp > 0 and 1 or 0.35)
end

local function bar(x, y, w, part, c, h)
  h = h or 2.5
  fill(x, y, w, h, C.white, 0.2)
  fill(x, y, w * Layout.clamp(part, 0, 1), h, c)
end

-- Behind one of the team
local function memberGround(bw, bh)
  Paint.shaded(
    Paint.rect(bw, bh),
    { 0.03, 0.035, 0.05, Paint.glass(0.94) },
    { 0.09, 0.1, 0.13, Paint.glass(0.9) },
    true
  )
  local l, _, _, b = Paint.edges(bw, bh)
  fill(l, b - 0.7, bw, 0.7, C.line, 0.45)
end

-- The gauge around a level
local function levelGauge(gr)
  Paint.disc(gr, { 0.05, 0.06, 0.08 }, { 0.02, 0.025, 0.035 })
  Paint.arc(gr, 2, 0.6, TAU - 0.6, C.line, 0.9)
  Paint.ticks(24, gr - 3.6, gr - 2, 25, C.white, 0.35)
end

local LEVEL, LOW = { 14, 9, classic = { "small" } }, { 10, 9, classic = { "small" } }
-- One of the team, h px high: with both values, or only its level when it is low
local function member(m, x, y, w, h)
  local small, tiny, full = App.fonts.small, App.fonts.tiny, h >= 40
  local r = full and 17 or 11
  box("ts.member", x + r, y, w - r, h - 3, 3, 1, memberGround)
  local my = y + (h - 3) / 2
  face(m, x + r + 2, my, r, full and C.orange or C.line, full and "on" or "off")
  local gr = full and 15 or 10 -- the level in a gauge
  local gx = x + w - gr - 6
  local gauge = picture("ts.level" .. gr, 2 * gr + 8, 2 * gr + 8, levelGauge, gr)
  put(gauge, gx, my)
  local lv = tostring(m.level)
  local level = Paint.fitting(lv, 2 * gr - 4, Paint.TECH, full and LEVEL or LOW)
  if full then
    lg.setFont(tiny)
    set(C.grey)
    lg.printf((T("lv", "")):gsub("%s+$", ""), gx - 20, my - 12, 40, "center")
    Paint.print(lv, gx - level:getWidth(lv) / 2, my - 4, level, C.white)
  else
    Paint.line(lv, gx, my, "center", level, C.white)
  end
  local tx = x + 2 * r + 12
  local tw = gx - gr - 8 - tx
  local name, f = Layout.fit(m.name, tw, full and Paint.font(Paint.BOLD, 11, "small") or small, tiny)
  if not full then return G.text(name, tx, Layout.middle(y, h - 3, f), nil, f) end
  G.text(name, tx, y + 1, nil, f)
  for i = 1, 2 do
    local word, n, most, colour = "stat.sp", m.sp, m.stats.sp, C.white
    if i == 1 then
      word, n, most, colour = "stat.hp", m.hp, m.stats.hp, C.amber
    end
    local yy = y + 5 + i * 12
    local s = ("%d / %d"):format(n, most)
    G.text(T(word), tx, yy - 1, C.grey, tiny)
    G.text(s, tx + tw - tiny:getWidth(s), yy - 1, nil, tiny)
    bar(tx, yy + 9, tw, n / math.max(1, most), colour, 1.6)
  end
end

-- The wheel of n commands: dark glass, a sweep of light that ends at the chosen one, small rings in the middle
local function sweep(r)
  local v, n, long = {}, 90, 3.6
  for i = 0, n do
    local a, k = -i / n * long, (1 - i / n) ^ 1.6
    local from, to = r - (5 + 20 * k) * 0.7, r + (5 + 20 * k) * 0.45
    v[#v + 1] = { math.cos(a) * from, math.sin(a) * from, 0, 0, 1, 0.42, 0.02, 0 }
    v[#v + 1] = { math.cos(a) * to, math.sin(a) * to, 0, 0, 1, 0.72 + 0.2 * k, 0.15, 0.85 * k }
  end
  lg.setColor(1, 1, 1)
  lg.draw(lg.newMesh(v, "strip", "static"))
end
local shownAt
-- The disc of the main page
local function mainDisc(r)
  Paint.disc(r + 26, { 0.02, 0.025, 0.04, 0.9 }, { 0.02, 0.025, 0.04, 0.45 })
  Paint.arc(r, 24, 0, TAU, { 0.1, 0.11, 0.14 }, 0.9)
  Paint.arc(r + 13, 0.8, 0, TAU, C.line, 0.7)
  Paint.arc(r - 13, 0.8, 0, TAU, C.line, 0.5)
  Paint.arc(r + 26, 0.8, 0, TAU, C.line, 0.6)
  Paint.ticks(120, r + 20, r + 24, 5, C.line, 0.6)
  for i, k in ipairs({ 0.42, 0.33, 0.22 }) do
    Paint.lit(r * k, 1.4, 0, TAU, i == 2 and C.white or C.amber, C.orange)
  end
  Paint.disc(r * 0.16, { 1, 0.9, 0.6 }, { 1, 0.5, 0.1 })
end

-- Three arcs that turn around it
local function mainOrbit(r)
  for i = 0, 2 do
    Paint.arc(r + 30, 1.2, i * TAU / 3, i * TAU / 3 + 1.2, C.amber, 0.8)
  end
end

-- One of the commands
local function sign(on, name)
  if on then
    Paint.disc(18, { 1, 0.72, 0.15 }, { 1, 0.45, 0.05 })
    Paint.lit(18, 1.8, 0, TAU, C.white, C.amber)
  else
    Paint.disc(14, { 0.16, 0.18, 0.22 }, { 0.06, 0.07, 0.1 })
    Paint.arc(14, 1, 0, TAU, C.line, 0.9)
  end
  set(C.white)
  if on then lg.scale(1.2) end
  glyph[name]()
end

local SIGN = { 9, 8, 7, classic = { "tiny" } }
function M.main(self, signs, hints)
  local W, H, st, small, tiny = View.w, View.h, App.state, App.fonts.small, App.fonts.tiny
  M.background(self.t)
  local half = math.floor(W * 0.47)
  told = { words = "", keys = { { key = Input.tell("primary"), word = T("key.choose"), action = "primary" } } }
  local hint = self.note or T(hints[self.at])
  self.backRect = M.footer()
  local wide = backWidth() + keysWidth({ { key = Input.tell("primary"), word = T("key.choose") } }) + 50
  local words, hf = Layout.fit(hint, W - 24 - wide, small, tiny)
  G.text(words, 22, Layout.middle(H - 26, 22, hf), self.note and U.skin.note or nil, hf)
  fill(13, H - 17, 2, 2, C.white, 0.7)
  fill(16, H - 14, 1.4, 1.4, C.white, 0.7)

  banner(T(signs[self.at]), 14, 10, half - 20)
  local r = math.min(half / 2 - 34, (H - 150) / 2)
  local cx, cy = half / 2 + 2, 50 + (H - 84) / 2
  local size = 2 * r + 80
  local disc = picture("ts.disc", size, size, mainDisc, r)
  put(disc, cx, cy)
  local function angle(i) return -TAU / 4 + (i - 1) * TAU / #signs end
  local to = angle(self.at) -- the light runs after the choice on the shorter way
  shownAt = shownAt or to
  local by = (to - shownAt + math.pi) % TAU - math.pi
  shownAt = shownAt + by * math.min(1, love.timer.getDelta() * 12)
  put(picture("ts.sweep", size, size, sweep, r), cx, cy, shownAt)
  local orbit = picture("ts.orbit", size, size, mainOrbit, r)
  put(orbit, cx, cy, self.t * 0.2)
  self.signRects = Reuse.clear(self.signRects)
  for i, s in ipairs(signs) do
    local a, on = angle(i), i == self.at
    local x, y = cx + math.cos(a) * r, cy + math.sin(a) * r
    local name = s:match("%w+$")
    local button = picture("ts.sign" .. name .. (on and "on" or ""), 52, 52, sign, on, name)
    put(button, x, y, nil, 1)
    if not on then Paint.label(T(s), x, y + 20, 66, Paint.BOLD, SIGN, C.white, C.dark) end
    Reuse.box(self.signRects, x - 24, y - 18, 48, 42)
  end

  -- the team, and the rest of it below; the money above
  local x, w = half + 6, W - half - 18
  local money = tostring(st.money or 0) .. " " .. T("menu.bit")
  if not (App.content.farm and App.content.farm.music) then
    money = tostring(st.food or 0) .. " " .. T("menu.kg") .. "   " .. money
  end
  local f = Paint.font(Paint.BOLD, 11, "small")
  G.text(money, x + w - f:getWidth(money), 8, nil, f)
  if self.place and self.place ~= "" then
    local where, pf = Layout.fit(self.place, w - f:getWidth(money) - 16, small, tiny)
    G.text(where, x + 4, 9, U.skin.title, pf)
  end
  fill(x, 25, w, 0.8, C.line, 0.7)
  fill(x, 24.6, 30, 1.6, C.amber)
  self.teamRects = Reuse.clear(self.teamRects)
  local tall = math.min(52, math.floor((H - 26 - 30 - 22 - 3 * 30) / 3))
  local y = 30
  for _, m in ipairs(st.party) do
    Reuse.box(self.teamRects, x, y, w, tall - 3).m = m
    member(m, x, y, w, tall)
    y = y + tall
  end
  if #st.reserve > 0 then
    fill(x, y + 2, w, 13, { 0.17, 0.18, 0.2, 0.95 })
    G.text(T("menu.reserve"), x + 6, Layout.middle(y + 2, 13, tiny), U.skin.title, tiny)
    y = y + 19
    for _, m in ipairs(st.reserve) do
      Reuse.box(self.teamRects, x, y, w, 27).m = m
      member(m, x, y, w, 30)
      y = y + 30
    end
  end
end

-- The battle ------------------------------------------------------------------
local B, WHEEL = M.battle, U.wheel
local Center = require("data.ui.battle").wheel.center
local Classic = require("src.ui.battle.wheel")
local Pieces = require("src.ui.battle.pieces")
local Portrait = require("src.ui.battle.portrait")

-- Four pieces of a ring around a glowing disc
B.wheel = {}
function B.wheel.at(buttons, x, y)
  local d = math.sqrt(x * x + y * y)
  if d <= WHEEL.inner then return Center end
  if d > WHEEL.outer + 6 then return nil end
  for _, b in ipairs(buttons) do
    local off = (math.atan2(y, x) - math.rad(b.angle) + math.pi) % TAU - math.pi
    if math.abs(off) <= TAU / 8 then return b end
  end
end
local PART = TAU / 8 - 0.045
local function sector(on)
  local a, b = WHEEL.inner, WHEEL.outer
  if on then
    for i = 5, 1, -1 do
      Paint.sector(a - i * 0.4, b + i, -PART - i * 0.012, PART + i * 0.012, { 1, 0.4, 0, 0.08 }, { 1, 0.5, 0.05, 0.12 })
    end
    Paint.sector(a, b, -PART, PART, { 1, 0.62, 0.08, 0.98 }, { 0.93, 0.36, 0.02, 0.98 })
    Paint.arc(b - 1, 2, -PART, PART, { 1, 0.93, 0.6 })
  else
    Paint.sector(a, b, -PART, PART, { 0.05, 0.055, 0.075, 0.9 }, { 0.13, 0.14, 0.17, 0.88 })
    Paint.arc(b - 1, 1.2, -PART, PART, C.line, 0.9)
  end
  Paint.arc(a + 2.5, 0.7, -PART, PART, C.white, 0.35)
end

-- What lies still below the wheel
local function wheelGround()
  Paint.disc(WHEEL.orbit, { 0, 0, 0, 0.55 }, { 0, 0, 0, 0 })
  Paint.arc(WHEEL.outer + 6, 0.8, 0, TAU, C.white, 0.4)
  Paint.arc(WHEEL.orbit - 2, 0.7, 0, TAU, C.white, 0.22)
  Paint.ticks(90, WHEEL.outer + 8, WHEEL.outer + 11, 6, C.white, 0.35)
  for i = 0, 3 do
    Paint.arc(WHEEL.outer + 3.5, 1.8, i * TAU / 4 + 0.08, (i + 1) * TAU / 4 - 0.08, C.amber, 0.9)
  end
end

-- What turns around it
local function wheelLines()
  for i = 0, 2 do
    Paint.arc(WHEEL.orbit - 2, 1.8, i * TAU / 3, i * TAU / 3 + 0.7, C.amber, 0.9)
  end
  for i = 0, 2 do
    local a = i * TAU / 3 + 0.78
    set(C.white, 0.9)
    lg.circle("fill", math.cos(a) * (WHEEL.orbit - 2), math.sin(a) * (WHEEL.orbit - 2), 1.4)
  end
end

-- Its middle
local function wheelMiddle(middle)
  if middle then
    for i = 6, 1, -1 do
      Paint.disc(WHEEL.disc + i * 1.6, { 1, 0.5, 0.05, 0.08 }, { 1, 0.4, 0, 0.08 })
    end
  end
  Paint.disc(WHEEL.disc + 2.5, C.dark, C.dark)
  if middle then
    Paint.disc(WHEEL.disc, { 1, 0.78, 0.2 }, { 0.95, 0.36, 0.02 })
  else
    Paint.disc(WHEEL.disc, { 0.62, 0.34, 0.06 }, { 0.3, 0.13, 0.02 })
  end
  Paint.arc(WHEEL.disc, 1.4, 0, TAU, middle and { 1, 0.95, 0.7 } or C.amber, 0.95)
  Paint.arc(WHEEL.disc - 4, 0.6, 0, TAU, C.white, 0.5)
end

local MIDDLE = { 15, 13.5, 12, 11, 10, 9, classic = { "small", "tiny" } }
local EMBER, GLOW = { 0.35, 0.1, 0 }, { 0.4, 0.13, 0 } -- edges of letters on orange
local there = {} -- the plate at each angle
function B.wheel.draw(cx, cy, buttons, choice, active, t)
  local alpha, size = active and 1 or 0.4, 2 * WHEEL.orbit + 24
  local pulse = 0.85 + 0.15 * math.sin(t * 5)
  local wheel = picture("ts.wheel", size, size, wheelGround)
  put(wheel, cx, cy, 0, alpha)
  local lines = picture("ts.lines", size, size, wheelLines)
  put(lines, cx, cy, active and t * 0.35 or 0, alpha)
  for a in pairs(there) do
    there[a] = nil
  end
  for _, b in ipairs(buttons) do
    there[b.angle] = b
  end
  for i = 0, 3 do
    local a = i * 90 - 90
    local b = there[a]
    local on = active and b and choice == b.id
    local quarter = picture(on and "ts.sector.on" or "ts.sector", size, size, sector, on)
    put(quarter, cx, cy, math.rad(a), alpha * (b and 1 or 0.4) * (on and pulse or 1))
  end
  for _, b in ipairs(buttons) do
    local on = active and choice == b.id
    local a = math.rad(b.angle)
    local far = (WHEEL.inner + WHEEL.outer) / 2 + 1
    local x, y, side = cx + math.cos(a) * far, cy + math.sin(a) * far, b.angle % 180 == 0
    local ly, edge = y - (Classic.hinted(b) and 4 or 0), on and GLOW or C.dark
    Paint.label(T(b.label), x, ly, side and 42 or 58, Paint.BOLD, WHEEL.letters, C.white, edge, alpha)
    Classic.hint(b, x, y + 7, on and C.white or C.cream, alpha, 3)
  end
  local middle = active and not choice
  local core = picture(middle and "ts.middle.on" or "ts.middle", size, size, wheelMiddle, middle)
  put(core, cx, cy, 0, alpha * (middle and pulse or 1))
  local hint = Classic.hinted(Center)
  local wide = 2 * WHEEL.inner + 2
  Paint.label(T(Center.label), cx, cy - (hint and 3 or 0), wide, Paint.BOLD, MIDDLE, C.white, EMBER, alpha)
  Classic.hint(Center, cx, cy + 9, C.white, alpha, 4)
end

-- Always below each other at the lower right, the lower ones a little further left
local function stackAt(n)
  local K, out = U.cards, {}
  for i = 1, n do
    local y = View.h - 8 - (n - i + 1) * (K.height + K.gap) + K.gap
    out[i] = { View.w - K.width - 8 - Pieces.corner() - (i - 1) * K.lean, y, K.width, K.height }
  end
  return out
end

function B.cards(n) return stackAt(n), true end

-- The card of a fighter
local function fighterGround(bw, bh, active)
  local p = Paint.slant(bw, bh, U.cards.lean)
  if active then
    Paint.halo(p, 4, 2, C.orange, 0.1)
    Paint.shaded(p, { 1, 0.55, 0.06, 0.97 }, { 0.72, 0.26, 0.01, 0.97 })
    Paint.outline(p, 1.2, { 1, 0.9, 0.55 })
  else
    Paint.shaded(p, { 0.1, 0.11, 0.14, 0.92 }, { 0.035, 0.04, 0.055, 0.94 })
    Paint.outline(p, 0.8, C.line, 0.8)
  end
  fill(-bw / 2 + U.cards.lean + 1, -bh / 2, 22, 1.8, active and C.white or C.amber)
end

local NAME, NUMBER = { 10, 9, 8, 7, classic = { "small", "tiny" } }, { 9, 8, 7, classic = { "tiny" } }
local YELLOW = { 1, 0.95, 0.55 }
function B.card(m, r, active)
  local x, y, w, h = r[1], r[2], r[3], r[4]
  box(active and "ts.card.on" or "ts.card.off", x, y, w, h, 6, 1, fighterGround, active)
  G.digimon(App.content, m.id, x + 20, y + h - 4, 27, true, m.hp > 0 and 1 or 0.3)
  local tx, tw = x + 38, w - 45
  local edge = active and EMBER or C.dark
  local num = Paint.fitting("0", 20, Paint.BOLD, NUMBER)
  local lv = T("lv", m.level)
  local f = Paint.fitting(m.name, tw - num:getWidth(lv) - 5, Paint.BOLD, NAME)
  Paint.line((Layout.fit(m.name, tw - num:getWidth(lv) - 5, f)), tx + 2, y + 8.5, "left", f, C.white, edge, 1, 0.8)
  Paint.line(lv, tx + tw, y + 8.5, "right", num, active and C.white or C.cream, edge, 1, 0.6)
  local hp = Gauge.share(m, "hp")
  for i = 1, 2 do
    local n, part, colour = m.sp or 0, Gauge.share(m, "sp"), C.white
    if i == 1 then
      n, part, colour = m.hp, hp, hp > 0.25 and (active and YELLOW or C.amber) or C.danger
    end
    local yy, s = y + 11 + i * 10, tostring(n)
    fill(tx, yy - 2, tw - 26, 4, C.dark, 0.75)
    bar(tx + 0.5, yy - 1.5, tw - 27, part, colour, 3)
    Paint.line(s, tx + tw, yy, "right", num, C.white, edge, 1, 0.6)
  end
end

-- A plate of the page "Relief Digimon", see src/ui/battle/pieces.lua: dark, a chosen one orange
local function placeGround(bw, bh, on, empty)
  local p = Paint.rect(bw, bh)
  if on then
    Paint.halo(p, 4, 2, C.orange, 0.1)
    Paint.shaded(p, { 1, 0.55, 0.06, 0.97 }, { 0.72, 0.26, 0.01, 0.97 })
    Paint.outline(p, 1.2, { 1, 0.9, 0.55 })
  else
    Paint.shaded(p, { 0.1, 0.11, 0.14, empty and 0.5 or 0.95 }, { 0.035, 0.04, 0.055, empty and 0.6 or 0.97 })
    Paint.outline(p, 0.8, C.line, empty and 0.5 or 0.8)
  end
  fill(-bw / 2, -bh / 2, 22, 1.8, on and C.white or C.amber, empty and not on and 0.5 or 1)
end
local function placeDisc(on)
  Paint.disc(20.5, C.dark, C.dark)
  Paint.disc(19, { 0.3, 0.2, 0.05 }, { 0.04, 0.04, 0.05 })
  Paint.lit(19, 1.6, 0, TAU, on and C.white or C.amber, C.amber)
end
function B.place(m, r, on)
  local x, y, w, h = r[1], r[2], r[3], r[4]
  local kind = m and "ts.place" or "ts.place.empty"
  box(kind, x, y, w, h, 8, 1, placeGround, false, not m)
  if on > 0 then box(kind .. ".on", x, y, w, h, 8, on, placeGround, true, not m) end
  if not m then return end
  local cx, edge = x + w / 2, on > 0 and EMBER or C.dark
  put(picture(on > 0 and "ts.disc.on" or "ts.disc", 60, 60, placeDisc, on > 0), cx, y + 23)
  Portrait.draw(m, cx, y + 23)
  local num, lv = Paint.fitting("0", 20, Paint.BOLD, NUMBER), T("lv", m.level)
  Paint.line(lv, x + w - 4, y + 9, "right", num, on > 0 and C.white or C.cream, edge, 1, 0.6)
  local f = Paint.fitting(m.name, w - 8, Paint.BOLD, NAME)
  Paint.line((Layout.fit(m.name, w - 8, f)), cx, y + 49, "center", f, C.white, edge, 1, 0.8)
  local hp = Gauge.share(m, "hp")
  for i = 1, 2 do
    local n, part, colour = m.sp or 0, Gauge.share(m, "sp"), C.white
    if i == 1 then
      n, part, colour = m.hp, hp, hp > 0.25 and (on > 0 and YELLOW or C.amber) or C.danger
    end
    local yy = y + 50 + i * 9
    fill(x + 5, yy - 2, w - 34, 4, C.dark, 0.75)
    bar(x + 5.5, yy - 1.5, w - 35, part, colour, 3)
    Paint.line(tostring(n), x + w - 4, yy, "right", num, C.white, edge, 1, 0.6)
  end
end

-- A circle of the turn order
local function turnCircle(r, c, first, foe)
  Paint.disc(r + 1.5, C.dark, C.dark)
  Paint.disc(r, foe and { 0.4, 0.06, 0.1 } or { 0.3, 0.2, 0.05 }, { 0.04, 0.04, 0.05 })
  Paint.lit(r, first and 2.2 or 1.5, 0, TAU, c, c)
  if first then
    for k = 0, 11 do
      local a = k * TAU / 12
      Paint.arc(r + 3.5, 2, a, a + 0.26, c, 0.95)
    end
  end
end

-- The x of that arc at a height of yy, far: where it ends
local function bend(yy, far)
  local R, k = U.rail, 1 - yy / far
  return View.w - 12 - R.large / 2 + R.bend * (1 - k * k) - 6
end
local stops, arc = Reuse.list(), {} -- { x, y, radius } of the circles; the points of the line

function B.railRoom(n)
  local R = U.rail
  return R.large + R.bend + 50, 30 + n * (R.small + math.max(0, R.gap)) + R.large
end

-- Circles on an arc down the right side; the one whose turn it is stands at its end, the largest
function B.rail(order)
  local R, n = U.rail, #order
  local points, y = Reuse.clear(stops), 8 + (n - 1) * (R.small + R.gap)
  local far = y + R.large
  for i = 1, n do
    local s = i == 1 and R.large or R.small
    Reuse.box(points, bend(y + s / 2, far), y + s / 2, s / 2)
    y = y - R.small - R.gap
  end
  for i = 0, 24 do
    local yy = far * i / 24
    arc[2 * i + 1], arc[2 * i + 2] = bend(yy, far), yy
  end
  lg.setLineStyle("smooth")
  set(C.dark, 0.5)
  lg.setLineWidth(4)
  lg.line(arc)
  set(C.amber, 0.85)
  lg.setLineWidth(1.2)
  lg.line(arc)
  for i = n, 1, -1 do
    local m, p = order[i], points[i]
    local r, c = p[3], order[i].enemy and C.foe or C.amber
    local kind = (i == 1 and "1" or "") .. (m.enemy and "foe" or "own")
    local circle = picture("ts.turn" .. kind, 2 * r + 20, 2 * r + 20, turnCircle, r, c, i == 1, m.enemy)
    put(circle, p[1], p[2])
    G.digimon(App.content, m.id, p[1], p[2] + r * 0.72, r * 1.5, not m.enemy)
  end
end

-- A long thin line, the name above it
function B.enemy(e, x, y, w)
  local f = Paint.fitting(e.name, w - 50, Paint.BOLD, { 11, 10, 9, classic = { "small", "tiny" } })
  Paint.print(e.name, x + 9, y, f, C.white, C.dark, 1, 1)
  set(C.foe)
  lg.circle("fill", x + 3, y + f:getHeight() / 2, 2.6)
  local lv = T("lv", e.level)
  Paint.print(lv, x + w - f:getWidth(lv), y, f, C.cream, C.dark, 1, 1)
  y = y + f:getHeight() + 2
  fill(x - 1, y - 1, w + 2, 6, C.dark, 0.8)
  local hp = Gauge.share(e, "hp")
  bar(x, y, w, hp, C.foe, 4)
  fill(x, y, w * hp, 1, C.white, 0.5)
  dots(x - 3, y - 2, w + 6, 8, 0.8)
end

function B.small(x, y, w, part)
  fill(x - 1, y - 1, w + 2, 5, C.dark, 0.85)
  bar(x, y, w, part, C.foe, 3)
  fill(x - 2.5, y - 1.5, 1, 6, C.white, 0.8)
  fill(x + w + 1.5, y - 1.5, 1, 6, C.white, 0.8)
end

function B.banner(text, x, y, w)
  slab("banner", x, y, w, 24, 0.88)
  fill(x, y, 2, 24, C.amber)
  local s, f = Layout.fit(text, w - 20, App.fonts.normal, App.fonts.small)
  G.text(s, x + 11, Layout.middle(y, 24, f), nil, f)
end

function B.frame(x, y, w, h)
  slab("frame", x, y, w, h, 0.95)
  fill(x, y - 0.6, w, 1.4, C.amber)
end

function B.chosen(x, y, w, h) M.chosen(x, y, w, h) end

return M
