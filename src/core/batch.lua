-- Fewer draw calls. LÖVE sends things that follow each other to the graphics chip in one call as long as they use the
-- same texture; all shapes count as one texture, and each font as one. Rows of a list go plate, icon, letters, plate,
-- icon, letters, so each row would cost three calls or more. Between begin() and finish() everything that is drawn is
-- noted first, and drawn at the end: each piece joins the last call with its texture, if nothing that was drawn since
-- lies where the piece goes. The picture is the same px for px.
--
-- What is hidden under something opaque is left out, and large pictures and boxes are cut around it.
--
-- It takes the place of the functions of love.graphics, so no screen has to know. What it can't put off (a shader, a
-- SpriteBatch, a stencil) is drawn at once, after all that was noted before it.
if jit then jit.off(true, true) end -- many short loops of changing length: compiling them costs more than it saves
local B = { grouped = true, noted = 0, hidden = 0 }
local lg = love and love.graphics
local real = {} -- the functions of LÖVE
local mine = {} -- those that take their place while pieces are noted
local Draw = require("src.cpp").find("dgms.draw") -- text in C++, where the engine has it: tools/vita/draw.cpp
local ceil, floor, min, max, abs = math.ceil, math.floor, math.min, math.max, math.abs

local active = false -- between begin and finish
local noting = false -- and drawing to the picture itself, without a shader
local target -- its canvas, nil: the window

-- The state of love.graphics. While pieces are noted it is kept only here, which is much faster; sync() hands it to LÖVE
-- before something is drawn at once. smaller, larger: the filter of new pictures. The last six are the transformation: x, y of a piece go to a * x + c * y + e and
-- b * x + d * y + f, in px of the canvas.
-- stylua: ignore
local NAMES = {
  "red", "green", "blue", "alpha", "font", "width", "style", "join", "blend", "how", "sx", "sy", "sw", "sh", "shader",
  "canvas", "smaller", "larger", "a", "b", "c", "d", "e", "f",
}
local now = {}
local stack, depth = {}, 0

local spot -- what pieces note of the transformation: { a, b, c, d, e, f }, nil after a change
local spots, spotsUsed = {}, 0
local round = 0 -- goes up with each flush: what was noted before is void

local ops, opsUsed = {}, 0 -- pieces, reused in the next picture
local groups, count = {}, 0 -- { tex, blend, ..., n, [i] = piece, boxes = { x0, y0, x1, y1, ... }, m = numbers in it }

local SHAPE = "shape"
local WORTH = 1500 -- px of an opaque box from which on it is asked what lies under it
local BIG = 40000 -- px from which on a piece is cut
local EDGE = 0.01 -- px: smaller differences are only rounding

local function place()
  spotsUsed = spotsUsed + 1
  local s = spots[spotsUsed]
  if not s then
    s = {}
    spots[spotsUsed] = s
  end
  s.a, s.b, s.c, s.d, s.e, s.f = now.a, now.b, now.c, now.d, now.e, now.f
  s.straight = now.b == 0 and now.c == 0
  spot = s
  return s
end

local moved
local function transform(s)
  real.origin()
  if s.b == 0 and s.c == 0 then
    real.translate(s.e, s.f)
    real.scale(s.a, s.d)
  else
    moved = moved or love.math.newTransform()
    moved:setMatrix(s.a, s.c, 0, s.e, s.b, s.d, 0, s.f, 0, 0, 1, 0, 0, 0, 0, 1)
    real.replaceTransform(moved)
  end
end

local away = false -- LÖVE draws to another canvas
local function toCanvas(canvas)
  if canvas then
    real.setCanvas(canvas)
  else
    real.setCanvas()
  end
  away = canvas ~= target
end

local function sync()
  if away or now.canvas ~= target then toCanvas(now.canvas) end
  real.setColor(now.red, now.green, now.blue, now.alpha)
  if now.font then real.setFont(now.font) end
  real.setLineWidth(now.width)
  real.setLineStyle(now.style)
  real.setLineJoin(now.join)
  real.setBlendMode(now.blend, now.how)
  if now.sx then
    real.setScissor(now.sx, now.sy, now.sw, now.sh)
  else
    real.setScissor()
  end
  if now.shader then
    real.setShader(now.shader)
  else
    real.setShader()
  end
  transform(now)
end

-- Grouping --------------------------------------------------------------------

local function meets(g, x0, y0, x1, y1)
  if x0 >= g.x1 or x1 <= g.x0 or y0 >= g.y1 or y1 <= g.y0 then return false end
  local b = g.boxes
  for i = 1, g.m, 4 do
    if x0 < b[i + 2] and x1 > b[i] and y0 < b[i + 3] and y1 > b[i + 1] then return true end
  end
  return false
end

local function fits(g, op)
  if g.tex ~= op.tex or g.blend ~= op.blend or g.how ~= op.how then return false end
  if g.filter ~= op.filter or g.filter2 ~= op.filter2 then return false end
  local sx = op.sx
  if not sx then return not g.sx end
  return g.sx == sx and g.sy == op.sy and g.sw == op.sw and g.sh == op.sh
end

