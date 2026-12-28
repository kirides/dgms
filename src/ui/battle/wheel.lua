-- The command wheel of the modern battle screen: a glowing instrument of rings that turn against each other, plates
-- with cut corners around it and the main command in large letters across the middle. Everything that does not change
-- is drawn once for the resolution of the window and kept as a picture. Sizes, colours and commands: `wheel` in
-- data/ui/battle.lua.
local T = require("src.lang").text
local View = require("src.core.view")
local Input = require("src.core.input")
local Pads = require("src.core.pads")
local App = require("src.app")
local Paint = require("src.ui.paint")
local Layout = require("src.ui.layout")
local U = require("data.ui.battle").wheel
local lg = love and love.graphics
local W = {}
local TAU = 2 * math.pi

-- Where the middle of a plate stands from the middle of the wheel; out: how far it has come out, 0 to 1
function W.spot(b, out)
  local a = math.rad(b.angle)
  local c, s = math.cos(a), math.sin(a)
  local far = (out or 0) * U.plate.out
  return c * (U.reach[1] + far), s * (U.reach[2] + far)
end

-- What is at x, y from the middle: a command or nil. A finger may miss a plate by a few px.
function W.at(buttons, x, y)
  for _, b in ipairs(buttons) do
    local bx, by = W.spot(b)
    if math.abs(x - bx) <= U.plate.w / 2 + 3 and math.abs(y - by) <= U.plate.h / 2 + 5 then return b end
  end
  if x * x + y * y <= U.radius * U.radius then return U.center end
end

-- Which command a direction leads to: from a plate the opposite one goes back to the middle, as does one where no plate
-- is. Returns the id of the plate (nil: the middle), and whether it was chosen already. choice: the plate that is
-- chosen now
local OPPOSITE = { left = "right", right = "left", up = "down", down = "up" }
function W.go(buttons, choice, dir)
  local to, from
  for _, b in ipairs(buttons) do
    if b.dir == dir then to = b end
    if b.id == choice then from = b end
  end
  if from and OPPOSITE[from.dir] == dir then return nil, false end
  return to and to.id, to ~= nil and to == from
end

-- Outline of a plate around 0, 0, `inset` px inside its edge: the corners at the upper left and lower right are cut
-- wide, the others a little
function W.plate(inset)
  local p = U.plate
  return Paint.cut(p.w, p.h, p.cut, p.nick, inset)
end

local picture, put, set, disc, arc, lit, ticks, outline, shaded =
  Paint.picture, Paint.put, Paint.set, Paint.disc, Paint.arc, Paint.lit, Paint.ticks, Paint.outline, Paint.shaded
local C = U.colours
local paint = {}
-- What lies still: shade over the picture of the battle, the dark glass, its fine lines and the frame
function paint.base()
  disc(U.outer + 8, { C.shade[1], C.shade[2], C.shade[3], C.shade[4] }, { C.shade[1], C.shade[2], C.shade[3], 0 })
  disc(U.outer + 1, C.band, C.band)
  disc(U.radius, C.glass[1], C.glass[2])
  for _, r in ipairs({ 0.3, 0.52, 0.76 }) do
    arc(U.radius * r, 0.7, 0, TAU, C.line, 0.45)
  end
  ticks(48, U.radius * 0.8, U.radius * 0.88, 4, C.line, 0.6)
  -- conducting paths: from the frame inwards, with a bend and a dot
  set(C.line, 0.5)
  lg.setLineWidth(0.7)
  for i = 0, 3 do
    lg.push()
    lg.rotate(i * TAU / 4 + 0.62)
    lg.line(U.radius, 0, U.radius * 0.66, 0, U.radius * 0.52, 5, U.radius * 0.34, 5)
    lg.circle("fill", U.radius * 0.34, 5, 1.1)
    lg.line(U.radius, 3.5, U.radius * 0.72, 3.5, U.radius * 0.6, 8)
    lg.pop()
  end
  arc(U.radius + 1, 6.5, 0, TAU, C.dark, 0.9)
end

-- The bright frame, cut into four; in the colour of the chosen command when that is the middle
local function frame(c, glow)
  for i = 0, 3 do
    local a = (i + 0.5) * TAU / 4
    lit(U.radius + 1.5, 3, a + 0.13, a + TAU / 4 - 0.13, c, glow)
    arc(U.radius - 2.5, 0.8, a + 0.2, a + TAU / 4 - 0.2, c, 0.8)
  end
end

function paint.frame() frame(C.bright, C.glow) end
function paint.chosen() frame(C.hot[1], C.hot[2]) end
-- The part of the frame towards a chosen plate, for one to the right
function paint.towards()
  lit(U.radius + 1.5, 3.4, -0.55, 0.55, C.hot[1], C.hot[2])
  set(C.hot[1])
  lg.polygon("fill", U.radius + 9, 0, U.radius + 4.5, -4, U.radius + 4.5, 4)
end

-- Two rings that turn
function paint.inner()
  local r = (U.radius + U.outer) / 2 + 1
  for i = 0, 2 do
    local a = i * TAU / 3
    arc(r, 5, a, a + 1.35, C.ring, 0.42)
    arc(r + 3, 0.8, a, a + 1.35, C.bright, 0.7)
    arc(r, 5, a + 1.45, a + 1.55, C.bright, 0.75)
    arc(r, 5, a + 1.62, a + 1.68, C.bright, 0.5)
  end
end

