-- The pages of the look "Cyber Sleuth" that are more than frames: the main page as the Digivice of the original (a ring
-- of signs that turns), the round map and the name of a place on the field, and the travel gate as the map of EDEN
-- (areas on a line). Used by src/ui/look/cyber.lua.
local T = require("src.lang").text
local View = require("src.core.view")
local Input = require("src.core.input")
local App = require("src.app")
local G = require("src.gfx")
local Paint = require("src.ui.paint")
local Layout = require("src.ui.layout")
local BossMark = require("src.ui.bossmark")
local Gate = require("data.ui.gate")
local U = require("data.themes.cyber")
local Reuse = require("src.reuse")
local C, K = U.colours, U.skin
local set, fill, box, put, picture = Paint.set, Paint.fill, Paint.box, Paint.put, Paint.picture
local lg = love and love.graphics
local TAU = 2 * math.pi
local glyph = require("src.ui.look.signs")(C.night)
local M = {}

local function hexagon(r)
  local p = {}
  for i = 0, 5 do
    local a = i * TAU / 6
    p[#p + 1] = math.cos(a) * r
    p[#p + 1] = math.sin(a) * r
  end
  return p
end

local SHINE = { 0.4, 0.4 }
local function bar(x, y, w, h, part, c) Paint.bar(x, y, w, h, part, c, C.night, SHINE) end

-- The main page ---------------------------------------------------------------

-- The dark strip with its wings
local function stripGround(bw, bh)
  local l, t, r, b = Paint.edges(bw, bh)
  Paint.shaded({ l, t, r, t, r - 12, b, l + 12, b }, { 0.03, 0.2, 0.46 }, { 0.02, 0.09, 0.26 })
  set(C.white, 0.9)
  for _, d in ipairs({ -1, 1 }) do
    lg.polygon("fill", d * bw / 2, t, d * (r - 26), t, d * (r - 31), t + 2.4, d * (r - 3), t + 2.4)
    lg.polygon("fill", d * (r - 12), b, d * (r - 34), b, d * (r - 30), b - 2, d * (r - 11), b - 2)
  end
end

-- A dark strip with wings of light at both sides, as over the team
local function strip(text, x, y, w)
  box("cs.strip", x, y, w, 18, 4, 1, stripGround)
  local sizes = { 13, 11.5, 10, 9, classic = { "small", "tiny" } }
  Paint.label(text, x + w / 2, y + 9, w - 66, Paint.TECH, sizes, C.white, C.night)
end

-- The card of one of the team
local function teamGround(bw, bh, foot, low)
  if foot > 0 then -- the strip with the name is shorter than the card and ends in a slope
    local l, _, _, b = Paint.edges(bw, bh)
    local top, slope = b - foot - 1, bw * 0.28
    local q = { l, top, slope + foot, top, slope, b, l, b }
    Paint.shaded(q, { 0.9, 0.97, 1 }, { 0.72, 0.87, 0.95 })
    Paint.outline(q, 1.2, { 0.82, 0.95, 1 })
    lg.translate(0, -foot / 2)
    bh = bh - foot
  end
  local p = Paint.cut(bw, bh, 1.5, low and 5 or 8)
  Paint.halo(p, 3, 1.8, C.glow, 0.1)
  Paint.shaded(p, { 0.03, 0.15, 0.38, 0.96 }, { 0.02, 0.07, 0.22, 0.96 })
  Paint.outline(p, 1.4, { 0.82, 0.95, 1 })
  Paint.outline(Paint.cut(bw, bh, 1.5, low and 5 or 8, 2.6), 0.6, C.cyan, 0.5)
end

-- The ring around a level
local function levelRing(r)
  Paint.disc(r, { 0.04, 0.3, 0.6 }, { 0.01, 0.08, 0.24 })
  Paint.arc(r, 1.2, 0, TAU, C.cyan, 0.9)
  Paint.arc(r + 2.6, 1.6, 2.4, 4.2, C.cyan, 0.7)
  Paint.arc(r + 2.6, 1.6, -0.7, 0.9, C.cyan, 0.7)
end

local LEVEL, NUMBER = { 13, 11, 9, classic = { "small", "tiny" } }, { 9.5, classic = { "tiny" } }
-- One of the team: a dark card with a bright rim and the name on a strip at its foot; low: one of the reserve, with its
-- values only as bars
local function member(m, x, y, w, h, low)
  local foot = low and 0 or 13
  box("cs.team" .. (low and "low" or ""), x, y, w, h, 5, 1, teamGround, foot, low)
  local small, tiny = App.fonts.small, App.fonts.tiny
  local top = h - foot
  local fx = x + (low and 15 or 24)
  View.scissor(x + 2, y + 2, w - 4, top - 2)
  G.digimon(App.content, m.id, fx, y + top - 1, low and h - 6 or math.min(36, top + 2), false, m.hp > 0 and 1 or 0.35)
  View.scissor()
  -- the level in a ring
  local r = low and 0 or math.min(12, top / 2 - 2)
  local gx, tx = x + 58, x + (low and 30 or 78)
  local lv = tostring(m.level)
  if not low then
    local ring = picture("cs.level" .. r, 40, 40, levelRing, r)
    put(ring, gx, y + top / 2)
    Paint.label(lv, gx, y + top / 2, 2 * r - 2, Paint.TECH, LEVEL, C.white, C.night)
    local name, f = Layout.fit(m.name, w * 0.78 - 14, small, tiny)
    lg.setFont(f)
    lg.setColor(0.02, 0.09, 0.25)
    lg.print(name, Paint.whole(x + 7), Paint.whole(Layout.middle(y + top, foot, f)))
  else
    local word = T("lv", m.level)
    local lw = tiny:getWidth(word)
    local name, f = Layout.fit(m.name, w - 42 - lw, small, tiny)
    G.text(name, tx, Layout.middle(y, h - 5, f), nil, f)
    G.text(word, x + w - 7 - lw, Layout.middle(y, h - 5, tiny), K.label[1], tiny)
  end
  local bw = x + w - 9 - tx
  local num = Paint.fitting("0", 20, Paint.TECH, NUMBER)
  for i = 1, 2 do
    local word, n, most, colour = "stat.sp", m.sp or 0, m.stats.sp, K.mp
    if i == 1 then
      word, n, most, colour = "stat.hp", m.hp, m.stats.hp, m.hp > m.stats.hp * 0.25 and K.hp or C.danger
    end
    local part = n / math.max(1, most)
    if low then
      bar(tx + (i - 1) * (bw / 2 + 2), y + h - 6.5, bw / 2 - 2, 2, part, colour)
    else
      local mid = y + top * (i == 1 and 0.28 or 0.73)
      local s = ("%d/%d"):format(n, most)
      Paint.line(T(word), tx, mid - 2, "left", num, K.label[1], C.night, 1, 0.7)
      Paint.line(s, tx + bw, mid - 2, "right", num, C.white, C.night, 1, 0.7)
      bar(tx, mid + 4, bw, 2, part, colour)
    end
  end
end

local SIGN = { 8.5, 7.5, classic = { "tiny" } }
-- The ring that holds the signs, r: from the middle to the signs
local function ground(r)
  Paint.disc(r + 32, { 0, 0.06, 0.2, 0.9 }, { 0, 0.06, 0.2, 0 })
  Paint.arc(r, 42, 0, TAU, { 0.03, 0.13, 0.42 }, 0.96)
  for i = 0, 35 do -- fields of light on the ring
    local k = math.sin(i * 12.9898) * 43758.5453 % 1
    if k > 0.45 then
      Paint.arc(r - 15 + (i % 4) * 10, 8, i * TAU / 36 + 0.02, (i + 1) * TAU / 36 - 0.02, C.cyan, 0.05 + 0.12 * k)
    end
  end
  Paint.arc(r - 23, 8, 0, TAU, { 0.62, 0.78, 0.88 })
  Paint.arc(r - 21, 1, 0, TAU, C.white, 0.8)
  Paint.arc(r - 27.5, 1, 0, TAU, C.night, 0.7)
  Paint.arc(r - 32, 0.8, 0, TAU, C.cyan, 0.6)
  Paint.disc(r - 38, { 0.05, 0.3, 0.62 }, { 0.01, 0.06, 0.2 })
  for i = 1, 3 do
    Paint.arc((r - 38) * i / 3, 0.9, 0, TAU, C.cyan, 0.45)
  end
end

local function rim(r) -- white plates around it, which turn
  for i = 0, 5 do
    local a = i * TAU / 6
    Paint.arc(r + 24, 9, a + 0.03, a + 0.64, { 0.86, 0.95, 1 })
    Paint.arc(r + 21.5, 2, a + 0.1, a + 0.56, { 0.45, 0.66, 0.84 })
    Paint.arc(r + 24, 4, a + 0.67, a + 0.98, { 0.45, 0.66, 0.84 })
    Paint.arc(r + 31, 1.2, a + 0.2, a + 0.9, C.cyan, 0.8)
    lg.push()
    lg.rotate(a + 1.01)
    fill(r + 22, -1.5, 5, 3, C.cyan, 0.9)
    lg.pop()
  end
end

local function sign(name, on)
  local c, r = U.signs[name], on and 21 or 16
  local p = hexagon(r)
  if on then Paint.halo(p, 4, 2.4, c, 0.18) end
  set(C.night, 0.9)
  lg.polygon("fill", hexagon(r + 1.5))
  Paint.shaded(p, Paint.mix(c, C.white, 0.25), Paint.mix(c, C.night, 0.5))
  set(C.white, 0.14)
  lg.polygon("fill", -r, 0, -r / 2, -r * 0.866, r / 2, -r * 0.866, r, 0)
  Paint.outline(p, on and 2 or 1.4, on and C.white or { 0.78, 0.88, 0.94 })
  Paint.outline(hexagon(r - 2.6), 0.6, C.white, 0.5)
  set(C.white)
  lg.scale(on and 1.25 or 0.95)
  glyph[name]()
end

-- A strip in the colour of the sign from there across the middle, with the name of the command
local function pointer(name, w)
  local c, h = U.signs[name], 24
  local l, t, r, b = Paint.edges(w, h)
  local function shape(i) -- pointed at the right, `i` px inside its edge
    local neck = r - 13 - i * 0.4
    return { l, t + i, neck, t + i, r - i * 1.4, 0, neck, b - i, l, b - i }
  end
  Paint.halo(shape(0), 4, 2, c, 0.14)
  Paint.shaded(shape(0), Paint.mix(c, C.night, 0.28), Paint.mix(c, C.night, 0.66))
  fill(l, t, w - 13, 1.4, C.white, 0.95)
  fill(l, b - 1.4, w - 13, 1.4, C.white, 0.95)
  Paint.outline(shape(3), 0.6, C.white, 0.5)
end

local turned
-- Behind the money
local function walletGround(bw, bh)
  local l, t, right, b = Paint.edges(bw, bh)
  Paint.shaded({ l, t, right, t, right - 12, b, l, b }, { 0.03, 0.2, 0.46 }, { 0.02, 0.08, 0.24 })
  fill(l, b - 1, bw - 12, 1, C.cyan, 0.9)
end

function M.main(self, signs, hints)
  local W, H, st, small, tiny = View.w, View.h, App.state, App.fonts.small, App.fonts.tiny
  M.background(self.t)
  local button = Input.device == "pad" and Input.hint("primary")
  local hint = T(hints[self.at])
  self.backRect = M.footer(self.note or button and Input.named(button, hint) or hint, self.note and K.note)
  local half = math.floor(W * (W < 560 and 0.5 or 0.52))
  M.title((T("menu.digivice"):gsub("^[%s%-]+", ""):gsub("[%s%-]+$", "")), 0, 5, half - 10)

  local foot = 24 -- the money below the ring
  local r = math.min(half / 2 - 36, (H - 26 - foot - 36) / 2 - 34)
  local cx, cy = half / 2 + 2, 38 + (H - 26 - foot - 38) / 2
  local size = 2 * r + 76
  put(picture("cs.ringground", size, size, ground, r), cx, cy)
  local step = TAU / #signs
  local to = (self.at - 1) * step -- the chosen sign stands at the left; the ring turns on the shorter way
  turned = turned or to
  local by = (to - turned + math.pi) % TAU - math.pi
  turned = turned + by * math.min(1, love.timer.getDelta() * 12)
  put(picture("cs.ringrim", size, size, rim, r), cx, cy, -turned + self.t * 0.05)
  self.signRects = Reuse.clear(self.signRects)
  for i, s in ipairs(signs) do
    local a, on, name = math.pi + (i - 1) * step - turned, i == self.at, s:match("%w+$")
    local x, y = cx + math.cos(a) * r, cy + math.sin(a) * r
    if on then
      x, y = cx - r, cy
    end
    if on then
      Reuse.box(self.signRects, cx - r - 22, cy - 22, 2 * r - 4, 44)
    else
      Reuse.box(self.signRects, x - 20, y - 18, 40, 38)
    end
    if not on then
      put(picture("cs.sign" .. name, 48, 48, sign, name), x, y)
      Paint.label(T(s), x, y + 19.5, 62, Paint.BOLD, SIGN, C.white, C.night)
    end
  end
  local name = signs[self.at]:match("%w+$")
  local x1, x2 = cx - r + 10, cx + r - 26
  local long, mid = x2 - x1, (x1 + x2) / 2
  local arrow = picture("cs.pointer" .. name .. math.floor(long), long + 16, 40, pointer, name, long)
  put(arrow, mid, cy)
  local sizes = { 18, 16, 14, 12, 10, classic = { "talk", "small", "tiny" } }
  Paint.label(T(signs[self.at]), mid + 2, cy, long - 36, Paint.TECH, sizes, C.white, C.night)
  local chosen = picture("cs.signon" .. name, 64, 64, sign, name, true)
  put(chosen, cx - r, cy, nil, 0.9 + 0.1 * math.sin(self.t * 5))

  local y0 = H - 26 - foot + 2 -- money, food and the place
  local words = tostring(st.money or 0) .. " " .. T("menu.bit")
  if not (App.content.farm and App.content.farm.music) then
    words = words .. "    " .. tostring(st.food or 0) .. " " .. T("menu.kg")
  end
  local label = T("menu.money")
  local lw = small:getWidth(label) + 14
  local vw = small:getWidth(words) + 30
  box("cs.wallet", 0, y0, lw + vw, 17, 2, 1, walletGround)
  G.text(label, 8, Layout.middle(y0, 17, small), C.gold, small)
  G.text(words, lw + 4, Layout.middle(y0, 17, small), nil, small)

  -- the team at the right
  local x, w = half + 4, W - half - 14
  local y = 8
  if self.place and self.place ~= "" then
    local where, f = Layout.fit(self.place, w - 8, small, tiny)
    G.text(where, x + w - 4 - f:getWidth(where), 6, K.title, f)
    y = 24
  end
  strip(T("menu.fighting"), x, y, w)
  y = y + 24
  self.teamRects = Reuse.clear(self.teamRects)
  local bottom, n = H - 32, #st.reserve
  local rest = n > 0 and 24 + n * 27 or 0
  local tall = math.min(54, math.floor((bottom - rest - y) / math.max(3, #st.party)))
  for _, m in ipairs(st.party) do
    Reuse.box(self.teamRects, x, y, w, tall - 5).m = m
    member(m, x, y, w, tall - 5)
    y = y + tall
  end
  if n > 0 then
    strip(T("menu.reserve"), x, y + 1, w)
    y = y + 24
    for _, m in ipairs(st.reserve) do
      Reuse.box(self.teamRects, x, y, w, 24).m = m
      member(m, x, y, w, 24, true)
      y = y + 27
    end
  end
end
M.ring = true -- up and down go round, too

-- The field -------------------------------------------------------------------

-- The name of the place in large letters at the upper left, k: how much of it is there
function M.placeName(name, k)
  local f = Paint.fitting(name, View.w * 0.62, Paint.TECH, { 22, 19, 16, 13, classic = { "big", "talk", "small" } })
  Paint.print(name, 14 - 10 * (1 - k), 10, f, C.white, { 0.02, 0.08, 0.22 }, k, 1.3)
end

local corners = {} -- of the round map, used again in each picture
local function corner(i, x, y, u, v)
  local c = corners[i] or {}
  corners[i], c[1], c[2], c[3], c[4] = c, x, y, u, v
end

-- A round map with the player in its middle; r: its radius. Returns the room it takes: { x, y, w, h }
local round
-- The dark disc below the map
local function mapGlass(r)
  local middle, edge = { 0.02, 0.14, 0.32, 0.88 }, { 0.01, 0.06, 0.18, 0.92 }
  Paint.disc(r, middle, edge)
end

-- The ring around the map
local function mapRim(r)
  Paint.arc(r, 4, 0, TAU, C.night, 0.6)
  Paint.lit(r, 1.8, 0, TAU, { 0.6, 0.93, 1 }, C.glow)
  Paint.arc(r - 4, 0.7, 0, TAU, C.cyan, 0.5)
  Paint.arc(r + 4, 1.6, 0.4, 1.5, C.cyan, 0.9)
  Paint.arc(r + 4, 1.6, 3.5, 4.6, C.cyan, 0.9)
end

function M.minimap(name, image, w, h, px, py, size, alpha, width)
  local r = size / 2 + 2
  local cx, cy = width - r - 9, r + 9
  local s = size * U.minimap.near / math.max(w, h)
  local room = 2 * r + 16
  local glass = picture("cs.map" .. r, room, room, mapGlass, r)
  put(glass, cx, cy, nil, alpha)
  -- a disc that carries the picture; where the map ends, its edge is drawn in
  local N, iw, ih = 64, image:getDimensions()
  corner(1, cx, cy, px / iw, py / ih)
  for i = 0, N do
    local a = i / N * TAU
    local mx = Layout.clamp(px + math.cos(a) * r / s, 0, w)
    local my = Layout.clamp(py + math.sin(a) * r / s, 0, h)
    corner(i + 2, cx + (mx - px) * s, cy + (my - py) * s, mx / iw, my / ih)
  end
  if round then
    round:setVertices(corners)
  else
    round = lg.newMesh(corners, "fan", "stream")
  end
  round:setTexture(image)
  lg.setColor(0.75, 0.92, 1, 0.92 * alpha)
  lg.draw(round)
  local edge = picture("cs.maprim" .. r, room, room, mapRim, r)
  put(edge, cx, cy, nil, alpha)
  set(C.night, alpha)
  lg.circle("fill", cx, cy, 4)
  set(C.gold, alpha)
  lg.circle("fill", cx, cy, 2.8)
  if name ~= "" then
    local text, f = Layout.fit(name, math.max(2 * r + 6, 110), App.fonts.small, App.fonts.tiny)
    local tw = f:getWidth(text) + 16
    local x, y = math.min(cx - tw / 2, width - tw - 5), cy + r + 1
    set({ 0.02, 0.07, 0.2, 0.9 }, alpha)
    lg.polygon("fill", x + 5, y, x + tw, y, x + tw - 5, y + 15, x, y + 15)
    fill(x, y + 14.2, tw - 5, 0.8, C.cyan, 0.9 * alpha)
    G.text(text, x + 8, Layout.middle(y, 15, f), { 1, 1, 1, alpha }, f)
  end
  return { cx - r - 4, cy - r - 4, 2 * r + 8, 2 * r + 24 }
end

-- The travel gate -------------------------------------------------------------

-- White sky with thin circles; the areas are dots on a line, the chosen one in yellow above a large disc, what comes
-- next above it
local gate = {}
M.gate = gate
local A = U.area

local function places()
  local W, H = View.w, View.h
  local x, y = math.floor(W * A.at[1]), math.floor(H * A.at[2])
  local z = math.floor(View.density() * math.min(W - x - A.disc - 40, H - 26 - y - 40, W * 0.38, 200) / 96)
    / View.density() -- whole px for the picture
  if z <= 0 then z = 1 end
  local pw = 96 * z
  return x, y, z, math.floor((x + A.disc + W - pw) / 2 + 6), math.floor((y + 18 + H - 26 - pw) / 2)
end

-- How far below the chosen one a dot stands, d: how many further on in the list (up is what comes next)
local function down(d)
  if d >= 0 then return -(d <= 1 and d * A.first or A.first + (d - 1) * A.step) end
  local under = A.first + 2 * A.disc + 18
  return d >= -1 and -d * under or under + (-d - 1) * A.step
end

function gate.hit(self, px, py)
  local x, y, z, ix, iy = places()
  if py >= View.h - 26 then return px < 84 and "back" or nil end
  if Layout.holds({ ix, iy, 96 * z, 96 * z }, px, py, 6) then return "go" end
  if px < x - 24 or px > View.w * 0.8 then return nil end
  for i in ipairs(self.areas) do
    if math.abs(py - y - down(i - self.cursor)) <= A.step / 2 then return i == self.cursor and "go" or i end
  end
  if px <= x + A.disc and math.abs(py - y - A.first - A.disc) <= A.disc then return "go" end
end

local function sky(W, H, x, y)
  lg.translate(-W / 2, -H / 2)
  Paint.shaded({ 0, 0, W, 0, W, H, 0, H }, A.sky[1], A.sky[2])
  local cx, cy = W * 0.62, H * 0.5
  lg.push()
  lg.translate(cx, cy)
  for i, k in ipairs({ 0.2, 0.29, 0.36, 0.45, 0.62 }) do
    local c = i % 2 == 0 and { 0.35, 0.8, 0.75 } or { 0.45, 0.72, 0.95 }
    Paint.arc(H * k, i == 3 and 2 or 0.8, i * 0.8, i * 0.8 + TAU * 0.86, c, 0.5)
  end
  Paint.ticks(140, H * 0.38, H * 0.395, 5, { 0.4, 0.6, 0.75 }, 0.5)
  for i = 1, 60 do -- broken pieces around the middle
    local function chance(k) return math.sin(i * 12.9898 + k * 78.233) * 43758.5453 % 1 end
    local a, far, s = chance(1) * TAU, H * (0.1 + 0.42 * chance(2)), 2 + 9 * chance(3)
    lg.push()
    lg.translate(math.cos(a) * far * 1.2, math.sin(a) * far)
    lg.rotate(chance(4) * TAU)
    set({ 0.5, 0.55, 0.62 }, 0.1 + 0.12 * chance(5))
    lg.polygon("fill", -s, -s * 0.5, s * 0.7, -s * 0.7, s, s * 0.4, -s * 0.4, s * 0.6)
    lg.pop()
  end
  lg.pop()
  for i = 0, 4 do
    fill((i * 97) % (W * 0.4), y + 16 + i * 1.7, W * (0.6 + 0.08 * i), 0.8, { 0.95, 0.35, 0.65 }, 0.28 - i * 0.04)
  end
  set(A.line)
  lg.setLineWidth(2.4)
  lg.line(x, 0, x, H)
  local by = y + A.first + A.disc
  lg.line(0, by + x * 0.05, W, by - (W - x) * 0.05) -- the other line runs through the disc, a little upwards
end

-- What stands in a dot: its number
local function dot(x, y, r, text, on)
  local disc = picture("cs.dot" .. r .. (on and "1" or "0"), 2 * r + 12, 2 * r + 12, function()
    if on then Paint.disc(r + 5, { 1, 0.9, 0.2, 0.6 }, { 1, 0.9, 0.2, 0 }) end
    set(on and A.on or A.dot)
    lg.circle("fill", 0, 0, r)
    Paint.arc(r - 1.6, 0.8, 0, TAU, C.white, on and 0.9 or 0.5)
  end)
  put(disc, x, y)
  Paint.label(text, x, y, 2 * r - 3, Paint.TECH, { on and 15 or 11, 9, 8, classic = { "small", "tiny" } }, A.ink)
end

function gate.draw(self, late)
  local W, H = View.w, View.h
  local x, y, z, ix, iy = places()
  lg.push()
  lg.translate(0, late * H)
  put(Paint.ground("cs.sky:" .. W .. ":" .. H, W, H, sky, W, H, x, y), W / 2, H / 2)
  self.shown = self.shown and self.shown + (self.cursor - self.shown) * math.min(1, love.timer.getDelta() * 14)
    or self.cursor
  if math.abs(self.shown - self.cursor) < 0.01 then self.shown = self.cursor end
  -- yellow light behind the chosen one
  local red, green, blue = A.on[1], A.on[2], A.on[3]
  Paint.band(x, y - 11, W * 0.86 - x, 22, { red, green, blue, 1 }, { red, green, blue, 0.1 }, true)
  local normal, small, tiny = App.fonts.normal, App.fonts.small, App.fonts.tiny
  for i, a in ipairs(self.areas) do
    local on, at = i == self.cursor, y + down(i - self.shown)
    if at > 9 and at < H - 36 then
      dot(x, at, on and 15 or 10, tostring(i), on)
      local wide = (at > y + 20 and ix - x - 26 or W - x - 40) - (a.new and 40 or 0) -- lower down the picture is in the way
      local text, f = Layout.fit(a.name, wide, on and normal or small, on and small or tiny, tiny)
      Paint.line(text, x + (on and 24 or 18), at, "left", f, A.ink, on and { 1, 0.98, 0.7 } or C.white, 1, 0.9)
      if a.new then
        local nx = x + (on and 32 or 26) + f:getWidth(text)
        local word = T("gate.new")
        set({ 0.72, 0.08, 0.36 })
        lg.rectangle("fill", nx, at - 6.5, tiny:getWidth(word) + 8, 13, 2, 2)
        G.text(word, nx + 4, at - tiny:getHeight() / 2, nil, tiny)
      end
      if a.boss and not on then BossMark.draw(x - 58, at - 6.5, 40, 13) end
    end
  end
  local disc = picture("cs.disc", 2 * A.disc + 12, 2 * A.disc + 12, function()
    set(C.white, 0.9)
    lg.circle("fill", 0, 0, A.disc)
    Paint.arc(A.disc, 1.2, 0, TAU, A.line)
    local r = A.disc - 5
    set(A.dot)
    lg.circle("fill", 0, 0, r)
    for gy = -3, 3 do
      for gx = -3, 3 do -- a globe of small squares
        if gx * gx + gy * gy < 12 then
          fill(gx * 6.4 - 2.7, gy * 6.4 - 2.7, 5.4, 5.4, gy == 0 and A.ink or { 0.02, 0.38, 0.72 })
        end
      end
    end
  end)
  put(disc, x, y + A.first + A.disc, 0)
  -- its picture
  local pw = 96 * z
  box("cs.gateframe", ix - 6, iy - 6, pw + 12, pw + 12, 6, 1, function(bw, bh)
    local p = Paint.cut(bw, bh, 8, 8)
    Paint.halo(p, 3, 2, A.line, 0.12)
    set(C.white)
    lg.polygon("fill", p)
    Paint.outline(p, 1.4, A.line)
  end)
  View.scissor(ix, iy + late * H, pw, pw)
  lg.push()
  lg.translate(ix, iy)
  lg.scale(z)
  self:picture(self.areas[self.cursor], -Gate.picture[1], -Gate.picture[2])
  lg.pop()
  View.scissor()
  if self.areas[self.cursor].boss then
    local b = Gate.boss.at
    BossMark.draw(ix + b[1] * z, iy + b[2] * z, b[3] * z, b[4] * z)
  end
  M.footer(T("gate.choose"))
  lg.pop()
end

return M
