-- The look "Cyber Sleuth": numbers and colours in data/themes/cyber.lua; what a look has: README.md beside this file. The main page, the round
-- map and the travel gate are in cyber_pages.lua.
local T = require("src.lang").text
local View = require("src.core.view")
local App = require("src.app")
local G = require("src.gfx")
local Paint = require("src.ui.paint")
local Classic = require("src.ui.battle.wheel")
local L = require("data.ui.battle")
local U = require("data.themes.cyber")
local C, K = U.colours, U.skin
local set, box, put, picture = Paint.set, Paint.box, Paint.put, Paint.picture
local lg = love and love.graphics
local TAU = 2 * math.pi
local M = { HP = U.skin.hp, battle = {} }
local function Skin() return require("src.ui.skin") end
local function rect(w, h) return { -w / 2, -h / 2, w / 2, -h / 2, w / 2, h / 2, -w / 2, h / 2 } end

-- Menus --------------------------------------------------------------------------------------------------------------------------

-- Golden lines across the page, as conducting paths: level, with a step here and there
local function wire(W, y, steps, width)
  local p = { 0, y }
  for _, at in ipairs(steps) do p[#p + 1] = W * at[1]; p[#p + 1] = y; y = y + at[2]; p[#p + 1] = W * at[1] + math.abs(at[2]); p[#p + 1] = y end
  p[#p + 1] = W; p[#p + 1] = y
  set(C.gold, 0.75); lg.setLineWidth(width); lg.line(p)
end
-- Deep blue at the left, light to the upper right, and between them the edge of a large ring
function M.background(t)
  local W, H = View.w, View.h
  put(picture("cs.ground:" .. W .. ":" .. H, W, H, function()
    lg.translate(-W / 2, -H / 2)
    local v, G4 = {}, U.sky
    for i, c in ipairs({ G4[1], G4[2], G4[3], G4[4] }) do
      v[i] = { (i == 2 or i == 3) and W or 0, i > 2 and H or 0, 0, 0, c[1], c[2], c[3], 1 }
    end
    lg.setColor(1, 1, 1); lg.draw(lg.newMesh(v, "fan", "static"))
    lg.push(); lg.translate(-W * 0.12, H * 0.5)
    local r = W * 0.62
    Paint.arc(r, 20, -1.2, 1.2, C.glow, 0.13); Paint.arc(r + 10, 1.4, -1.2, 1.2, C.cyan, 0.45); Paint.arc(r - 10, 0.8, -1.2, 1.2, C.cyan, 0.3)
    Paint.arc(r + 26, 0.8, -1.2, 1.2, C.cyan, 0.2)
    for i = 0, 4 do Paint.arc(r + 4, 7, -0.62 + i * 0.27, -0.48 + i * 0.27, C.cyan, 0.13) end
    lg.pop()
    wire(W, 48, { { 0.24, 5 }, { 0.58, -6 }, { 0.83, 4 } }, 1)
    wire(W, H - 31, { { 0.3, -4 }, { 0.52, 4 }, { 0.9, -4 } }, 1)
    set(C.gold, 0.5); lg.rectangle("fill", 0, H * 0.5, W * 0.34, 2.2); set(C.gold, 0.22); lg.rectangle("fill", W * 0.34, H * 0.5 + 0.7, W * 0.66, 0.9)
  end), W / 2, H / 2)
  for i = 1, 9 do                                         -- small squares that drift upwards
    local k = (t * (0.012 + 0.004 * (i % 3)) + i * 0.381) % 1
    local x, y, s = (i * 0.618 % 1) * W, H * (1 - k), 2 + i % 3 * 1.6
    set(i % 4 == 0 and C.gold or C.cyan, 0.55 * math.sin(k * math.pi)); lg.setLineWidth(0.8)
    lg.rectangle(i % 2 == 0 and "line" or "fill", x, y, s, s)
  end
end

-- Large letters on a strip that fades out, with squares behind them; w: the room for it all. Returns where the squares end.
function M.title(title, x, y, w)
  title = Paint.upper(title)
  local big = Paint.fitting(title, w - 70, Paint.TECH, { 23, 21, 18, 15, 12, classic = { "big", "talk", "small" } })
  local tw = big:getWidth(title)
  local long = tw + 66
  local a, b = { 0.03, 0.42, 0.72, 0.95 }, { 0.03, 0.42, 0.72, 0 }
  Paint.shaded({ x, y, x + long, y, x + long, y + 28, x, y + 28 }, a, b, true)
  Paint.shaded({ x, y + 28, x + long + 30, y + 28, x + long + 30, y + 29.4, x, y + 29.4 }, { 0.8, 0.97, 1, 1 }, { 0.8, 0.97, 1, 0 }, true)
  set(C.white, 0.85); lg.setLineWidth(1.2); lg.line(x + 7, y + 5, x + 3, y + 5, x + 3, y + 21, x + 7, y + 21)
  local sx = x + 12 + tw + 7
  set(C.cyan, 0.9); lg.rectangle("line", sx, y + 5, 11, 11); lg.rectangle("fill", sx + 7, y + 13, 7, 7)
  set({ 0.55, 0.85, 1 }, 0.75); lg.rectangle("fill", sx + 17, y + 11, 6, 6); lg.rectangle("line", sx + 26, y + 9, 5, 5); set(C.white, 0.8); lg.rectangle("fill", sx + 33, y + 13, 3.5, 3.5)
  Paint.print(title, x + 12, y + 14 - big:getHeight() / 2, big, C.white, C.night, 1, 1)
  return sx + 38
end

function M.header(title, hint, note)
  local W, f = View.w, App.fonts.small
  local x = M.title(title, 0, 7, W * 0.58) + 6
  local _, lines = f:getWrap(note or hint or "", W - x - 10)
  for i = 1, math.min(2, #lines) do G.text(lines[i], x, Skin().middle(7, 28, f) + (#lines > 1 and i * 13 - 19.5 or 0), note and K.note or nil, f) end
end

function M.footer(name, c)
  local W, H, h, f = View.w, View.h, 26, App.fonts.normal
  local y = H - h
  Paint.shaded({ 0, y + 3, W, y + 3, W, H, 0, H }, { 0.03, 0.27, 0.42, 0.97 }, { 0.02, 0.13, 0.27, 0.98 })
  set({ 0.6, 0.95, 1 }, 0.9); lg.rectangle("fill", 0, y + 2.4, W, 1)
  set(C.white, 0.08); lg.rectangle("fill", 0, y + 4, W, 9)
  local word = T("menu.back")
  local bw = f:getWidth(word) + 34
  Paint.shaded({ 0, y + 4, bw, y + 4, bw - 9, H, 0, H }, { 0.05, 0.42, 0.78 }, { 0.02, 0.17, 0.42 })
  set({ 0.6, 0.95, 1 }); lg.polygon("fill", bw, y + 4, bw + 2, y + 4, bw - 7, H, bw - 9, H)
  G.text(word, 12, Skin().middle(y + 4, h - 4, f), nil, f)
  local text, nf = Skin().fit(name or "", W - bw - 42, f, App.fonts.small, App.fonts.tiny)
  local nw = nf:getWidth(text)
  set(C.cyan); lg.polygon("fill", W - nw - 26, y + 10, W - nw - 20, y + 14.5, W - nw - 26, y + 19)
  G.text(text, W - nw - 12, Skin().middle(y + 4, h - 4, nf), c, nf)
  return { 0, y, bw, h }
end

function M.card(kind, x, y, w, h, title, icon, rest)
  local c = K.cards[kind]
  box("cs.card." .. kind .. (title and "t" or ""), x, y, w, h, 6, 1, function(bw, bh)
    local p = Paint.cut(bw, bh, title and 1 or 6, 2)
    for i = 3, 1, -1 do Paint.outline(p, i * 2, C.glow, 0.1) end
    Paint.shaded(p, Paint.mix(c.fill, { 0.12, 0.35, 0.6 }, kind == "pale" and 0 or 0.18), c.fill)
    if c.grid then
      set(c.grid)
      for gx = -bw / 2 + 10, bw / 2 - 2, 10 do lg.rectangle("fill", gx, -bh / 2 + 2, 0.7, bh - 4) end
      for gy = -bh / 2 + 10, bh / 2 - 2, 10 do lg.rectangle("fill", -bw / 2 + 2, gy, bw - 4, 0.7) end
    end
    Paint.outline(p, 1, c.edge, 0.85)
    if title then                                          -- a black strip with fine stripes between two golden lines
      set(c.title); lg.rectangle("fill", -bw / 2 + 1, -bh / 2 + 1, bw - 2, 18)
      set(C.white, 0.05); lg.setLineWidth(1.5)
      for sx = -bw / 2 + 4, bw / 2 - 16, 6 do lg.line(sx, -bh / 2 + 18, sx + 12, -bh / 2 + 2) end
      set(C.gold); lg.rectangle("fill", -bw / 2, -bh / 2, bw, 1.2); lg.rectangle("fill", -bw / 2, -bh / 2 + 19, bw, 1)
    end
    set(c.edge); lg.setLineWidth(2)                        -- stronger at two corners
    lg.line(bw / 2 - 12, bh / 2, bw / 2 - (title and 1 or 6), bh / 2, bw / 2, bh / 2 - (title and 1 or 6), bw / 2, bh / 2 - 12)
  end)
  if not title then return y + 5 end
  if icon then require("src.ui.icons").draw(icon, x + 5, y + 2, 16) end
  local small, tx, f = App.fonts.small, icon and 25 or 8, nil
  title, f = Skin().fit(title, w - tx - 6 - (rest or 0), small, App.fonts.tiny)
  G.text(title, x + tx, Skin().middle(y + 2, 17, f), nil, f)
  return y + 23
end

function M.tab(text, x, y, w, h, on)
  box("cs.tab" .. (on and "1" or "0"), x, y, w, h, 5, 1, function(bw, bh)
    local p = { -bw / 2, -bh / 2, bw / 2 - 8, -bh / 2, bw / 2, bh / 2, -bw / 2, bh / 2 }
    if on then Paint.shaded(p, { 0.05, 0.44, 0.8 }, { 0.02, 0.24, 0.54 }) else Paint.shaded(p, { 0.03, 0.12, 0.27 }, { 0.02, 0.06, 0.16 }) end
    Paint.outline(p, 1, on and C.white or C.cyan, on and 1 or 0.5)
    if on then set(C.gold); lg.rectangle("fill", -bw / 2, bh / 2 - 1.6, bw, 1.6) end
  end)
  local f = App.fonts.small
  if f:getWidth(text) > w - 12 then f = App.fonts.tiny end
  G.text(text, x + (w - 4 - f:getWidth(text)) / 2, Skin().middle(y, h, f), on and C.white or { 0.75, 0.88, 0.96 }, f)
end

function M.button(text, x, y, w, on)
  box("cs.button" .. (on and "1" or "0"), x, y, w, 22, 6, 1, function(bw, bh)
    local p = Paint.slant(bw, bh, math.min(6, bw / 6))
    for i = 3, 1, -1 do Paint.outline(p, i * 2, on and C.gold or C.glow, 0.12) end
    if on then Paint.shaded(p, { 0.68, 0.42, 0.02 }, { 0.4, 0.2, 0 }) else Paint.shaded(p, { 0.05, 0.36, 0.7 }, { 0.02, 0.15, 0.38 }) end
    Paint.outline(p, 1.2, on and C.gold or C.cyan)
  end)
  local f
  text, f = Skin().fit(text, w - 10, App.fonts.normal, App.fonts.small, App.fonts.tiny)
  G.text(text, x + (w - f:getWidth(text)) / 2, Skin().middle(y, 22, f), nil, f)
end

-- Light blue that fades to the right, between two bright lines
function M.chosen(x, y, w, h, faint)
  local a, c = faint and 0.5 or 1, K.chosen
  if h > 40 then                                         -- a whole card: with the corners of M.panel
    return box("cs.chosen", x, y, w, h, 6, a, function(bw, bh)
      local p = Paint.cut(bw, bh, 7, 2)
      for i = 3, 1, -1 do Paint.outline(p, i * 2, C.cyan, 0.14) end
      Paint.shaded(p, c, { c[1] * 0.4, c[2] * 0.4, c[3] * 0.6 }); Paint.outline(p, 1.6, K.chosenEdge)
    end)
  end
  Paint.shaded({ x, y, x + w, y, x + w, y + h, x, y + h }, { c[1], c[2], c[3], a }, { c[1] * 0.6, c[2] * 0.6, c[3] * 0.7, a * 0.95 }, true)
  local e = K.chosenEdge
  set(e, a); lg.rectangle("fill", x, y, w, 0.9); lg.rectangle("fill", x, y + h - 0.9, w, 0.9); lg.rectangle("fill", x, y, 2.4, h); lg.rectangle("fill", x + w - 1, y, 1, h)
end

local function panel(name, x, y, w, h, a)
  box("cs." .. name, x, y, w, h, 6, 1, function(bw, bh)
    local p = Paint.cut(bw, bh, 7, 2)
    for i = 3, 1, -1 do Paint.outline(p, i * 2, C.glow, 0.1 * a) end
    Paint.shaded(p, { 0.03, 0.14, 0.32, a }, { 0.01, 0.045, 0.13, a })
    Paint.outline(p, 1, C.cyan, 0.9 * a)
    set(C.gold, a); lg.rectangle("fill", -bw / 2 + 8, -bh / 2 - 0.6, math.min(28, bw / 3), 1.5)
  end)
end
function M.popup(x, y, w, h) panel("popup", x, y, w, h, 1); return y + 5 end
function M.panel(x, y, w, h, a) panel("panel" .. math.floor(a * 20 + 0.5), x, y, w, h, a) end

-- The battle -----------------------------------------------------------------------------------------------------------------------
local B, W = M.battle, L.wheel
B.wheel = { at = Classic.at }

-- Which corner of a plate is heavy: the one away from the ring
local function plate(b, on)
  local w, h = W.plate.w - 1, W.plate.h + 1
  if b.id == "run" then                                   -- dark, with letters in green, as "Escape"
    local function shape(i) return Paint.slant(w - 4, h - 4, -7, i) end
    for i = 3, 1, -1 do Paint.outline(shape(0), i * 2, C.glow, on and 0.25 or 0.1) end
    Paint.shaded(shape(0), on and { 0.1, 0.42, 0.42 } or C.black[1], on and { 0.03, 0.2, 0.22 } or C.black[2])
    Paint.outline(shape(0), 1.8, on and C.white or C.green); Paint.outline(shape(3), 0.6, C.green, 0.6)
    return
  end
  local p, q = Paint.cut(w, h, 4, 6), Paint.cut(w - 9, h - 8, 3, 5)
  for i = 4, 1, -1 do Paint.outline(p, i * 2, C.glow, on and 0.24 or 0.11) end
  Paint.shaded(p, { 0.5, 0.93, 1, 0.92 }, { 0.1, 0.5, 0.85, 0.85 })
  Paint.outline(p, 1.1, on and C.white or { 0.72, 0.97, 1 })
  local c = on and C.hot or C.plate
  Paint.shaded(q, c[1], c[2]); Paint.outline(q, 0.9, on and C.white or { 0.75, 0.97, 1 }, 0.9)
  set(C.white, 0.95)                                      -- a tab at the upper left, a small square at the lower right
  lg.polygon("fill", -w / 2 + 1, -h / 2 + 3, -w / 2 + 4, -h / 2 + 0.8, -w / 2 + 17, -h / 2 + 0.8, -w / 2 + 14, -h / 2 + 3, -w / 2 + 3.4, -h / 2 + 3, -w / 2 + 3.4, -h / 2 + 11, -w / 2 + 1, -h / 2 + 13)
  lg.rectangle("fill", w / 2 - 4, h / 2 - 1, 3, 3)
end
local function base()
  local r = W.radius + 4
  Paint.disc(W.outer + 12, { 0, 0.12, 0.42, 0.75 }, { 0, 0.12, 0.42, 0 })
  Paint.arc(r + 11, 9, 0, TAU, { 0.05, 0.3, 0.9 }, 0.5); Paint.arc(r + 16, 0.8, 0, TAU, C.cyan, 0.7)
  Paint.disc(r, C.glass[1], C.glass[2])
  lg.setLineWidth(0.6)                                    -- a net on the dark glass, and circles that lie off the middle
  for i = -5, 5 do
    local k = i * 7
    local half = math.sqrt(math.max(0, r * r - k * k))
    set(C.cyan, 0.13); lg.line(k, -half, k, half); lg.line(-half, k, half, k)
  end
  for i = 1, 4 do lg.push(); lg.translate(3, 3); Paint.arc(r * (0.2 + i * 0.14), i % 2 == 0 and 2 or 0.9, i, i + 4.4, C.cyan, 0.4); lg.pop() end
end
local function ring(on)                                    -- one white band with notches
  local r = W.radius + 5
  Paint.arc(r, 8, 0, TAU, C.night, 0.7)
  for i = 0, 5 do
    local a = i * TAU / 6
    Paint.lit(r, 5.5, a + 0.02, a + 0.8, C.white, on and C.cyan or C.glow)
    Paint.arc(r + 1, 3.4, a + 0.8, a + TAU / 6 + 0.02, { 0.75, 0.93, 1 })
    lg.push(); lg.rotate(a + 0.41); set({ 0.25, 0.55, 0.85 }); lg.polygon("fill", r - 3, -4, r - 0.6, 0, r - 3, 4); lg.pop()
  end
  Paint.arc(r - 5, 0.8, 0, TAU, C.cyan, 0.8)
end
local function orbit()
  for i = 0, 2 do
    local a = i * TAU / 3
    Paint.arc(W.outer + 1, 6, a, a + 1.1, { 0.1, 0.45, 1 }, 0.45); Paint.arc(W.outer + 5, 0.9, a, a + 1.5, C.cyan, 0.8)
    Paint.arc(W.outer - 3, 1.6, a + 1.3, a + 1.9, { 0.6, 0.95, 1 }, 0.8)
  end
  Paint.ticks(72, W.outer + 6, W.outer + 8, 6, C.cyan, 0.5)
end
local out, last = {}, 0
function B.wheel.draw(cx, cy, buttons, choice, active, t)
  local dt = math.max(0, math.min(0.1, t - last)); last = t
  local alpha, size, p = active and 1 or 0.4, 2 * (W.outer + 14), W.plate
  local pulse, middle = 0.85 + 0.15 * math.sin(t * 5), active and not choice
  put(picture("cs.wheel", size, size, base), cx, cy, 0, alpha)
  put(picture("cs.orbit", size, size, orbit), cx, cy, active and -t * 0.25 or 0, alpha)
  put(picture("cs.ring" .. (middle and "1" or "0"), size, size, function() ring(middle) end), cx, cy, active and t * 0.2 or 0, alpha * (middle and pulse or 1))
  for _, b in ipairs(buttons) do                          -- a white arrow on the ring towards the chosen one
    if active and choice == b.id then
      local a, r = math.rad(b.angle), W.radius + 7
      lg.push(); lg.translate(cx, cy); lg.rotate(a); set(C.white, pulse); lg.polygon("fill", r + 13, 0, r - 1, -7, r - 1, 7); lg.pop()
    end
  end
  for _, b in ipairs(buttons) do
    local on = active and choice == b.id
    out[b.id] = math.max(0, math.min(1, (out[b.id] or 0) + (on and dt or -dt) / p.time))
    local x, y = Classic.spot(b, out[b.id])
    x, y = cx + x, cy + y
    put(picture("cs.plate" .. b.id .. (on and "1" or "0"), p.w + 26, p.h + 26, function() plate(b, on) end), x, y, 0, alpha)
    local hint = Classic.hinted(b)
    Paint.label(T(b.label), x, y - (hint and (View.sharp and 3 or 5) or 0), p.w - 6, Paint.BOLD, { 13, 12, 11, 10, 9, 8, classic = { "small", "tiny" } }, b.id == "run" and not on and C.green or C.white, C.night, alpha)
    Classic.hint(b, x, y + (View.sharp and 8 or 5.5), on and C.white or C.hint, alpha)
  end
  local hint = Classic.hinted(W.center)
  Paint.label(T(W.center.label), cx, cy - (hint and 3 or 0), 2 * W.reach[1] - p.w - 2, Paint.BOLD, { 23, 20, 18, 16, 14, 12, classic = { "talk", "small" } }, C.white, { 0.02, 0.2, 0.5 }, alpha)
  Classic.hint(W.center, cx, cy + 13, middle and C.white or C.hint, alpha)
end

local function bar(x, y, w, h, part, c)
  set(C.night); lg.rectangle("fill", x - 1, y - 1, w + 2, h + 2)
  part = math.max(0, math.min(1, part))
  set(c); lg.rectangle("fill", x, y, w * part, h)
  set(C.white, 0.45); lg.rectangle("fill", x, y, w * part, h * 0.4)
end

-- A strip with the name behind the picture, below it the large level and both bars
function B.card(m, r, active)
  local x, y, w, h = r[1], r[2] - (active and 4 or 0), r[3], r[4]
  box("cs.member" .. (active and "1" or "0"), x, y, w, h, 7, 1, function(bw, bh)
    local p = Paint.cut(bw, bh, 2, 6)
    for i = 3, 1, -1 do Paint.outline(p, i * 2.2, active and C.cyan or C.glow, active and 0.2 or 0.08) end
    if active then Paint.shaded(p, { 0.05, 0.5, 0.72, 0.94 }, { 0.02, 0.27, 0.5, 0.94 }) else Paint.shaded(p, { 0.03, 0.22, 0.55, 0.88 }, { 0.02, 0.1, 0.34, 0.9 }) end
    set({ 0.01, 0.04, 0.13, 0.92 }); lg.polygon("fill", -bw / 2 + 1, -bh / 2 + 1, bw / 2 - 6, -bh / 2 + 1, bw / 2 - 1, -bh / 2 + 6, bw / 2 - 1, -bh / 2 + 15, -bw / 2 + 1, -bh / 2 + 15)
    set(C.cyan, 0.9); lg.rectangle("fill", -bw / 2, -bh / 2 + 15, bw, 0.9)
    Paint.outline(p, 1.2, active and C.white or C.cyan)
    -- a frame around the level, a line below each value
    Paint.outline({ -bw / 2 + 3, -bh / 2 + 18, -bw / 2 + 49, -bh / 2 + 18, -bw / 2 + 49, bh / 2 - 7, -bw / 2 + 44, bh / 2 - 2.5, -bw / 2 + 8, bh / 2 - 2.5, -bw / 2 + 3, bh / 2 - 7 }, 0.8, C.cyan, 0.55)
    set(C.cyan, 0.35); for i = 0, 1 do lg.rectangle("fill", -bw / 2 + 52, bh / 2 - 11.5 + i * 10, bw - 56, 0.7) end
  end)
  put(picture("cs.badge" .. (active and "1" or "0"), 50, 50, function()
    Paint.disc(15, { 0.05, 0.4, 0.7 }, { 0.01, 0.07, 0.2 }); Paint.lit(15, 1.8, 0, TAU, active and C.white or C.cyan, C.glow)
  end), x + 14, y + 14)
  G.digimon(App.content, m.id, x + 14, y + 25, 23, true, m.hp > 0 and 1 or 0.3)
  local tx = x + 33
  local f = Paint.fitting(m.name, w - 39, Paint.BOLD, { 10, 9, 8, 7, classic = { "small", "tiny" } })
  Paint.print((Skin().fit(m.name, w - 39, f)), tx, y + 8 - f:getHeight() / 2, f, C.white, C.night, 1, 0.7)
  local tiny = Paint.fitting("0", 20, Paint.BOLD, { 7.5, classic = { "tiny" } })
  local num = Paint.fitting("0", 20, Paint.TECH, { 10, classic = { "tiny" } })
  local big = Paint.fitting(tostring(m.level), 24, Paint.TECH, { 14, 12, 10, classic = { "small" } })
  local lv = tostring(m.level)
  local lw = big:getWidth(lv)
  Paint.print(lv, x + 47 - lw, y + 27.5 - big:getHeight() / 2, big, C.white, { 0.01, 0.1, 0.3 }, 1, 1)
  if lw < 24 then local s = T("lv", ""):gsub("%s+$", ""); Paint.print(s, x + 45 - lw - tiny:getWidth(s), y + 30 - tiny:getHeight() / 2, tiny, C.hint) end
  local bx = x + 52
  local room = math.max(20, num:getWidth(tostring(math.max(m.hp, m.sp or 0))))
  for i, v in ipairs({ { T("stat.hp"), m.hp, m.stats.hp, m.hp > m.stats.hp * 0.25 and K.hp or C.danger }, { T("stat.sp"), m.sp or 0, m.stats.sp, K.mp } }) do
    local yy, s = y + 11.5 + i * 10, tostring(v[2])
    Paint.print(v[1], bx, yy - tiny:getHeight() / 2, tiny, C.hint)
    bar(bx + 15, yy - 2, w - 52 - 15 - 8 - room, 4, v[2] / math.max(1, v[3]), v[4])
    Paint.print(s, x + w - 5 - num:getWidth(s), yy - num:getHeight() / 2, num, C.white, C.night, 1, 0.7)
  end
end

-- Tiles at the right edge that rise to the right and touch each other, the first one larger; enemies stand out to the left, with a red tab
function B.rail(order)
  local R = U.rail
  local word = T("battle.turn")
  local f = Paint.fitting(word, R.width + 4, Paint.TECH, { 15, 13, 11, 9, 8, classic = { "small", "tiny" } })
  local function tile(w, h, i) local k = R.rise / 2; return { -w / 2 + i, -h / 2 + k + i, w / 2 - i, -h / 2 - k + i, w / 2 - i, h / 2 - k - i, -w / 2 + i, h / 2 + k - i } end
  lg.push(); lg.translate(View.w - R.width / 2 - 2, 13); lg.rotate(-math.atan2(R.rise, R.width))
  Paint.print(word, -f:getWidth(word) / 2, -f:getHeight() / 2, f, { 0.8, 0.97, 1 }, C.night, 1, 1); lg.pop()
  local y = 25
  for i, m in ipairs(order) do
    local w, h = R.width + (i == 1 and 9 or 0), R.height + (i == 1 and 6 or 0)
    local x = View.w - w - 1 - (m.enemy and 4 or 0)
    box("cs.tile" .. (i == 1 and "1" or "0") .. (m.enemy and "foe" or "own"), x, y, w, h, 12, 1, function(bw, bh)
      local p, edge = tile(bw, bh, 0), m.enemy and C.foe or C.cyan
      for k = 3, 1, -1 do Paint.outline(p, k * 2, edge, i == 1 and 0.22 or 0.08) end
      if m.enemy then Paint.shaded(p, { 0.42, 0.08, 0.2, 0.95 }, { 0.16, 0.02, 0.1, 0.95 }) else Paint.shaded(p, { 0.05, 0.36, 0.6, 0.95 }, { 0.02, 0.1, 0.28, 0.95 }) end
      if m.enemy then set(C.foe); lg.polygon("fill", -bw / 2 - 4, bh / 2 + R.rise / 2 - 10, -bw / 2, bh / 2 + R.rise / 2 - 11, -bw / 2, bh / 2 + R.rise / 2, -bw / 2 - 4, bh / 2 + R.rise / 2 + 1) end
      Paint.outline(p, i == 1 and 2 or 1.3, i == 1 and { 0.72, 1, 1 } or edge)
    end)
    G.digimon(App.content, m.id, x + w / 2, y + h - 2, h - 3, not m.enemy)
    y = y + h + R.gap
  end
end

function B.enemy(e, x, y, w)
  box("cs.enemy", x, y, w, 27, 7, 1, function(bw, bh)
    local p = Paint.slant(bw, bh, 9)
    for i = 3, 1, -1 do Paint.outline(p, i * 2, C.foe, 0.1) end
    Paint.shaded(p, C.black[1], C.black[2]); Paint.outline(p, 1.2, C.foe)
  end)
  local f = Paint.fitting(e.name, w - 70, Paint.BOLD, { 11, 10, 9, classic = { "small", "tiny" } })
  Paint.print(e.name, x + 14, y + 9 - f:getHeight() / 2, f, C.white, C.night, 1, 0.8)
  local lv = T("lv", e.level)
  Paint.print(lv, x + w - 12 - f:getWidth(lv), y + 9 - f:getHeight() / 2, f, C.gold)
  bar(x + 12, y + 18, w - 26, 4, e.hp / e.stats.hp, C.enemy)
end
function B.small(x, y, w, part)
  set(C.night, 0.85); lg.polygon("fill", x + 1, y - 2.5, x + w + 3, y - 2.5, x + w + 9, y + 5.5, x - 3, y + 5.5)
  set(C.cyan, 0.9); lg.setLineWidth(0.8); lg.line(x + 1, y - 2.5, x + w + 3, y - 2.5, x + w + 9, y + 5.5)
  set(C.night); lg.circle("fill", x - 5, y + 1.5, 5); set(C.cyan); lg.setLineWidth(1.4); lg.circle("line", x - 5, y + 1.5, 4.6)
  set({ 0.6, 1, 0.75 }); lg.rectangle("fill", x - 7.5, y + 0.8, 5, 1.4)
  bar(x + 1, y, w, 3, part, C.enemy)
end

-- A ring around the one that is aimed at, with a line to the word
function B.target(x, y, h, word, t, o)
  if o.part then x, y, h = o.part[1], o.part[2] + 28, 56 end
  local r = math.max(24, math.min(58, h * 0.62))
  local cy = math.max(o.top + r - 14, y - h / 2)
  put(picture("cs.aim" .. math.floor(r), 2 * r + 20, 2 * r + 20, function()
    r = math.floor(r)
    Paint.lit(r, 1.6, 0, TAU, { 0.75, 1, 1 }, C.cyan)
    for i = 0, 5 do
      local a = i * TAU / 6
      Paint.arc(r - 4, 3, a + 0.12, a + 0.62, C.white, 0.95)
      lg.push(); lg.rotate(a + 0.88); set(C.white); lg.polygon("fill", r - 7, 0, r - 1.5, -4, r - 1.5, 4); lg.pop()
    end
  end), x, cy, t * 0.7, 1, 1 + 0.03 * math.sin(t * 6))
  local f = Paint.fitting(word, 80, Paint.TECH, { 12, classic = { "small" } })
  local w = f:getWidth(word)
  -- to the left where the turn order or the cards are in the way, or others: they stand on a slant, so there is room at the lower left
  local d = (o.crowd or x + r + w + 24 > (o.right or View.w - U.rail.width - 16)) and -1 or 1
  local ax, ay = x + d * r * 0.72, cy + r * 0.72
  local bx, by = ax + d * 9, ay + 10
  for i = 1, 2 do set(i == 1 and C.night or { 0.75, 1, 1 }, i == 1 and 0.7 or 1); lg.setLineWidth(i == 1 and 3 or 1.3); lg.line(ax, ay, bx, by, bx + d * (w + 8), by) end
  Paint.print(word, d > 0 and bx + 4 or bx - w - 4, by - 1 - f:getHeight(), f, C.white, C.night)
end

function B.banner(text, x, y, w)
  box("cs.banner", x, y, w, 24, 6, 1, function(bw, bh)
    Paint.shaded({ -bw / 2, -bh / 2, bw / 2, -bh / 2, bw / 2, bh / 2, -bw / 2, bh / 2 }, { 0.02, 0.17, 0.4, 0.92 }, { 0.02, 0.09, 0.28, 0.94 })
    set({ 0.6, 0.95, 1 }); lg.rectangle("fill", -bw / 2 - 5, -bh / 2, bw + 10, 1); lg.rectangle("fill", -bw / 2 - 5, bh / 2 - 1, bw + 10, 1)
    set(C.cyan, 0.4); lg.rectangle("fill", -bw / 2, -bh / 2 + 3, bw, 0.6); lg.rectangle("fill", -bw / 2, bh / 2 - 3.6, bw, 0.6)
    lg.setLineWidth(0.8)
    for _, d in ipairs({ -1, 1 }) do set(C.cyan, 0.8); lg.rectangle("line", d * (bw / 2 - 11) - 3, -3, 6, 6); set(C.cyan, 0.5); lg.rectangle("fill", d * (bw / 2 - 21) - 2, 1, 4, 4) end
  end)
  local s, f = Skin().fit(text, w - 60, App.fonts.normal, App.fonts.small)
  G.text(s, x + (w - f:getWidth(s)) / 2, Skin().middle(y, 24, f), nil, f)
end
function B.frame(x, y, w, h) panel("frame", x, y, w, h, 0.96) end
function B.chosen(x, y, w, h) M.chosen(x, y, w, h) end

-- The main page, the field and the travel gate
local Pages = require("src.ui.look.cyber_pages")
Pages.background, Pages.title, Pages.footer = M.background, M.title, M.footer
for _, name in ipairs({ "main", "ring", "placeName", "minimap", "gate" }) do M[name] = Pages[name] end

return M