local function add(g, op)
  g.n = g.n + 1
  g[g.n] = op
  local x0, y0, x1, y1, b, m = op.x0, op.y0, op.x1, op.y1, g.boxes, g.m
  g.x0, g.y0, g.x1, g.y1 = min(g.x0, x0), min(g.y0, y0), max(g.x1, x1), max(g.y1, y1)
  -- letters are drawn several times almost at the same spot, for their outlines: that stays one box
  if m > 0 then
    local X0, Y0, X1, Y1 = min(b[m - 3], x0), min(b[m - 2], y0), max(b[m - 1], x1), max(b[m], y1)
    local both = (b[m - 1] - b[m - 3]) * (b[m] - b[m - 2]) + (x1 - x0) * (y1 - y0)
    if (X1 - X0) * (Y1 - Y0) <= both then
      b[m - 3], b[m - 2], b[m - 1], b[m] = X0, Y0, X1, Y1
      return
    end
  end
  b[m + 1], b[m + 2], b[m + 3], b[m + 4] = x0, y0, x1, y1
  g.m = m + 4
end

-- An empty piece with the state it is drawn in
local function piece(draw, tex)
  opsUsed = opsUsed + 1
  local op = ops[opsUsed]
  if not op then
    op = {}
    ops[opsUsed] = op
  end
  op.draw, op.tex = draw, tex
  op.red, op.green, op.blue, op.alpha = now.red, now.green, now.blue, now.alpha
  op.blend, op.how = now.blend, now.how
  op.spot = spot or place()
  op.font, op.line, op.solid, op.points, op.around, op.cx0, op.filter = nil, false, false, nil, nil, nil, nil
  op.filter2, op.parts = nil, nil
  return op
end

-- Notes a piece that lies in x, y, w, h before the transformation; more: px around it. False: nothing of it is seen
local function note(op, x, y, w, h, more)
  local s = op.spot
  local x0, y0, x1, y1
  if s.straight then
    x0, y0, x1, y1 = s.a * x + s.e, s.d * y + s.f, s.a * (x + w) + s.e, s.d * (y + h) + s.f
    if x0 > x1 then
      x0, x1 = x1, x0
    end
    if y0 > y1 then
      y0, y1 = y1, y0
    end
  else
    x0, y0, x1, y1 = 1e9, 1e9, -1e9, -1e9
    for i = 0, 3 do
      local px, py = i % 2 == 0 and x or x + w, i < 2 and y or y + h
      local X, Y = s.a * px + s.c * py + s.e, s.b * px + s.d * py + s.f
      x0, y0, x1, y1 = min(x0, X), min(y0, Y), max(x1, X), max(y1, Y)
    end
  end
  if more then
    x0, y0, x1, y1 = x0 - more, y0 - more, x1 + more, y1 + more
  end
  -- the px it can reach
  x0, y0, x1, y1 = ceil(x0 - 0.5 - EDGE), ceil(y0 - 0.5 - EDGE), ceil(x1 - 0.5 + EDGE), ceil(y1 - 0.5 + EDGE)
  local sx = now.sx
  if sx then
    -- a side of the scissor that cuts nothing off does not count: labels of one row then belong together
    local sy = now.sy
    local ex, ey = sx + now.sw, sy + now.sh
    local left, top, right, bottom = x0 < sx, y0 < sy, x1 > ex, y1 > ey
    if left or top or right or bottom then
      x0, y0, x1, y1 = max(x0, sx), max(y0, sy), min(x1, ex), min(y1, ey)
      op.sx, op.sy = left and sx or 0, top and sy or 0
      op.sw, op.sh = (right and ex or 16384) - op.sx, (bottom and ey or 16384) - op.sy
    else
      op.sx, op.sy, op.sw, op.sh = nil, nil, nil, nil
    end
  else
    op.sx, op.sy, op.sw, op.sh = nil, nil, nil, nil
  end
  if x1 <= x0 or y1 <= y0 then
    opsUsed, B.last = opsUsed - 1, nil -- nothing of it can be seen
    return false
  end
  op.x0, op.y0, op.x1, op.y1 = x0, y0, x1, y1
  B.last = op
  for i = count, 1, -1 do
    local g = groups[i]
    if fits(g, op) then
      add(g, op)
      return true
    end
    if meets(g, x0, y0, x1, y1) then break end
  end
  count = count + 1
  local g = groups[count]
  if not g then
    g = { boxes = {} }
    groups[count] = g
  end
  g.tex, g.blend, g.how, g.sx, g.sy, g.sw, g.sh = op.tex, op.blend, op.how, op.sx, op.sy, op.sw, op.sh
  g.filter, g.filter2, g.n, g.m = op.filter, op.filter2, 0, 0
  g.x0, g.y0, g.x1, g.y1 = x0, y0, x1, y1
  add(g, op)
  return true
end

-- Hidden pieces ---------------------------------------------------------------

local MOST = 10 -- opaque boxes that are looked at
local PARTS = 16 -- pieces a picture is cut into
local covers, covered = {}, 0

