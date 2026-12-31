-- The look "Cyber Sleuth": numbers and colours in data/themes/cyber.lua; what a look has: README.md beside this file.
-- The main page, the round map and the travel gate are in cyber_pages.lua.
local T = require("src.lang").text
local View = require("src.core.view")
local App = require("src.app")
local G = require("src.gfx")
local Paint = require("src.ui.paint")
local Layout = require("src.ui.layout")
local Skin = require("src.ui.skin")
local Classic = require("src.ui.battle.wheel")
local Gauge = require("src.ui.battle.gauge")
local L = require("data.ui.battle")
local Portrait = require("src.ui.battle.portrait")
local U = require("data.themes.cyber")
local C, K = U.colours, U.skin
local set, fill, box, put, picture = Paint.set, Paint.fill, Paint.box, Paint.put, Paint.picture
local lg = love and love.graphics
local TAU = 2 * math.pi
local M = { HP = U.skin.hp, battle = {} }

-- Menus -----------------------------------------------------------------------

-- Golden lines across the page, as conducting paths: level, with a step here and there
local function wire(W, y, steps, width)
  local p = { 0, y }
  for _, at in ipairs(steps) do
    p[#p + 1] = W * at[1]
    p[#p + 1] = y
    y = y + at[2]
    p[#p + 1] = W * at[1] + math.abs(at[2])
    p[#p + 1] = y
  end
  p[#p + 1] = W
  p[#p + 1] = y
  set(C.gold, 0.75)
  lg.setLineWidth(width)
  lg.line(p)
end

-- Deep blue at the left, light to the upper right, and between them the edge of a large ring
local function sky()
  local W, H = View.w, View.h
  lg.translate(-W / 2, -H / 2)
  local v = {}
  for i, c in ipairs(U.sky) do -- one colour per corner, clockwise from the upper left
    v[i] = { (i == 2 or i == 3) and W or 0, i > 2 and H or 0, 0, 0, c[1], c[2], c[3], 1 }
  end
  lg.setColor(1, 1, 1)
  lg.draw(lg.newMesh(v, "fan", "static"))
  lg.push()
  lg.translate(-W * 0.12, H * 0.5)
  local r = W * 0.62
  Paint.arc(r, 20, -1.2, 1.2, C.glow, 0.13)
  Paint.arc(r + 10, 1.4, -1.2, 1.2, C.cyan, 0.45)
  Paint.arc(r - 10, 0.8, -1.2, 1.2, C.cyan, 0.3)
  Paint.arc(r + 26, 0.8, -1.2, 1.2, C.cyan, 0.2)
  for i = 0, 4 do
    Paint.arc(r + 4, 7, -0.62 + i * 0.27, -0.48 + i * 0.27, C.cyan, 0.13)
  end
  lg.pop()
  wire(W, 48, { { 0.24, 5 }, { 0.58, -6 }, { 0.83, 4 } }, 1)
  wire(W, H - 31, { { 0.3, -4 }, { 0.52, 4 }, { 0.9, -4 } }, 1)
  fill(0, H * 0.5, W * 0.34, 2.2, C.gold, 0.5)
  fill(W * 0.34, H * 0.5 + 0.7, W * 0.66, 0.9, C.gold, 0.22)
end

function M.background(t)
  local W, H = View.w, View.h
  local ground = Paint.ground("cs.ground:" .. W .. ":" .. H, W, H, sky)
  put(ground, W / 2, H / 2)
  for i = 1, 9 do -- small squares that drift upwards
    local k = (t * (0.012 + 0.004 * (i % 3)) + i * 0.381) % 1
    local x, y, s = (i * 0.618 % 1) * W, H * (1 - k), 2 + i % 3 * 1.6
    set(i % 4 == 0 and C.gold or C.cyan, 0.55 * math.sin(k * math.pi))
    lg.setLineWidth(0.8)
    lg.rectangle(i % 2 == 0 and "line" or "fill", x, y, s, s)
  end
end

-- Large letters on a strip that fades out, with squares behind them; w: the room for it all. Returns where the squares
-- end.
function M.title(title, x, y, w)
  title = Paint.upper(title)
  local big = Paint.fitting(title, w - 70, Paint.TECH, { 23, 21, 18, 15, 12, classic = { "big", "talk", "small" } })
  local tw = big:getWidth(title)
  local long = tw + 66
  local a, b = { 0.03, 0.42, 0.72, 0.95 }, { 0.03, 0.42, 0.72, 0 }
  Paint.band(x, y, long, 28, a, b, true)
  Paint.shaded(
    { x, y + 28, x + long + 30, y + 28, x + long + 30, y + 29.4, x, y + 29.4 },
    { 0.8, 0.97, 1, 1 },
    { 0.8, 0.97, 1, 0 },
    true
  )
  set(C.white, 0.85)
  lg.setLineWidth(1.2)
  lg.line(x + 7, y + 5, x + 3, y + 5, x + 3, y + 21, x + 7, y + 21)
  local sx = x + 12 + tw + 7
  set(C.cyan, 0.9)
  lg.rectangle("line", sx, y + 5, 11, 11)
  lg.rectangle("fill", sx + 7, y + 13, 7, 7)
  fill(sx + 17, y + 11, 6, 6, { 0.55, 0.85, 1 }, 0.75)
  lg.rectangle("line", sx + 26, y + 9, 5, 5)
  fill(sx + 33, y + 13, 3.5, 3.5, C.white, 0.8)
  Paint.line(title, x + 12, y + 14, "left", big, C.white, C.night, 1, 1)
  return sx + 38
end

function M.header(title, hint, note)
  local x = M.title(title, 0, 7, View.w * 0.58) + 6
  Skin.twoLines(note or hint or "", x, 7, View.w - x - 10, 28, note and K.note)
end

function M.footer(name, c)
  local W, H, h, f = View.w, View.h, 26, App.fonts.normal
  local y = H - h
  Paint.shaded({ 0, y + 3, W, y + 3, W, H, 0, H }, { 0.03, 0.27, 0.42, 0.97 }, { 0.02, 0.13, 0.27, 0.98 })
  fill(0, y + 2.4, W, 1, { 0.6, 0.95, 1 }, 0.9)
  fill(0, y + 4, W, 9, C.white, 0.08)
  local word = Skin.back()
  local bw = f:getWidth(word) + 34
  Paint.shaded({ 0, y + 4, bw, y + 4, bw - 9, H, 0, H }, { 0.05, 0.42, 0.78 }, { 0.02, 0.17, 0.42 })
  set({ 0.6, 0.95, 1 })
  lg.polygon("fill", bw, y + 4, bw + 2, y + 4, bw - 7, H, bw - 9, H)
  G.text(word, 12, Layout.middle(y + 4, h - 4, f), nil, f)
  local text, nf = Layout.fit(name or "", W - bw - 42, f, App.fonts.small, App.fonts.tiny)
  local nw = nf:getWidth(text)
  set(C.cyan)
  lg.polygon("fill", W - nw - 26, y + 10, W - nw - 20, y + 14.5, W - nw - 26, y + 19)
  G.text(text, W - nw - 12, Layout.middle(y + 4, h - 4, nf), c, nf)
  return { 0, y, bw, h }
end

-- What lies behind a card
local function cardGround(bw, bh, c, title, kind)
  local l, t, r, b = Paint.edges(bw, bh)
  local p = Paint.cut(bw, bh, title and 1 or 6, 2)
  Paint.halo(p, 3, 2, C.glow, 0.1)
  Paint.shaded(p, Paint.mix(c.fill, { 0.12, 0.35, 0.6 }, kind == "pale" and 0 or 0.18), c.fill)
  if c.grid then
    set(c.grid)
    for gx = l + 10, r - 2, 10 do
      lg.rectangle("fill", gx, t + 2, 0.7, bh - 4)
    end
    for gy = t + 10, b - 2, 10 do
      lg.rectangle("fill", l + 2, gy, bw - 4, 0.7)
    end
  end
  Paint.outline(p, 1, c.edge, 0.85)
  if title then -- a black strip with fine stripes between two golden lines
    fill(l + 1, t + 1, bw - 2, 18, c.title)
    set(C.white, 0.05)
    lg.setLineWidth(1.5)
    for sx = l + 4, r - 16, 6 do
      lg.line(sx, t + 18, sx + 12, t + 2)
    end
    fill(l, t, bw, 1.2, C.gold)
    fill(l, t + 19, bw, 1, C.gold)
  end
  set(c.edge)
  lg.setLineWidth(2) -- stronger at two corners
  lg.line(r - 12, b, r - (title and 1 or 6), b, r, b - (title and 1 or 6), r, b - 12)
end

function M.card(kind, x, y, w, h, title, icon, rest)
  local c = K.cards[kind]
  box("cs.card." .. kind .. (title and "t" or ""), x, y, w, h, 6, 1, cardGround, c, title, kind)
  if not title then return y + 5 end
  if icon then require("src.ui.icons").draw(icon, x + 5, y + 2, 16) end
  local tx = icon and 25 or 8
  local name, f = Layout.fit(title, w - tx - 6 - (rest or 0), App.fonts.small, App.fonts.tiny)
  G.text(name, x + tx, Layout.middle(y + 2, 17, f), nil, f)
  return y + 23
end

-- Behind a tab
local function tabGround(bw, bh, on)
  local l, t, r, b = Paint.edges(bw, bh)
  local p = { l, t, r - 8, t, r, b, l, b }
  if on then
    Paint.shaded(p, { 0.05, 0.44, 0.8 }, { 0.02, 0.24, 0.54 })
  else
    Paint.shaded(p, { 0.03, 0.12, 0.27 }, { 0.02, 0.06, 0.16 })
  end
  Paint.outline(p, 1, on and C.white or C.cyan, on and 1 or 0.5)
  if on then fill(l, b - 1.6, bw, 1.6, C.gold) end
end

function M.tab(text, x, y, w, h, on)
  box("cs.tab" .. (on and "1" or "0"), x, y, w, h, 5, 1, tabGround, on)
  local f = App.fonts.small
  if f:getWidth(text) > w - 12 then f = App.fonts.tiny end
  G.text(text, x + (w - 4 - f:getWidth(text)) / 2, Layout.middle(y, h, f), on and C.white or { 0.75, 0.88, 0.96 }, f)
end

-- Behind a button
local function buttonGround(bw, bh, on)
  local p = Paint.slant(bw, bh, math.min(6, bw / 6))
  Paint.halo(p, 3, 2, on and C.gold or C.glow, 0.12)
  if on then
    Paint.shaded(p, { 0.68, 0.42, 0.02 }, { 0.4, 0.2, 0 })
  else
    Paint.shaded(p, { 0.05, 0.36, 0.7 }, { 0.02, 0.15, 0.38 })
  end
  Paint.outline(p, 1.2, on and C.gold or C.cyan)
end

function M.button(text, x, y, w, on)
  box("cs.button" .. (on and "1" or "0"), x, y, w, 22, 6, 1, buttonGround, on)
  local f
  text, f = Layout.fit(text, w - 10, App.fonts.normal, App.fonts.small, App.fonts.tiny)
  G.text(text, Layout.centred(text, f, x, w), Layout.middle(y, 22, f), nil, f)
end

-- Light blue that fades to the right, between two bright lines
function M.chosen(x, y, w, h, faint)
  local a, c = faint and 0.5 or 1, K.chosen
  if h > 40 then -- a whole card: with the corners of M.panel
    return box("cs.chosen", x, y, w, h, 6, a, function(bw, bh)
      local p = Paint.cut(bw, bh, 7, 2)
      Paint.halo(p, 3, 2, C.cyan, 0.14)
      Paint.shaded(p, c, { c[1] * 0.4, c[2] * 0.4, c[3] * 0.6 })
      Paint.outline(p, 1.6, K.chosenEdge)
    end)
  end
  Paint.band(x, y, w, h, { c[1], c[2], c[3], a }, { c[1] * 0.6, c[2] * 0.6, c[3] * 0.7, a * 0.95 }, true)
  local e = K.chosenEdge
  fill(x, y, w, 0.9, e, a)
  fill(x, y + h - 0.9, w, 0.9, e, a)
  fill(x, y, 2.4, h, e, a)
  fill(x + w - 1, y, 1, h, e, a)
end

-- Behind a panel
local function panelGround(bw, bh, a)
  local p = Paint.cut(bw, bh, 7, 2)
  Paint.halo(p, 3, 2, C.glow, 0.1 * a)
  Paint.shaded(p, { 0.03, 0.14, 0.32, a }, { 0.01, 0.045, 0.13, a })
  Paint.outline(p, 1, C.cyan, 0.9 * a)
  fill(-bw / 2 + 8, -bh / 2 - 0.6, math.min(28, bw / 3), 1.5, C.gold, a)
end

local function panel(name, x, y, w, h, a)
  a = Paint.glass(a)
  box("cs." .. name, x, y, w, h, 6, 1, panelGround, a)
end

function M.popup(x, y, w, h)
  panel("popup", x, y, w, h, 1)
  return y + 5
end

function M.panel(x, y, w, h, a) panel("panel" .. math.floor(a * 20 + 0.5), x, y, w, h, a) end

-- The battle ------------------------------------------------------------------
local B, W = M.battle, L.wheel
B.wheel = { at = Classic.at }

-- The plate behind the word of a button
local function plate(button, on)
  local w, h = W.plate.w - 1, W.plate.h + 1
  if button.id == "run" then -- dark, with letters in green, as "Escape"
    local function shape(i) return Paint.slant(w - 4, h - 4, -7, i) end
    Paint.halo(shape(0), 3, 2, C.glow, on and 0.25 or 0.1)
    Paint.shaded(shape(0), on and { 0.1, 0.42, 0.42 } or C.black[1], on and { 0.03, 0.2, 0.22 } or C.black[2])
    Paint.outline(shape(0), 1.8, on and C.white or C.green)
    Paint.outline(shape(3), 0.6, C.green, 0.6)
    return
  end
  local p, q = Paint.cut(w, h, 4, 6), Paint.cut(w - 9, h - 8, 3, 5)
  Paint.halo(p, 4, 2, C.glow, on and 0.24 or 0.11)
  Paint.shaded(p, { 0.5, 0.93, 1, 0.92 }, { 0.1, 0.5, 0.85, 0.85 })
  Paint.outline(p, 1.1, on and C.white or { 0.72, 0.97, 1 })
  local c = on and C.hot or C.plate
  Paint.shaded(q, c[1], c[2])
  Paint.outline(q, 0.9, on and C.white or { 0.75, 0.97, 1 }, 0.9)
  local l, t, r, b = Paint.edges(w, h)
  set(C.white, 0.95) -- a tab at the upper left, a small square at the lower right
  -- stylua: ignore
  lg.polygon(
    "fill", l + 1, t + 3,  l + 4, t + 0.8,  l + 17, t + 0.8,  l + 14, t + 3,
    l + 3.4, t + 3,  l + 3.4, t + 11,  l + 1, t + 13
  )
  lg.rectangle("fill", r - 4, b - 1, 3, 3)
end

local function base()
  local r = W.radius + 4
  Paint.disc(W.outer + 12, { 0, 0.12, 0.42, 0.75 }, { 0, 0.12, 0.42, 0 })
  Paint.arc(r + 11, 9, 0, TAU, { 0.05, 0.3, 0.9 }, 0.5)
  Paint.arc(r + 16, 0.8, 0, TAU, C.cyan, 0.7)
  Paint.disc(r, C.glass[1], C.glass[2])
  lg.setLineWidth(0.6) -- a net on the dark glass, and circles that lie off the middle
  for i = -5, 5 do
    local k = i * 7
    local half = math.sqrt(math.max(0, r * r - k * k))
    set(C.cyan, 0.13)
    lg.line(k, -half, k, half)
    lg.line(-half, k, half, k)
  end
  for i = 1, 4 do
    lg.push()
    lg.translate(3, 3)
    Paint.arc(r * (0.2 + i * 0.14), i % 2 == 0 and 2 or 0.9, i, i + 4.4, C.cyan, 0.4)
    lg.pop()
  end
end

local function ring(on) -- one white band with notches
  local r = W.radius + 5
  Paint.arc(r, 8, 0, TAU, C.night, 0.7)
  for i = 0, 5 do
    local a = i * TAU / 6
    Paint.lit(r, 5.5, a + 0.02, a + 0.8, C.white, on and C.cyan or C.glow)
    Paint.arc(r + 1, 3.4, a + 0.8, a + TAU / 6 + 0.02, { 0.75, 0.93, 1 })
    lg.push()
    lg.rotate(a + 0.41)
    set({ 0.25, 0.55, 0.85 })
    lg.polygon("fill", r - 3, -4, r - 0.6, 0, r - 3, 4)
    lg.pop()
  end
  Paint.arc(r - 5, 0.8, 0, TAU, C.cyan, 0.8)
end

local function orbit()
  for i = 0, 2 do
    local a = i * TAU / 3
    Paint.arc(W.outer + 1, 6, a, a + 1.1, { 0.1, 0.45, 1 }, 0.45)
    Paint.arc(W.outer + 5, 0.9, a, a + 1.5, C.cyan, 0.8)
    Paint.arc(W.outer - 3, 1.6, a + 1.3, a + 1.9, { 0.6, 0.95, 1 }, 0.8)
  end
  Paint.ticks(72, W.outer + 6, W.outer + 8, 6, C.cyan, 0.5)
end
local out, last = {}, 0
local WORD, MIDDLE =
  { 13, 12, 11, 10, 9, 8, classic = { "small", "tiny" } }, { 23, 20, 18, 16, 14, 12, classic = { "talk", "small" } }
local MIDDLE_EDGE = { 0.02, 0.2, 0.5 }
function B.wheel.draw(cx, cy, buttons, choice, active, t)
  local dt = Layout.clamp(t - last, 0, 0.1)
  last = t
  local alpha, size, p = active and 1 or 0.4, 2 * (W.outer + 14), W.plate
  local pulse, middle = 0.85 + 0.15 * math.sin(t * 5), active and not choice
  put(picture("cs.wheel", size, size, base), cx, cy, 0, alpha)
  put(picture("cs.orbit", size, size, orbit), cx, cy, active and -t * 0.25 or 0, alpha)
  local band = picture("cs.ring" .. (middle and "1" or "0"), size, size, ring, middle)
  put(band, cx, cy, active and t * 0.2 or 0, alpha * (middle and pulse or 1))
  for _, b in ipairs(buttons) do -- a white arrow on the ring towards the chosen one
    if active and choice == b.id then
      local a, r = math.rad(b.angle), W.radius + 7
      lg.push()
      lg.translate(cx, cy)
      lg.rotate(a)
      set(C.white, pulse)
      lg.polygon("fill", r + 13, 0, r - 1, -7, r - 1, 7)
      lg.pop()
    end
  end
  for _, b in ipairs(buttons) do
    local on = active and choice == b.id
    out[b.id] = Layout.clamp((out[b.id] or 0) + (on and dt or -dt) / p.time, 0, 1)
    local x, y = Classic.spot(b, out[b.id])
    x, y = cx + x, cy + y
    local ground = picture("cs.plate" .. b.id .. (on and "1" or "0"), p.w + 26, p.h + 26, plate, b, on)
    put(ground, x, y, 0, alpha)
    Paint.label(
      T(b.label),
      x,
      y - Classic.lift(b, View.sharp and 3 or 5),
      p.w - 6,
      Paint.BOLD,
      WORD,
      b.id == "run" and not on and C.green or C.white,
      C.night,
      alpha
    )
    Classic.hint(b, x, y + (View.sharp and 8 or 5.5), on and C.white or C.hint, alpha, 7)
  end
  local hint = Classic.hinted(W.center)
  Paint.label(
    T(W.center.label),
    cx,
    cy - (hint and 3 or 0),
    2 * W.reach[1] - p.w - 2,
    Paint.BOLD,
    MIDDLE,
    C.white,
    MIDDLE_EDGE,
    alpha
  )
  Classic.hint(W.center, cx, cy + 13, middle and C.white or C.hint, alpha, 5)
end

local SHINE = { 0.45, 0.4 }
local function bar(x, y, w, h, part, c) Paint.bar(x, y, w, h, part, c, C.night, SHINE) end

-- The strip of a fighter
local function memberGround(bw, bh, active)
  local l, t, right, b = Paint.edges(bw, bh)
  local p = Paint.cut(bw, bh, 2, 6)
  Paint.halo(p, 3, 2.2, active and C.cyan or C.glow, active and 0.2 or 0.08)
  if active then
    Paint.shaded(p, { 0.05, 0.5, 0.72, 0.94 }, { 0.02, 0.27, 0.5, 0.94 })
  else
    Paint.shaded(p, { 0.03, 0.22, 0.55, 0.88 }, { 0.02, 0.1, 0.34, 0.9 })
  end
  set({ 0.01, 0.04, 0.13, 0.92 })
  lg.polygon("fill", l + 1, t + 1, right - 6, t + 1, right - 1, t + 6, right - 1, t + 15, l + 1, t + 15)
  fill(l, t + 15, bw, 0.9, C.cyan, 0.9)
  Paint.outline(p, 1.2, active and C.white or C.cyan)
  -- a frame around the level, a line below each value
  Paint.outline(
    { l + 3, t + 18, l + 49, t + 18, l + 49, b - 7, l + 44, b - 2.5, l + 8, b - 2.5, l + 3, b - 7 },
    0.8,
    C.cyan,
    0.55
  )
  set(C.cyan, 0.35)
  for i = 0, 1 do
    lg.rectangle("fill", l + 52, b - 11.5 + i * 10, bw - 56, 0.7)
  end
end

-- The disc behind its picture
local function disc(active)
  Paint.disc(15, { 0.05, 0.4, 0.7 }, { 0.01, 0.07, 0.2 })
  Paint.lit(15, 1.8, 0, TAU, active and C.white or C.cyan, C.glow)
end

local NAME, LITTLE = { 10, 9, 8, 7, classic = { "small", "tiny" } }, { 7.5, classic = { "tiny" } }
local NUMBER, LEVEL = { 10, classic = { "tiny" } }, { 14, 12, 10, classic = { "small" } }
local LEVEL_EDGE = { 0.01, 0.1, 0.3 }
-- A strip with the name behind the picture, below it the large level and both bars
function B.card(m, r, active)
  local x, y, w, h = r[1], r[2] - (active and 4 or 0), r[3], r[4]
  box("cs.member" .. (active and "1" or "0"), x, y, w, h, 7, 1, memberGround, active)
  local badge = picture("cs.badge" .. (active and "1" or "0"), 50, 50, disc, active)
  put(badge, x + 14, y + 14)
  G.digimon(App.content, m.id, x + 14, y + 25, 23, true, m.hp > 0 and 1 or 0.3)
  local tx = x + 33
  local f = Paint.fitting(m.name, w - 39, Paint.BOLD, NAME)
  Paint.line((Layout.fit(m.name, w - 39, f)), tx, y + 8, "left", f, C.white, C.night, 1, 0.7)
  local tiny = Paint.fitting("0", 20, Paint.BOLD, LITTLE)
  local num = Paint.fitting("0", 20, Paint.TECH, NUMBER)
  local big = Paint.fitting(tostring(m.level), 24, Paint.TECH, LEVEL)
  local lv = tostring(m.level)
  local lw = big:getWidth(lv)
  Paint.line(lv, x + 47 - lw, y + 27.5, "left", big, C.white, LEVEL_EDGE, 1, 1)
  if lw < 24 then
    local s = T("lv", ""):gsub("%s+$", "")
    Paint.line(s, x + 45 - lw, y + 30, "right", tiny, C.hint)
  end
  local bx = x + 52
  local room = math.max(20, num:getWidth(tostring(math.max(m.hp, m.sp or 0))))
  local hp = Gauge.share(m, "hp")
  for i = 1, 2 do
    local yy, s = y + 11.5 + i * 10, tostring(i == 1 and m.hp or i == 2 and m.sp or 0)
    Paint.line(T(i == 1 and "stat.hp" or "stat.sp"), bx, yy, "left", tiny, C.hint)
    local part, colour = Gauge.share(m, "sp"), K.mp
    if i == 1 then
      part, colour = hp, hp > 0.25 and K.hp or C.danger
    end
    bar(bx + 15, yy - 2, w - 52 - 15 - 8 - room, 4, part, colour)
    Paint.line(s, x + w - 5, yy, "right", num, C.white, C.night, 1, 0.7)
  end
end

-- A plate of the page "Relief Digimon", see src/ui/battle/pieces.lua: the portrait on its disc, below it the strip with
-- the name
local function placeGround(bw, bh, on, empty)
  local l, t, r, b = Paint.edges(bw, bh)
  local p = Paint.cut(bw, bh, 3, 7)
  Paint.halo(p, 3, 2.2, on and C.cyan or C.glow, on and 0.2 or 0.08)
  if on then
    Paint.shaded(p, { 0.05, 0.5, 0.72, 0.96 }, { 0.02, 0.27, 0.5, 0.96 })
  elseif empty then
    Paint.shaded(p, { 0.02, 0.1, 0.28, 0.6 }, { 0.01, 0.05, 0.16, 0.7 })
  else
    Paint.shaded(p, { 0.03, 0.22, 0.55, 0.92 }, { 0.02, 0.1, 0.34, 0.94 })
  end
  if not empty then
    fill(l + 1, t + 41, bw - 2, 13, { 0.01, 0.04, 0.13, 0.92 })
    fill(l, t + 54, bw, 0.9, C.cyan, 0.9)
  end
  Paint.outline(p, on and 1.8 or 1.2, on and C.white or C.cyan, empty and not on and 0.5 or 1)
  set(C.cyan, 0.9) -- a tab at the upper left
  lg.polygon("fill", l + 3, t + 3, l + 16, t + 3, l + 13, t + 5, l + 5, t + 5, l + 5, t + 12, l + 3, t + 14)
end
local function placeDisc(on)
  Paint.disc(19, { 0.05, 0.4, 0.7 }, { 0.01, 0.07, 0.2 })
  Paint.lit(19, 1.8, 0, TAU, on and C.white or C.cyan, C.glow)
end
function B.place(m, r, on)
  local x, y, w, h = r[1], r[2], r[3], r[4]
  local kind = m and "cs.place" or "cs.place.empty"
  box(kind, x, y, w, h, 7, 1, placeGround, false, not m)
  if on > 0 then box(kind .. ".on", x, y, w, h, 7, on, placeGround, true, not m) end
  if not m then return end
  local cx = x + w / 2
  put(picture(on > 0 and "cs.disc.on" or "cs.disc", 56, 56, placeDisc, on > 0), cx, y + 22)
  Portrait.draw(m, cx, y + 22)
  local tiny, num = Paint.fitting("0", 20, Paint.BOLD, LITTLE), Paint.fitting("0", 20, Paint.TECH, NUMBER)
  Paint.line(tostring(m.level), x + w - 5, y + 11, "right", num, C.white, LEVEL_EDGE, 1, 1)
  local f = Paint.fitting(m.name, w - 10, Paint.BOLD, NAME)
  Paint.line((Layout.fit(m.name, w - 10, f)), cx, y + 47.5, "center", f, C.white, C.night, 1, 0.7)
  local hp = Gauge.share(m, "hp")
  for i = 1, 2 do
    local yy, part, colour = y + 50 + i * 9.5, Gauge.share(m, "sp"), K.mp
    if i == 1 then
      part, colour = hp, hp > 0.25 and K.hp or C.danger
    end
    Paint.line(T(i == 1 and "stat.hp" or "stat.sp"), x + 5, yy, "left", tiny, C.hint)
    bar(x + 19, yy - 2, w - 47, 4, part, colour)
    Paint.line(tostring(i == 1 and m.hp or m.sp or 0), x + w - 5, yy, "right", num, C.white, C.night, 1, 0.7)
  end
end

-- A tile of the turn order
local function tileGround(bw, bh, first, foe)
  local k, l, t, r, b = U.rail.rise / 2, Paint.edges(bw, bh)
  local p, edge = { l, t + k, r, t - k, r, b - k, l, b + k }, foe and C.foe or C.cyan
  Paint.halo(p, 3, 2, edge, first and 0.22 or 0.08)
  if foe then
    Paint.shaded(p, { 0.42, 0.08, 0.2, 0.95 }, { 0.16, 0.02, 0.1, 0.95 })
  else
    Paint.shaded(p, { 0.05, 0.36, 0.6, 0.95 }, { 0.02, 0.1, 0.28, 0.95 })
  end
  if foe then
    set(C.foe)
    lg.polygon("fill", l - 4, b + k - 10, l, b + k - 11, l, b + k, l - 4, b + k + 1)
  end
  Paint.outline(p, first and 2 or 1.3, first and { 0.72, 1, 1 } or edge)
end

local TURN, PALE = { 15, 13, 11, 9, 8, classic = { "small", "tiny" } }, { 0.8, 0.97, 1 }
function B.railRoom(n)
  local R = U.rail
  return R.width + 40, 45 + n * (R.height + math.max(0, R.gap))
end

function B.railWidth() return U.rail.width + 14 end

-- Tiles at the right edge that rise to the right and touch each other, the first one larger; enemies stand out to the
-- left, with a red tab
function B.rail(order)
  local R = U.rail
  local word = T("battle.turn")
  local f = Paint.fitting(word, R.width + 4, Paint.TECH, TURN)
  lg.push()
  lg.translate(View.w - R.width / 2 - 2, 13)
  lg.rotate(-math.atan2(R.rise, R.width))
  Paint.print(word, -f:getWidth(word) / 2, -f:getHeight() / 2, f, PALE, C.night, 1, 1)
  lg.pop()
  local y = 25
  for i, m in ipairs(order) do
    local w, h = R.width + (i == 1 and 9 or 0), R.height + (i == 1 and 6 or 0)
    local x = View.w - w - 1 - (m.enemy and 4 or 0)
    box(
      "cs.tile" .. (i == 1 and "1" or "0") .. (m.enemy and "foe" or "own"),
      x,
      y,
      w,
      h,
      12,
      1,
      tileGround,
      i == 1,
      m.enemy
    )
    G.digimon(App.content, m.id, x + w / 2, y + h - 2, h - 3, not m.enemy)
    y = y + h + R.gap
  end
end

-- Behind the bar of the only enemy
local function enemyGround(bw, bh)
  local p = Paint.slant(bw, bh, 9)
  Paint.halo(p, 3, 2, C.foe, 0.1)
  Paint.shaded(p, C.black[1], C.black[2])
  Paint.outline(p, 1.2, C.foe)
end

function B.enemy(e, x, y, w)
  box("cs.enemy", x, y, w, 27, 7, 1, enemyGround)
  local f = Paint.fitting(e.name, w - 70, Paint.BOLD, { 11, 10, 9, classic = { "small", "tiny" } })
  Paint.line(e.name, x + 14, y + 9, "left", f, C.white, C.night, 1, 0.8)
  local lv = T("lv", e.level)
  Paint.line(lv, x + w - 12, y + 9, "right", f, C.gold)
  bar(x + 12, y + 18, w - 26, 4, Gauge.share(e, "hp"), C.enemy)
end

function B.small(x, y, w, part)
  set(C.night, 0.85)
  lg.polygon("fill", x + 1, y - 2.5, x + w + 3, y - 2.5, x + w + 9, y + 5.5, x - 3, y + 5.5)
  set(C.cyan, 0.9)
  lg.setLineWidth(0.8)
  lg.line(x + 1, y - 2.5, x + w + 3, y - 2.5, x + w + 9, y + 5.5)
  set(C.night)
  lg.circle("fill", x - 5, y + 1.5, 5)
  set(C.cyan)
  lg.setLineWidth(1.4)
  lg.circle("line", x - 5, y + 1.5, 4.6)
  fill(x - 7.5, y + 0.8, 5, 1.4, { 0.6, 1, 0.75 })
  bar(x + 1, y, w, 3, part, C.enemy)
end

-- A ring around the one that is aimed at, with a line to the word
function B.target(x, y, h, word, t, o)
  if o.part then
    x, y, h = o.part[1], o.part[2] + 28, 56
  end
  local r = Layout.clamp(h * 0.62, 24, 58)
  local cy = math.max(o.top + r - 14, y - h / 2)
  local aim = picture("cs.aim" .. math.floor(r), 2 * r + 20, 2 * r + 20, function()
    r = math.floor(r)
    Paint.lit(r, 1.6, 0, TAU, { 0.75, 1, 1 }, C.cyan)
    for i = 0, 5 do
      local a = i * TAU / 6
      Paint.arc(r - 4, 3, a + 0.12, a + 0.62, C.white, 0.95)
      lg.push()
      lg.rotate(a + 0.88)
      set(C.white)
      lg.polygon("fill", r - 7, 0, r - 1.5, -4, r - 1.5, 4)
      lg.pop()
    end
  end)
  put(aim, x, cy, t * 0.7, 1, 1 + 0.03 * math.sin(t * 6))
  local f = Paint.fitting(word, 80, Paint.TECH, { 12, classic = { "small" } })
  local w = f:getWidth(word)
  -- to the left where the turn order or the cards are in the way, or others: they stand on a slant, so there is room at
  -- the lower left
  local d = (o.crowd or x + r + w + 24 > (o.right or View.w - U.rail.width - 16)) and -1 or 1
  local ax, ay = x + d * r * 0.72, cy + r * 0.72
  local bx, by = ax + d * 9, ay + 10
  for i = 1, 2 do
    set(i == 1 and C.night or { 0.75, 1, 1 }, i == 1 and 0.7 or 1)
    lg.setLineWidth(i == 1 and 3 or 1.3)
    lg.line(ax, ay, bx, by, bx + d * (w + 8), by)
  end
  Paint.print(word, d > 0 and bx + 4 or bx - w - 4, by - 1 - f:getHeight(), f, C.white, C.night)
end

function B.banner(text, x, y, w)
  box("cs.banner", x, y, w, 24, 6, 1, function(bw, bh)
    local l, t, r, b = Paint.edges(bw, bh)
    Paint.shaded(Paint.rect(bw, bh), { 0.02, 0.17, 0.4, 0.92 }, { 0.02, 0.09, 0.28, 0.94 })
    fill(l - 5, t, bw + 10, 1, { 0.6, 0.95, 1 })
    fill(l - 5, b - 1, bw + 10, 1, { 0.6, 0.95, 1 })
    fill(l, t + 3, bw, 0.6, C.cyan, 0.4)
    fill(l, b - 3.6, bw, 0.6, C.cyan, 0.4)
    lg.setLineWidth(0.8)
    for _, d in ipairs({ -1, 1 }) do
      set(C.cyan, 0.8)
      lg.rectangle("line", d * (r - 11) - 3, -3, 6, 6)
      fill(d * (r - 21) - 2, 1, 4, 4, C.cyan, 0.5)
    end
  end)
  local s, f = Layout.fit(text, w - 60, App.fonts.normal, App.fonts.small)
  G.text(s, Layout.centred(s, f, x, w), Layout.middle(y, 24, f), nil, f)
end

function B.frame(x, y, w, h) panel("frame", x, y, w, h, 0.96) end
function B.chosen(x, y, w, h) M.chosen(x, y, w, h) end

-- The main page, the field and the travel gate
local Pages = require("src.ui.look.cyber_pages")
Pages.background, Pages.title, Pages.footer = M.background, M.title, M.footer
for _, name in ipairs({ "main", "ring", "placeName", "minimap", "gate" }) do
  M[name] = Pages[name]
end

return M
