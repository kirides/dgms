-- A speech balloon as the games draw it on a screen of 256 x 192: the balloon with the portrait, the name on its plate
-- and a tail towards the one who speaks. Balloon, plate and tail are drawn here as smooth shapes (data/ui/balloon.lua)
-- and kept as pictures; where things stand, portrait and letters: content.game.talk, see data/games/<id>/talk.lua.
local App = require("src.app")
local Cache = require("src.cache")
local G = require("src.gfx")
local T = require("src.ui.romtext")
local Marked = require("src.ui.marked")
local Layout = require("src.ui.layout")
local B = {}

-- How it looks: what the theme names as `balloon`, else what the game names as talk.look, else data/ui/balloon.lua
function B.look()
  local theme = require("src.ui.theme").get()
  if theme and theme.balloon then return require(theme.balloon) end
  local talk = App.content and App.content.game and App.content.game.talk
  return require(talk and talk.look or "data.ui.balloon")
end
local U = setmetatable({}, { __index = function(_, k) return B.look()[k] end })

function B.has()
  local c = App.content
  return c.game and c.game.talk ~= nil and c.battleParts ~= nil and c.menuSprite ~= nil
end

local clamp = Layout.clamp

-- Where it stands for a speaker who covers x, y, w, h of the screen: above, or below if he is in the upper half
-- (0x020A7554). In pixels; the balloon itself begins 8 pixels further in. Then where the tail begins, and whether it
-- points up (0x0208E90C). W x H: size of the screen. top: it stays below this line if there is room, for the window of
-- a scene.
local function lowest(H, top) return math.min(top and math.ceil(top / 8) or 0, math.floor((H - 64) / 8)) end
function B.place(x, y, w, h, W, H, top)
  W, H = W or 256, H or 192
  local mx = x + math.floor(w / 2)
  local X = clamp(math.floor(mx / 8) - 11, 0, math.floor((W - 200) / 8))
  local over, under = math.floor(y / 8) - 11, math.floor((y + h) / 8) + 3
  local least = math.max(1, lowest(H, top))
  local above = y + math.floor(h / 2) > H / 2
  -- without room above it goes below, on the DS only where a window is in the way
  if above and over < least and (top or under <= math.floor((H - 64) / 8)) then above = false end
  local Y = clamp(above and over or under, least, math.floor((H - 64) / 8))
  local d = mx - X * 8
  local tail = d < 0x40 and X * 8 + 0x29 or d <= 0x77 and mx - 8 or X * 8 + 0x6F
  if top then return X * 8, Y * 8, tail, not above end
  return X * 8, Y * 8, tail, y + math.floor(h / 2) < Y * 8
end

-- How far down the head of a speaker has to be, so that the balloon has room above it
function B.room() return 12 * 8 end

-- The places for words that nobody on the screen says (0x021270DC): left, middle and right, above and below. k: 0 to 5
function B.fixed(k, W, H, top)
  return math.floor((W - 184) / 8 * (k % 3) / 2) * 8, k < 3 and lowest(H, top) * 8 or math.floor((H - 64) / 8) * 8
end