-- Keeps the largest ones
local function cover(x0, y0, x1, y1)
  local area = (x1 - x0) * (y1 - y0)
  if x1 <= x0 or area < WORTH then return end
  local i
  if covered < MOST then
    covered = covered + 1
    i = covered
  else
    i = 1
    for k = 2, MOST do
      if covers[k].area < covers[i].area then i = k end
    end
    if covers[i].area >= area then return end
  end
  local c = covers[i] or {}
  covers[i] = c
  c.x0, c.y0, c.x1, c.y1, c.area = x0, y0, x1, y1, area
end

local function under(op)
  for i = 1, covered do
    local c = covers[i]
    if op.x0 >= c.x0 and op.y0 >= c.y0 and op.x1 <= c.x1 and op.y1 <= c.y1 then return true end
  end
  return false
end

-- What is left of a large piece, as boxes { x0, y0, x1, y1 }; nil: all of it, or cutting is not worth it
local function rest(op)
  local parts, least = nil, (op.x1 - op.x0) * (op.y1 - op.y0) / 50
  for i = 1, covered do
    local c = covers[i]
    if min(c.x1, op.x1) - max(c.x0, op.x0) > 0 and min(c.y1, op.y1) - max(c.y0, op.y0) > 0 and c.area >= least then
      local new = {}
      for _, p in ipairs(parts or { { op.x0, op.y0, op.x1, op.y1 } }) do
        local x0, y0, x1, y1 = p[1], p[2], p[3], p[4]
        local a, b, d, e = max(c.x0, x0), max(c.y0, y0), min(c.x1, x1), min(c.y1, y1)
        if a >= d or b >= e then
          new[#new + 1] = p
        else
          if b > y0 then new[#new + 1] = { x0, y0, x1, b } end
          if a > x0 then new[#new + 1] = { x0, b, a, e } end
          if d < x1 then new[#new + 1] = { d, b, x1, e } end
          if e < y1 then new[#new + 1] = { x0, e, x1, y1 } end
        end
      end
      if #new <= PARTS then parts = new end
    end
  end
  return parts
end

local function hide()
  covered = 0
  for i = count, 1, -1 do
    local g = groups[i]
    for k = g.n, 1, -1 do
      local op = g[k]
      if covered > 0 then
        if under(op) then
          op.draw = nil
          B.hidden = B.hidden + 1
        elseif op.solid then
          op.parts = rest(op)
        end
      end
      if op.cx0 and op.draw then
        cover(max(op.cx0, op.x0), max(op.cy0, op.y0), min(op.cx1, op.x1), min(op.cy1, op.y1))
      end
    end
  end
end

-- Drawing ---------------------------------------------------------------------

local part -- a quad
local function pieces(op)
  real.origin()
  for _, p in ipairs(op.parts) do
    if op.tex == SHAPE then
      real.rectangle("fill", p[1], p[2], p[3] - p[1], p[4] - p[2])
    else -- one px of the picture for each of the screen
      local w, h = op.p1:getDimensions()
      part = part or real.newQuad(0, 0, 1, 1, 1, 1)
      part:setViewport(p[1] - op.fromX, p[2] - op.fromY, p[3] - p[1], p[4] - p[2], w, h)
      real.draw(op.p1, part, p[1], p[2])
    end
  end
end

local function clear()
  for i = 1, count do
    local g = groups[i]
    for k = 1, g.n do
      local op = g[k]
      if op.free then
        op.free:release()
        op.free = nil
      end
      op.p1, op.tex = nil, nil -- the rest is written anew
      g[k] = nil
    end
    g.tex, g.n, g.m = nil, 0, 0
  end
  count, opsUsed, spotsUsed, spot, B.last, round = 0, 0, 0, nil, nil, round + 1
end

local function drawGroup(group)
  local where, red, green, blue, alpha, width, style, join, font
  for k = 1, group.n do
    local op = group[k]
    if op.draw then
      if red ~= op.red or green ~= op.green or blue ~= op.blue or alpha ~= op.alpha then
        red, green, blue, alpha = op.red, op.green, op.blue, op.alpha
        real.setColor(red, green, blue, alpha)
      end
      if op.parts then
        pieces(op)
        where = nil
      else
        if where ~= op.spot then
          where = op.spot
          transform(where)
        end
        if op.line then
          if width ~= op.width then
            width = op.width
            real.setLineWidth(width)
          end
          if style ~= op.style then
            style = op.style
            real.setLineStyle(style)
          end
          if join ~= op.join then
            join = op.join
            real.setLineJoin(join)
          end
        end
        if op.font and op.font ~= font then
          font = op.font
          real.setFont(font)
        end
        if op.around then
          op.draw(op)
          red = nil
        elseif op.points then -- LÖVE counts the arguments here
          if op.p1 then
            op.draw(op.p1, op.points)
          else
            op.draw(op.points)
          end
        else
          op.draw(op.p1, op.p2, op.p3, op.p4, op.p5, op.p6, op.p7, op.p8, op.p9, op.p10, op.p11)
        end
      end
    end
  end
end

-- Draws all that was noted. The state of LÖVE is another one then: sync() after it where that matters
local function flush()
  if count == 0 then return end
  B.noted = B.noted + opsUsed
  hide()
  if away then toCanvas(target) end
  local blend, how
  local cut = true
  real.setShader()
  for i = 1, count do
    local group = groups[i]
    if group.sx then
      real.setScissor(group.sx, group.sy, group.sw, group.sh)
      cut = true
    elseif cut then
      real.setScissor()
      cut = false
    end
    if blend ~= group.blend or how ~= group.how then
      blend, how = group.blend, group.how
      real.setBlendMode(blend, how)
    end
    if group.filter then
      local x, y = group.tex:getFilter()
      if x ~= group.filter or y ~= group.filter2 then group.tex:setFilter(group.filter, group.filter2) end
    end
    drawGroup(group)
  end
  clear()
end

-- Draws what was noted, and makes LÖVE ready for something that is drawn at once
local function settle()
  flush()
  sync()
end

-- What screens call -----------------------------------------------------------

local function keep(op, p1, p2, p3, p4, p5, p6, p7, p8, p9, p10, p11)
  op.p1, op.p2, op.p3, op.p4, op.p5, op.p6 = p1, p2, p3, p4, p5, p6
  if p7 or p8 or p9 or op.p7 or op.p8 or op.p9 or op.p10 or op.p11 then
    op.p7, op.p8, op.p9, op.p10, op.p11 = p7, p8, p9, p10, p11
  end
end

local function shape(draw, mode)
  local op = piece(draw, SHAPE)
  if mode == "line" then
    op.line, op.width, op.style, op.join = true, now.width, now.style, now.join
  end
  return op
end

-- px that a line reaches beyond its points
local function thick(op)
  if not op.line then return nil end
  local s = op.spot
  return now.width * max(abs(s.a) + abs(s.c), abs(s.b) + abs(s.d)) * (now.join == "miter" and 1 or 0.5) + 1.5
end

local function plain() return now.blend == "alpha" and now.alpha == 1 end

-- Notes that a piece is opaque in this box, when that is worth looking at
local function solidBox(op, x, y, w, h)
  local s = op.spot
  if not s.straight or w * h * abs(s.a * s.d) < WORTH then return end
  op.cx0, op.cy0 = ceil(s.a * x + s.e - 0.5 + EDGE), ceil(s.d * y + s.f - 0.5 + EDGE)
  op.cx1, op.cy1 = ceil(s.a * (x + w) + s.e - 0.5 - EDGE), ceil(s.d * (y + h) + s.f - 0.5 - EDGE)
end

-- The piece noted last hides all that is under this box, which is given like that of love.graphics.rectangle
function B.covers(x, y, w, h)
  local op = B.last
  if noting and op and w > 0 and h > 0 then solidBox(op, x, y, w, h) end
end

local function clean(v) return abs(v % 1 - 0.5) > EDGE end

local function rectangle(mode, x, y, w, h, rx, ry, segments)
  if not noting then return real.rectangle(mode, x, y, w, h, rx, ry, segments) end
  local op = shape(real.rectangle, mode)
  keep(op, mode, x, y, w, h, rx, ry, segments)
  if mode == "fill" and w > 0 and h > 0 and op.spot.straight then
    local s, round = op.spot, rx or 0
    if plain() and w * h > 100 then
      local less = 0.3 * round -- as much as round corners leave open
      solidBox(op, x + less, y + less, w - 2 * less, h - 2 * less)
    end
    op.solid = round == 0
      and w * h * abs(s.a * s.d) >= BIG
      -- it can be cut when no edge goes through the middle of a px, where rounding decides
      and clean(s.a * x + s.e)
      and clean(s.a * (x + w) + s.e)
      and clean(s.d * y + s.f)
      and clean(s.d * (y + h) + s.f)
  end
  note(op, x, y, w, h, thick(op))
end

local function circle(mode, x, y, r, segments)
  if not noting then return real.circle(mode, x, y, r, segments) end
  local op = shape(real.circle, mode)
  keep(op, mode, x, y, r, segments)
  note(op, x - r, y - r, 2 * r, 2 * r, thick(op))
end

local function ellipse(mode, x, y, rx, ry, segments)
  if not noting then return real.ellipse(mode, x, y, rx, ry, segments) end
  ry = ry or rx
  local op = shape(real.ellipse, mode)
  keep(op, mode, x, y, rx, ry, segments)
  note(op, x - rx, y - ry, 2 * rx, 2 * ry, thick(op))
end

local function arc(mode, kind, x, y, r, from, to, segments)
  if not noting then
    if type(kind) == "number" then return real.arc(mode, kind, x, y, r, from, to) end
    return real.arc(mode, kind, x, y, r, from, to, segments)
  end
  local op = shape(real.arc, mode)
  keep(op, mode, kind, x, y, r, from, to, segments)
  if type(kind) == "number" then
    x, y, r = kind, x, y
  end
  note(op, x - r, y - r, 2 * r, 2 * r, thick(op))
end

local function around(op, points)
  local x0, y0, x1, y1 = 1e9, 1e9, -1e9, -1e9
  for i = 1, #points, 2 do
    local x, y = points[i], points[i + 1]
    x0, y0, x1, y1 = min(x0, x), min(y0, y), max(x1, x), max(y1, y)
  end
  note(op, x0, y0, x1 - x0, y1 - y0, thick(op))
end

-- The list may be used again by its owner, so it is copied
local function list(first, ...)
  if type(first) ~= "table" then return { first, ... } end
  local out = {}
  for i = 1, #first do
    out[i] = first[i]
  end
  return out
end

local function polygon(mode, ...)
  if not noting then return real.polygon(mode, ...) end
  local op, points = shape(real.polygon, mode), list(...)
  op.p1, op.points = mode, points
  around(op, points)
end

local function line(...)
  if not noting then return real.line(...) end
  local op, points = shape(real.line, "line"), list(...)
  op.p1, op.points = nil, points
  around(op, points)
end

local sizes = setmetatable({}, { __mode = "k" }) -- of pictures
local PICTURES = { Image = true, Canvas = true, Texture = true }

local function sizeOf(it)
  local s = sizes[it]
  if s == nil then
    s = PICTURES[it:type()] and it:getTextureType() == "2d" and { it:getDimensions() } or false
    sizes[it] = s
  end
  return s
end

local function draw(it, ...)
  if not noting then return real.draw(it, ...) end
  local s = sizeOf(it)
  if not s then
    settle()
    return real.draw(it, ...)
  end
  local op = piece(real.draw, it)
  op.filter, op.filter2 = it:getFilter()
  keep(op, it, ...)
  local quad, x, y, turn, kx, ky, ox, oy, shear, shear2 = ...
  local w, h = s[1], s[2]
  local whole = type(quad) ~= "userdata"
  if whole then
    x, y, turn, kx, ky, ox, oy, shear, shear2 = ...
  else
    local _
    _, _, w, h = quad:getViewport()
  end
  if type(x) == "userdata" or shear and shear ~= 0 or shear2 and shear2 ~= 0 then -- a Transform: nobody uses that
    opsUsed = opsUsed - 1
    settle()
    return real.draw(it, ...)
  end
  x, y, kx, ox, oy = x or 0, y or 0, kx or 1, ox or 0, oy or 0
  ky = ky or kx
  if turn and turn ~= 0 then
    local far = max(abs(ox), abs(w - ox)) * abs(kx) + max(abs(oy), abs(h - oy)) * abs(ky)
    return note(op, x - far, y - far, 2 * far, 2 * far, 1)
  end
  local X, Y = x - ox * kx, y - oy * ky
  note(op, X, Y, w * kx, h * ky)
  local p = op.spot
  if whole and w * h >= BIG and p.straight and abs(p.a * kx - 1) < 1e-4 and abs(p.d * ky - 1) < 1e-4 then
    X, Y = p.a * X + p.e, p.d * Y + p.f
    op.fromX, op.fromY = floor(X + 0.5), floor(Y + 0.5)
    op.solid = abs(X - op.fromX) < EDGE and abs(Y - op.fromY) < EDGE
  end
end

-- Width and height of texts
local texts, known = setmetatable({}, { __mode = "k" }), 0
local function measure(font, text)
  local of = texts[font]
  if not of or known > 4000 then
    if known > 4000 then
      texts, known = setmetatable({}, { __mode = "k" }), 0
    end
    of = { height = font:getHeight() }
    texts[font] = of
  end
  local w = of[text]
  if not w then
    w, known = font:getWidth(text), known + 1
    of[text] = w
  end
  return w, of.height
end

-- Letters are smooth, so they blur when they begin between two px of the screen: they begin on a whole one. HALF: what
-- lies exactly between two goes to the higher one, whatever is lost in the last digits
local HALF = 0.5001
local function begins(s, x, y)
  if s.straight then return (floor(s.a * x + s.e + HALF) - s.e) / s.a, (floor(s.d * y + s.f + HALF) - s.f) / s.d end
  local px, py = floor(s.a * x + s.c * y + s.e + HALF) - s.e, floor(s.b * x + s.d * y + s.f + HALF) - s.f
  local size = s.a * s.d - s.b * s.c
  return (s.d * px - s.c * py) / size, (s.a * py - s.b * px) / size
end

local function letters(draw, text, x, y, limit, align, turn, kx, ky, ox, oy)
  local font = now.font
  local op = piece(draw, font)
  op.font = font
  x, y = begins(op.spot, x, y)
  if limit then
    keep(op, text, x, y, limit, align, turn, kx, ky, ox, oy)
  else
    keep(op, text, x, y, turn, kx, ky, ox, oy)
  end
  local w, h = measure(font, text)
  local rows = 1
  if text:find("\n", 1, true) then
    for _ in text:gmatch("\n") do
      rows = rows + 1
    end
  end
  if limit then
    if w > limit or rows > 1 then
      local _, broken = font:getWrap(text, limit)
      rows = #broken
    end
    if align == "right" or align == "center" then -- a word that is too long sticks out at the left, too
      local out = max(0, w - limit)
      x, w = x - out, max(w, limit) + out
    else
      w = max(w, limit)
    end
  end
  if rows > 1 then h = h * rows * max(1, font:getLineHeight()) end
  kx, ox, oy = kx or 1, ox or 0, oy or 0
  ky = ky or kx
  local more = 2 -- letters reach a little over their room
  if turn and turn ~= 0 then
    local far = (abs(ox) + w) * abs(kx) + (abs(oy) + h) * abs(ky)
    return note(op, x - far, y - far, 2 * far, 2 * far, more)
  end
  note(op, x - ox * kx, y - oy * ky, w * kx, h * ky, more)
end

local function at(x, y)
  local px, py = real.transformPoint(x, y)
  return real.inverseTransformPoint(floor(px + 0.5), floor(py + 0.5))
end

local function print(text, x, y, turn, kx, ky, ox, oy, shear, shear2)
  x, y = x or 0, y or 0
  if noting and type(text) ~= "table" and not shear then
    return letters(real.print, tostring(text), x, y, nil, nil, turn, kx, ky, ox, oy)
  end
  if noting then settle() end
  x, y = at(x, y)
  return real.print(text, x, y, turn, kx, ky, ox, oy, shear, shear2)
end

local function printf(text, x, y, limit, align, turn, kx, ky, ox, oy, shear, shear2)
  if noting and type(text) ~= "table" and not shear then
    return letters(real.printf, tostring(text), x, y, limit, align, turn, kx, ky, ox, oy)
  end
  if noting then settle() end
  x, y = at(x, y)
  return real.printf(text, x, y, limit, align, turn, kx, ky, ox, oy, shear, shear2)
end

local function outlined(op)
  local text, x, y, around, edge, s = op.p1, op.p2, op.p3, op.around, op.edge, op.spot
  real.setColor(edge[1], edge[2], edge[3], op.p4)
  for i = 1, #around, 2 do
    real.print(text, begins(s, x + around[i], y + around[i + 1]))
  end
  real.setColor(op.red, op.green, op.blue, op.alpha)
  real.print(text, begins(s, x, y))
end

-- Letters that are drawn at once: an outline is the same text up to eight times more, and each of them costs as much as
-- the text itself. LÖVE can keep all of them as one Text, with their colours, which is then drawn in one go. That is made
-- for what has been seen often enough: a number that goes up, or a text that fades, is a new one in each frame.
local OFTEN, KEPT = 3, 300 -- times it was drawn plainly; looks of texts per font
local LOOKS = 8 -- per text: it can stand in several places in several colours
local cast = setmetatable({}, { __mode = "k" }) -- by font: { n = number of looks, of = { [text] = its looks } }

local function newText(font) return (lg.newTextBatch or lg.newText)(font) end -- LÖVE 12, LÖVE 11

-- Freed at once: a Text holds the corners of all its letters
local function free(looks)
  for i = 1, #looks do
    if looks[i].text then looks[i].text:release() end
  end
end

-- partX, partY: where between two px of the screen the text lies, on which depends to which px its outline goes
local function castOf(font, text, r, g, b, edge, alpha, around, k, partX, partY)
  local all = cast[font]
  if not all then
    all = { n = 0, of = {} }
    cast[font] = all
  end
  local looks = all.of[text]
  for i = 1, looks and #looks or 0 do
    local l = looks[i]
    if
      l.around == around
      and l.k == k
      and l.r == r
      and l.g == g
      and l.b == b
      and l.r2 == edge[1]
      and l.g2 == edge[2]
      and l.b2 == edge[3]
      and l.alpha == alpha
      and abs(l.partX - partX) < 1e-3
      and abs(l.partY - partY) < 1e-3
    then
      l.seen = l.seen + 1
      return l
    end
  end
  if all.n >= KEPT then
    for _, old in pairs(all.of) do
      free(old)
    end
    all.n, all.of, looks = 0, {}, nil
  elseif looks and #looks >= LOOKS then -- one that moves
    free(looks)
    all.n, looks = all.n - #looks, nil
  end
  if not looks then
    looks = {}
    all.of[text] = looks
  end
  local l = { r = r, g = g, b = b, r2 = edge[1], g2 = edge[2], b2 = edge[3], alpha = alpha, around = around, k = k }
  l.partX, l.partY, l.seen, all.n = partX, partY, 1, all.n + 1
  looks[#looks + 1] = l
  return l
end

-- B.outlined where nothing is noted. Every one of the texts begins on a whole px of the screen, as in print()
local function atonce(text, x, y, around, edge, alpha)
  local r, g, b, a = lg.getColor()
  local px, py = real.transformPoint(x, y)
  local qx, qy = real.transformPoint(x + 1, y + 1)
  local ux, uy = real.transformPoint(x + 1, y)
  local k = qx - px
  if k <= 0 or abs(ux - qx) > 1e-4 or abs(uy - py) > 1e-4 or abs(qy - py - k) > 1e-4 then -- turned or stretched
    lg.setColor(edge[1], edge[2], edge[3], alpha)
    for i = 1, #around, 2 do
      lg.print(text, x + around[i], y + around[i + 1])
    end
    lg.setColor(r, g, b, a)
    return lg.print(text, x, y)
  end
  k = floor(k * 1024 + 0.5) / 1024 -- the difference of two large numbers is not exact
  local X, Y = floor(px + 0.5), floor(py + 0.5)
  local left, top = x + (X - px) / k, y + (Y - py) / k
  local partX, partY = px - X, py - Y
  local l = a == 1 and castOf(lg.getFont(), text, r, g, b, edge, alpha, around, k, partX, partY)
  if l and l.seen > OFTEN then
    if not l.text then
      local t, c = newText(lg.getFont()), { edge[1], edge[2], edge[3], alpha }
      for i = 1, #around, 2 do
        t:add({ c, text }, floor(partX + around[i] * k + 0.5) / k, floor(partY + around[i + 1] * k + 0.5) / k)
      end
      t:add({ { r, g, b, 1 }, text }, 0, 0)
      l.text = t
    end
    real.setColor(1, 1, 1, 1)
    real.draw(l.text, left, top)
    return real.setColor(r, g, b, a)
  end
  real.setColor(edge[1], edge[2], edge[3], alpha)
  for i = 1, #around, 2 do
    real.print(
      text,
      x + (floor(px + around[i] * k + 0.5) - px) / k,
      y + (floor(py + around[i + 1] * k + 0.5) - py) / k
    )
  end
  real.setColor(r, g, b, a)
  real.print(text, left, top)
end

-- Letters with an outline or a shadow, as one piece: first in the colour `edge` ({ r, g, b, a }, times alpha) at each of
-- around = { dx, dy, dx, dy, ... }, then in the colour that is set. far: the largest of these numbers
function B.outlined(text, x, y, around, far, edge, alpha)
  alpha = (edge[4] or 1) * (alpha or 1)
  text = tostring(text)
  if not noting then return atonce(text, x, y, around, edge, alpha) end
  local font = now.font
  local op = piece(outlined, font)
  op.font, op.around, op.edge = font, around, edge
  op.p1, op.p2, op.p3, op.p4 = text, x, y, alpha
  local w, h = measure(font, text)
  if text:find("\n", 1, true) then h = h * (1 + select(2, text:gsub("\n", ""))) * max(1, font:getLineHeight()) end
  note(op, x - far, y - far, w + 2 * far, h + 2 * far, 2)
end

-- A mesh that nobody needs any more once it is drawn; x0 to y1: where its points are
function B.mesh(mesh, x0, y0, x1, y1)
  if not noting then
    real.draw(mesh)
    return mesh:release()
  end
  local op = piece(real.draw, mesh)
  keep(op, mesh)
  if note(op, x0, y0, x1 - x0, y1 - y0) then
    op.free = mesh
  else
    mesh:release()
  end
end

-- The state -------------------------------------------------------------------

local function look()
  local before = noting
  noting = active and not now.shader and now.canvas == target
  if before and not noting then settle() end
  if noting and away then toCanvas(target) end -- LÖVE does not hand out the px of a canvas while it is set
end

-- What love.graphics.reset() makes of it, apart from the canvas
local function fresh()
  now.red, now.green, now.blue, now.alpha = 1, 1, 1, 1
  now.width, now.style, now.join, now.blend, now.how = 1, "smooth", "miter", "alpha", "alphamultiply"
  now.sx, now.sy, now.sw, now.sh, now.shader = nil, nil, nil, nil, nil
  now.a, now.b, now.c, now.d, now.e, now.f = 1, 0, 0, 1, 0, 0
  spot = nil
end

-- Each takes the place of the function of love.graphics while a picture is noted, and tells LÖVE when none is
local setters = {}
local function setter(name, keeps)
  setters[name] = function(...)
    if active then keeps(...) end
    if not noting then return real[name](...) end
  end
end

setter("setColor", function(r, g, b, a)
  if type(r) == "table" then
    r, g, b, a = r[1], r[2], r[3], r[4]
  end
  now.red, now.green, now.blue, now.alpha = r, g, b, a or 1
end)
setter("setFont", function(font) now.font = font end)
setter("setLineWidth", function(v) now.width = v end)
setter("setLineStyle", function(v) now.style = v end)
setter("setLineJoin", function(v) now.join = v end)
setter("setBlendMode", function(mode, how)
  now.blend, now.how = mode, how or "alphamultiply"
end)
setter("setScissor", function(x, y, w, h)
  now.sx, now.sy, now.sw, now.sh = x, y, w, h
end)
setter("translate", function(x, y)
  now.e, now.f = now.a * x + now.c * y + now.e, now.b * x + now.d * y + now.f
  spot = nil
end)
setter("scale", function(x, y)
  y = y or x
  now.a, now.b, now.c, now.d = now.a * x, now.b * x, now.c * y, now.d * y
  spot = nil
end)
setter("rotate", function(turn)
  local c, s = math.cos(turn), math.sin(turn)
  now.a, now.b, now.c, now.d =
    now.a * c + now.c * s, now.b * c + now.d * s, now.c * c - now.a * s, now.d * c - now.b * s
  spot = nil
end)
setter("origin", function()
  now.a, now.b, now.c, now.d, now.e, now.f = 1, 0, 0, 1, 0, 0
  spot = nil
end)

function setters.setShader(shader)
  if active then
    now.shader = shader
    look()
  end
  if noting then return end
  if shader then return real.setShader(shader) end
  real.setShader()
end

-- Another canvas is drawn at once. What was noted goes first, since it may show that canvas as it was
function setters.setCanvas(...)
  if not active then return real.setCanvas(...) end
  now.canvas = ...
  look()
  if not noting then toCanvas(now.canvas) end
end

-- For pictures and fonts made from now on, so LÖVE is told at once
local function filter(smaller, larger)
  if smaller == now.smaller and larger == now.larger then return end
  now.smaller, now.larger = smaller, larger
  real.setDefaultFilter(smaller, larger)
end

function setters.reset()
  if not active then return real.reset() end
  fresh()
  now.canvas = nil
  filter("linear", "linear")
  look()
  if not noting then
    real.reset()
    away = target ~= nil
  end
end

function setters.push(kind)
  if not active then return real.push(kind) end
  depth = depth + 1
  local s = stack[depth]
  if not s then
    s = {}
    stack[depth] = s
  end
  s.all, s.spot, s.round = kind == "all", spot, round
  if s.all then
    for i = 1, #NAMES do
      s[NAMES[i]] = now[NAMES[i]]
    end
  else
    s.a, s.b, s.c, s.d, s.e, s.f = now.a, now.b, now.c, now.d, now.e, now.f
  end
end

function setters.pop()
  if not active then return real.pop() end
  local s = stack[depth]
  if not s or depth < 1 then error("love.graphics.pop without push", 2) end
  depth = depth - 1
  if s.all then
    filter(s.smaller, s.larger)
    for i = 1, #NAMES do
      now[NAMES[i]] = s[NAMES[i]]
    end
    look()
  else
    now.a, now.b, now.c, now.d, now.e, now.f = s.a, s.b, s.c, s.d, s.e, s.f
  end
  spot = s.round == round and s.spot or nil
  if not noting then sync() end
end

-- What screens ask for while LÖVE does not know
local getters = {
  getColor = function() return now.red, now.green, now.blue, now.alpha end,
  getFont = function() return now.font end,
  getLineWidth = function() return now.width end,
  getLineStyle = function() return now.style end,
  getLineJoin = function() return now.join end,
  getBlendMode = function() return now.blend, now.how end,
  getScissor = function() return now.sx, now.sy, now.sw, now.sh end,
  getShader = function() return now.shader end,
  getCanvas = function() return now.canvas end,
  transformPoint = function(x, y) return now.a * x + now.c * y + now.e, now.b * x + now.d * y + now.f end,
  inverseTransformPoint = function(x, y)
    local size = now.a * now.d - now.b * now.c
    x, y = x - now.e, y - now.f
    return (now.d * x - now.c * y) / size, (now.a * y - now.b * x) / size
  end,
}

-- These have an effect on the px that are there, or on what comes after them, so all before them is drawn first
local ATONCE = {
  "clear",
  "points",
  "stencil",
  "setStencilTest",
  "setStencilMode",
  "setStencilState",
  "setDepthMode",
  "setColorMask",
  "drawInstanced",
  "drawLayer",
  "setWireframe",
}
-- Nobody uses these, and their state is not kept here
local UNKNOWN = { "applyTransform", "replaceTransform", "shear", "intersectScissor" }

-- Without grouping most calls go to LÖVE itself; only text still has to begin on whole px
local installed
local outlinedHere = B.outlined
local function choose()
  if installed == B.grouped then return end
  installed = B.grouped
  for name, f in pairs(mine) do
    lg[name] = installed and f or real[name]
  end
  lg.print, lg.printf, B.outlined = print, printf, outlinedHere
  if Draw and not installed then
    Draw.fallback(print)
    lg.print, B.outlined = Draw.print, Draw.outlined
  end
end

-- Takes the place of the functions of LÖVE, once
function B.install()
  if real.draw then return end
  lg = love.graphics
  for name, f in pairs(lg) do
    real[name] = f
  end
  for name, f in pairs({
    rectangle = rectangle,
    circle = circle,
    ellipse = ellipse,
    arc = arc,
    polygon = polygon,
    line = line,
    draw = draw,
    print = print,
    printf = printf,
  }) do
    mine[name] = f
  end
  for name, f in pairs(setters) do
    mine[name] = f
  end
  for name, f in pairs(getters) do
    mine[name] = function(...)
      if active then return f(...) end
      return real[name](...)
    end
  end
  for _, name in ipairs(ATONCE) do
    if real[name] then
      mine[name] = function(...)
        if noting then settle() end
        return real[name](...)
      end
    end
  end
  for _, name in ipairs(UNKNOWN) do
    mine[name] = function(...)
      if active then error("love.graphics." .. name .. " is not known to src/core/batch.lua", 2) end
      return real[name](...)
    end
  end
  choose()
end

-- What is drawn from now on to the canvas that is set is noted
function B.begin()
  B.noted, B.hidden = 0, 0
  if not real.draw then return end
  choose()
  if not B.grouped then return end
  target, depth = real.getCanvas(), 0
  fresh() -- the rest is as the picture before left it, line widths for example
  now.canvas, now.font = target, real.getFont()
  now.red, now.green, now.blue, now.alpha = real.getColor()
  now.width, now.style, now.join = real.getLineWidth(), real.getLineStyle(), real.getLineJoin()
  now.blend, now.how = real.getBlendMode()
  now.smaller, now.larger = real.getDefaultFilter()
  active, noting, away = true, true, false
end

function B.finish()
  if not active then return end
  if noting then settle() end
  active, noting = false, false
  clear()
end

-- After an error: nothing of the unfinished picture is wanted
function B.drop()
  active, noting = false, false
  clear()
end

return B