function paint.outer()
  arc(U.outer, 0.8, 0, TAU, C.bright, 0.55)
  ticks(96, U.outer - 3, U.outer - 0.8, 8, C.bright, 0.55)
  for i = 0, 1 do
    local a = i * math.pi
    lit(U.outer, 2, a, a + 0.75, C.bright, C.glow)
    arc(U.outer + 3.5, 0.8, a + 0.2, a + 1.3, C.bright, 0.6)
    set(C.bright)
    lg.push()
    lg.rotate(a + 1.36)
    lg.rectangle("fill", U.outer + 2, -1.2, 3, 2.4)
    lg.pop()
  end
end

local function plate(edge, glow, top, low)
  local p = U.plate
  Paint.halo(W.plate(0), 4, 2, glow, 0.1, 1.5)
  set(C.dark, 0.95)
  lg.polygon("fill", W.plate(0))
  outline(W.plate(0), 1.6, edge)
  shaded(W.plate(2.4), top, low)
  outline(W.plate(2.4), 0.7, edge, 0.55)
  -- a brighter edge at the upper right and lower left, like a part of a machine
  local l, t, r, b = Paint.edges(p.w, p.h)
  local n = p.nick
  set(edge)
  lg.setLineWidth(2.6)
  lg.line(r - 15, t + 0.2, r - n, t + 0.2, r - 0.2, t + n, r - 0.2, t + 9)
  lg.line(l + 15, b - 0.2, l + n, b - 0.2, l + 0.2, b - n, l + 0.2, b - 9)
end

function paint.plate() plate(C.bright, C.glow, C.plate[1], C.plate[2]) end
function paint.hot() plate(C.hot[1], C.hot[2], C.hotPlate[1], C.hotPlate[2]) end

local function label(text, x, y, w, sizes, c, edge, alpha) Paint.label(text, x, y, w, U.font, sizes, c, edge, alpha) end
-- The key beside a command: on a touch screen only the middle has one, the button A of src/scenes/battle.lua
function W.hinted(b) return Input.hint(b.dir or "primary") or not b.dir and Input.device == "touch" and "A" or nil end
-- The button of a controller is a picture, larger than the name of a key: it stands on the lower edge, `low` px further
-- down, and the word keeps its place.
function W.hint(b, x, y, c, alpha, low)
  local s = W.hinted(b)
  if not s then return end
  local sign = Pads.isSign(s)
  local f = sign and App.fonts.buttons or App.fonts.tiny
  if sign then y = y + low end
  x, y = Paint.whole(x - f:getWidth(s) / 2), Paint.whole(y - f:getHeight() / 2)
  lg.setFont(f)
  if sign then
    set(C.edge, alpha)
    lg.print(Pads.back(s), x, y)
  end
  set(sign and C.letters or c, alpha)
  lg.print(s, x, y)
end

-- How far the word of a plate moves up for what is below it
function W.lift(b, by)
  local s = W.hinted(b)
  return s and not Pads.isSign(s) and by or 0
end

-- cx, cy: the middle; buttons: those around it; choice: the id of the chosen one, nil: the middle; active: may be used
-- now; t: seconds
local out, last = {}, 0
local size = 2 * (U.outer + 12)
local function part(name) return picture("wheel." .. name, size, size, paint[name]) end
local function board(name) return picture("wheel." .. name, U.plate.w + 24, U.plate.h + 24, paint[name]) end

-- Makes its pictures and letters before it is seen
function W.prepare(buttons)
  for _, name in ipairs({ "base", "inner", "outer", "chosen", "frame", "towards" }) do
    part(name)
  end
  for _, name in ipairs({ "hot", "plate" }) do
    board(name)
  end
  for _, b in ipairs(buttons) do
    Paint.fitting(T(b.label), U.plate.w - 8, U.font, U.plate.letters)
  end
  Paint.fitting(T(U.center.label), 2 * U.reach[1] - U.plate.w - 3, U.font, U.letters)
end

function W.draw(cx, cy, buttons, choice, active, t)
  local dt = Layout.clamp(t - last, 0, 0.1)
  last = t
  local alpha = active and 1 or U.asleep
  local pulse = 0.85 + 0.15 * math.sin(t * U.pulse)
  lg.push("all")
  put(part("base"), cx, cy, 0, alpha)
  put(part("inner"), cx, cy, active and t * U.turn[1] or 0, alpha)
  put(part("outer"), cx, cy, active and t * U.turn[2] or 0, alpha)
  local middle = active and not choice
  put(part(middle and "chosen" or "frame"), cx, cy, 0, alpha * (middle and pulse or 1))
  for _, b in ipairs(buttons) do
    if active and choice == b.id then put(part("towards"), cx, cy, math.rad(b.angle), pulse) end
  end
  for _, b in ipairs(buttons) do
    local on = active and choice == b.id
    out[b.id] = Layout.clamp((out[b.id] or 0) + (on and dt or -dt) / U.plate.time, 0, 1)
    local x, y = W.spot(b, out[b.id])
    x, y = cx + x, cy + y
    put(board(on and "hot" or "plate"), x, y, 0, alpha)
    local ly = y - W.lift(b, View.sharp and 3 or 4)
    label(T(b.label), x, ly, U.plate.w - 8, U.plate.letters, C.letters, on and C.hotEdge or C.edge, alpha)
    W.hint(b, x, y + (View.sharp and 7.5 or 6.5), on and C.letters or C.hint, alpha, 7)
  end
  local ly, wide = cy - (W.hinted(U.center) and 3 or 0), 2 * U.reach[1] - U.plate.w - 3
  label(T(U.center.label), cx, ly, wide, U.letters, C.letters, middle and C.hotEdge or C.edge, alpha)
  W.hint(U.center, cx, cy + 13, middle and C.hot[1] or C.hint, alpha, 5)
  lg.pop()
end

return W