-- The first n letters of a text in lines, at most `most` lines: the last ones that are written by then
function B.written(text, n, most)
  local lines, line = {}, ""
  for ch in text:gmatch("[%z\1-\127\194-\244][\128-\191]*") do
    if n and n <= 0 then break end
    if n then n = n - 1 end
    if ch == "\n" then
      lines[#lines + 1], line = line, ""
    else
      line = line .. ch
    end
  end
  lines[#lines + 1] = line
  while #lines > most do
    table.remove(lines, 1)
  end
  return lines
end

local images = setmetatable({}, { __mode = "k" })
function B.picture(p, x, y, w, h, sx, sy)
  local lg = love.graphics
  local image = images[p]
  if not image then
    image = G.fresh(p.w, p.h, p.rgba)
    image:setFilter("nearest", "nearest")
    images[p] = image
  end
  lg.setColor(1, 1, 1)
  lg.draw(image, lg.newQuad(sx or 0, sy or 0, w, h, p.w, p.h), x, y)
end

-- Number of the menu sprite with the face of a species
function B.face(id)
  local s = App.content.species[id]
  return s and s.face
end

-- Outline of a box with round ends, or with round corners if it has `corner`, as x, y, x, y, ...: `inset` px inside its
-- edge, `top` px below its upper one and `bottom` px above its lower one
function B.box(b, inset, top, bottom)
  local out, n = {}, U.segments
  local x0, x1, y0, y1 = b.x + inset, b.x + b.w - inset, b.y + (top or inset), b.y + b.h - (bottom or inset)
  if b.corner then
    local r = math.max(1, b.corner - inset)
    for q = 0, 3 do -- right below, left below, left above, right above
      local cx, cy = (q == 0 or q == 3) and x1 - r or x0 + r, q < 2 and y1 - r or y0 + r
      for i = 0, n do
        local a = math.pi / 2 * (q + i / n)
        out[#out + 1] = cx + math.cos(a) * r
        out[#out + 1] = cy + math.sin(a) * r
      end
    end
    return out
  end
  local rx, ry, cy = math.max(1, b.round - inset), (y1 - y0) / 2, (y0 + y1) / 2
  for side = 0, 1 do
    local cx = side == 0 and x1 - rx or x0 + rx
    for i = 0, 2 * n do
      local a = math.pi * (side - 0.5 + i / (2 * n))
      out[#out + 1] = cx + math.cos(a) * rx
      out[#out + 1] = cy + math.sin(a) * ry
    end
  end
  return out
end

-- The tail as rows { half its width, distance from the edge of the balloon }, from inside the balloon to the tip
function B.tail(inset)
  local t, out = U.tail, {}
  local function wide(v)
    local curve = v < t.curve and t.flare * (1 - v / t.curve) ^ 3 or 0
    return t.half * (1 - v) ^ (t.power or 1) + curve
  end
  for i = 0, t.steps do
    local v = i / t.steps
    local slope = (wide(math.min(1, v + 0.01)) - wide(math.max(0, v - 0.01)))
      / ((math.min(1, v + 0.01) - math.max(0, v - 0.01)) * t.length)
    local long = math.sqrt(1 + slope * slope) -- straight inwards from the edge
    local w, y = wide(v) - inset / long, v * t.length + inset * slope / long
    if w <= 0 then
      local last = out[#out]
      if last then
        local k = last[1] / (last[1] - w)
        out[#out + 1] = { 0, last[2] + (y - last[2]) * k }
      end
      break
    end
    out[#out + 1] = { w, y }
  end
  table.insert(out, 1, { out[1] and out[1][1] or 0, -U.tail.half })
  return out
end

-- Filled shapes; in smooth ones a line of the same colour softens the edge.
local function fill(points, soft)
  local lg = love.graphics
  lg.polygon("fill", points)
  if soft then
    local n = #points
    points[n + 1], points[n + 2] = points[1], points[2]
    lg.line(points)
  end
end

local function fillTail(rows, x, y, dir, soft)
  local lg, left, right = love.graphics, {}, {}
  for i, r in ipairs(rows) do
    local n = rows[i + 1]
    if n then
      local a, b = y + dir * r[2], y + dir * n[2]
      if n[1] > 0 then
        lg.polygon("fill", x - r[1], a, x + r[1], a, x + n[1], b, x - n[1], b)
      else
        lg.polygon("fill", x - r[1], a, x + r[1], a, x, b)
      end
    end
    left[2 * i - 1], left[2 * i], right[2 * i - 1], right[2 * i] = x - r[1], y + dir * r[2], x + r[1], y + dir * r[2]
  end
  if soft then
    lg.line(left)
    lg.line(right)
  end
end

-- The empty balloon as a picture with k px for each of the original's; with one they stay pixels. tail: where from its
-- corner, nil: none
local kept, scale, looked
local quads = {} -- the pieces of a balloon whose tail slides, by its place
local function name(tail, up) return tail == "plate" and tail or (tail or "-") .. (up and "u" or "d") end
local function made(tail, up, k)
  return scale == k and looked == B.look() and kept ~= nil and kept:get(name(tail, up)) ~= nil
end

-- "plate" as tail: only the name plate, which lies over the portrait
local function shape(tail, up, k)
  if scale ~= k or looked ~= B.look() then
    if kept then kept:clear() end
    kept = Cache.images(
      U.keep,
      function() return 4 * love.graphics.getPixelWidth() * love.graphics.getPixelHeight() end
    )
    scale, looked, quads = k, B.look(), {}
  end
  local key = name(tail, up)
  local have = kept:get(key)
  if have then return have end
  local lg, R, soft = love.graphics, U.room, k > 1
  local canvas, old = lg.newCanvas(R[3] * k, R[4] * k, { dpiscale = 1 }), lg.getCanvas()
  lg.push("all")
  lg.reset()
  lg.setCanvas(canvas)
  lg.clear(0, 0, 0, 0)
  lg.scale(k)
  lg.translate(-R[1], -R[2])
  lg.setLineStyle("smooth")
  lg.setLineJoin("none")
  lg.setLineWidth(1 / k)
  local b, r = U.body, U.ring
  for _, l in ipairs(tail == "plate" and U.plate.layers or {}) do
    lg.setColor(l.colour)
    fill(B.box(U.plate, l.inset, l.top, l.bottom), soft)
  end
  if tail ~= "plate" and r.edge then -- the outline around the ring; the balloon covers what lies inside of it
    local reach = r.r + r.w / 2 + r.edge
    lg.setColor(b.layers[1].colour)
    lg.circle("fill", r.x, r.y, reach, 64)
    if soft then lg.circle("line", r.x, r.y, reach, 64) end
  end
  for _, l in ipairs(tail == "plate" and {} or b.layers) do
    lg.setColor(l.colour)
    fill(B.box(b, l.inset, l.top, l.bottom), soft)
    if tail and not l.body then
      fillTail(B.tail(l.tail or l.inset), tail + U.tail.middle, up and b.y + 1 or b.y + b.h - 1, up and -1 or 1, soft)
    end
  end
  if tail ~= "plate" then -- where the portrait goes, there also without one
    lg.setColor(r.above)
    lg.circle("fill", r.x, r.y, r.r, 64)
    lg.setColor(r.below)
    lg.arc("fill", "closed", r.x, r.y, r.r, r.level, math.pi - r.level, 32)
    lg.setColor(r.colour)
    lg.setLineWidth(r.w)
    lg.circle("line", r.x, r.y, r.r, 64)
  end
  lg.setCanvas(old)
  lg.pop()
  canvas:setFilter("nearest", "nearest")
  return kept:put(key, canvas)
end

-- Between its round ends a balloon looks the same everywhere, and the tail can slide: there a balloon with its tail in
-- the middle and one without make up all others. Each picture costs a small device a visible moment, and there would be
-- one for every place somebody speaks from. Gives the part around the tail, x from and to, and the tail in the middle;
-- nil: this place needs a picture of its own.
function B.slides(tail)
  local b, t, r = U.body, U.tail, U.ring
  local round, reach = b.corner or b.round, t.half + t.flare + 2
  -- one px less, which the smooth edges need, and not over the portrait
  local from, to = math.ceil(math.max(b.x + round, r.x + r.r + r.w)) + 1, math.floor(b.x + b.w - round) - 1
  local x0, x1 = math.floor(tail + t.middle - reach), math.ceil(tail + t.middle + reach)
  if tail % 1 ~= 0 or x0 < from or x1 > to then return nil end
  return x0, x1, math.floor((from + to) / 2 - t.middle)
end

-- Draws the pictures of a balloon, put(image, quad, x): x px from the left edge of the picture
local function pieces(tail, up, k, put)
  local x0, x1, middle
  if tail then
    x0, x1, middle = B.slides(tail)
  end
  if not x0 then return put(shape(tail, tail and up, k)) end
  local plain, with, R = shape(nil, nil, k), shape(middle, up, k), U.room
  local q = quads[tail]
  if not q then
    local w, h, lg = plain:getWidth(), plain:getHeight(), love.graphics
    local a, b = (x0 - R[1]) * k, (x1 - R[1]) * k
    q = {
      lg.newQuad(0, 0, a, h, w, h),
      lg.newQuad(a + (middle - tail) * k, 0, b - a, h, w, h),
      lg.newQuad(b, 0, w - b, h, w, h),
    }
    quads[tail] = q
  end
  put(plain, q[1], 0)
  put(with, q[2], x0 - R[1])
  put(plain, q[3], x1 - R[1])
end

-- Makes one of the pictures that most balloons need, before somebody speaks. true: all are there
function B.warm(k)
  local _, _, middle = B.slides(math.floor(U.body.x + U.body.w / 2 - U.tail.middle))
  local left = 0x29 -- the tail at the edge, see B.place
  local list = { { nil, nil }, { "plate" }, { middle, false }, { middle, true } }
  if not B.slides(left) then
    list[5], list[6] = { left, false }, { left, true }
  end
  for i = 1, #list do
    local tail, up = list[i][1], list[i][2]
    if (tail or i == 1) and not made(tail, up, k) then
      shape(tail, up, k)
      return false
    end
  end
  return true
end

-- All but the letters. face: number of a menu sprite; tail: nil for none; k: px of the window for each px here, for
-- smooth edges
function B.frame(X, Y, tail, up, face, plate, k)
  local c, t, lg = App.content, App.content.game.talk, love.graphics
  k = k or 1
  local function put(image, quad, x)
    lg.setColor(1, 1, 1)
    lg.setBlendMode("alpha", "premultiplied")
    if quad then
      lg.draw(image, quad, X + U.room[1] + x, Y + U.room[2], 0, 1 / k)
    else
      lg.draw(image, X + U.room[1], Y + U.room[2], 0, 1 / k)
    end
    lg.setBlendMode("alpha")
  end
  pieces(tail and tail - X, up, k, put)
  face = face and c.menuSprite(face)
  if face then
    G.fieldSprite(face, 0, 0, X + t.portrait.x, Y + t.portrait.y)
    if k > 1 then -- its lower edge has steps; hair may stand out above
      local r = U.ring
      lg.setColor(r.colour)
      lg.setLineStyle("smooth")
      lg.setLineWidth(r.w)
      lg.arc("line", "open", X + r.x, Y + r.y, r.r, r.front, math.pi - r.front, 48)
      lg.setLineWidth(1)
    end
  end
  if plate then put(shape("plate", nil, k)) end
end

-- The arrow when a page is full, x, y: its upper left corner; ticks: steps since the words came
function B.next(x, y, ticks, k)
  local lg, n = love.graphics, U.next
  y = y - n.rise + math.floor(ticks / n.beat) % 2
  lg.push("all")
  lg.setLineStyle("smooth")
  lg.setLineJoin("none")
  lg.setLineWidth(1 / k)
  for _, l in ipairs(n.layers) do
    local i = l.inset
    lg.setColor(l.colour)
    fill({
      x + i,
      y + i,
      x + n.w - i,
      y + i,
      x + n.w - i,
      y + n.side + i * 0.1,
      x + n.w / 2,
      y + n.h - i * 1.3,
      x + i,
      y + n.side + i * 0.1,
    }, k > 1)
  end
  lg.pop()
end

function B.name(name, X, Y)
  local c, t = App.content, App.content.game.talk
  local f = c.battleParts.font(t.name.font)
  T.print(f, name, X + t.name.x, Y + t.name.y, f.palette)
end

-- marks, before: of src/ui/marked.lua, the colours of the letters and how many come before these lines
local styles = setmetatable({}, { __mode = "k" })
local function style(f, k)
  local m, p = U.marks[k], f.palette
  if m.letters then return m.letters end
  styles[f] = styles[f] or {}
  if not styles[f][k] then styles[f][k] = p and p[m[1]] and { p[m[1]], p[m[2]] } or false end
  return styles[f][k]
end

function B.lines(lines, X, Y, marks, before)
  local c, t = App.content, App.content.game.talk
  local f = c.battleParts.font(t.text.font)
  for i, l in ipairs(lines) do
    local x, y = X + t.text.x, Y + t.text.y + (i - 1) * 16
    for _, r in ipairs(Marked.runs(l, marks, before)) do
      x = T.print(f, r[2], x, y, r[1] > 0 and style(f, r[1]) or U.letters)
    end
    before = (before or 0) + Marked.letters(l)
  end
end

-- A text in lines as wide as the balloon, in the letters of the game
function B.wrap(text)
  local t, out = App.content.game.talk, {}
  local f = App.content.battleParts.font(t.text.font)
  for line in (text .. "\n"):gmatch("(.-)\n") do
    if T.width(f, line) <= t.text.w then
      out[#out + 1] = line
    else
      for _, l in ipairs(T.wrap(f, line, t.text.w)) do
        out[#out + 1] = l
      end
    end
  end
  return out
end

-- at: { x, y, w, h } of the speaker; said = { text, name, face = menu sprite }; n: letters written by now, nil = all
function B.draw(at, said, n)
  local t, X, Y, tail, up = App.content.game.talk, B.place(at[1], at[2], at[3], at[4])
  local named = said.name and said.name ~= ""
  B.frame(X, Y, tail, up, said.face, named)
  if named then B.name(said.name, X, Y) end
  B.lines(B.written(said.text, n, t.text.lines), X, Y)
end

return B
