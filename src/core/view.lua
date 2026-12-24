-- Single-screen virtual view: a height of 360 pixels, the width follows the window (640 at 16:9, wider on 18:9-21:9
-- phones, narrower down to 480 at 4:3). Narrower windows keep that width and get more height, up to a square: 480x480.
-- Everything is drawn at the resolution of the window; pictures keep their pixels. sharp: letters are smooth, otherwise
-- they have pixels, too. touch: on a phone the view is less high, down to `small` as long as it stays `roomy` wide, so
-- that everything is larger there.
local V = {
  sharp = true,
  h = 360,
  usual = 360,
  small = 300,
  roomy = 600,
  touch = false,
  w = 640,
  minW = 480,
  widest = 2.4,
  maxH = 480,
  scale = 1,
  ox = 0,
  oy = 0,
}

-- A scene can ask for another view: at least w x h pixels at the largest whole scale that fits (or as large as fits,
-- where that would be tiny), filling the window. nil: the usual one.
function V.fit(w, h)
  if V.wantW == w and V.wantH == h then return end
  V.wantW, V.wantH = w, h
  V.resize()
end

-- Scale and size of the view for a window of W x H that shows at least w x h.
function V.whole(W, H, w, h)
  local s = math.min(W / w, H / h)
  -- between 1 and 2 uneven px are better than a tiny picture
  if s >= 2 or s >= 1 and s < 1.25 then s = math.floor(s) end
  return s, math.floor(W / s), math.floor(H / s)
end

-- Size of the usual view in a window of W x H.
function V.usualSize(W, H)
  local usual = V.touch and math.max(V.small, math.min(V.usual, math.floor(V.roomy * H / W + 0.5))) or V.usual
  local w = math.max(V.minW, math.floor(math.min(V.widest, W / H) * usual + 0.5))
  return w, math.max(usual, math.min(V.maxH, math.floor(H / W * V.minW + 0.5)))
end

-- Px of the screen per px of the view, and px of the canvas per px of the view. Windows may scale by 125 % and the
-- like, then the window counts in larger units than the screen has px; the canvases count in px of the screen.
function V.density() return V.scale * love.graphics.getDPIScale() end
function V.zoom() return V.density() end

-- Size of one px of a map or another picture of the original in px of the view: as large as possible in whole px of the
-- screen while at least w x h of them fit into the view (or into a part of it, width x height). Where that would be
-- tiny it need not be whole.
function V.mapZoom(w, h, width, height)
  local d = V.density()
  local k = V.whole((width or V.w) * d + 0.01, (height or V.h) * d + 0.01, w, h)
  return k / d
end

-- The same for a picture of mapW px: in a view that is wider than it, it gets larger until it fills the width, as long
-- as h px of its height are seen. Then its px are uneven, but it does not move sideways.
function V.fillZoom(w, h, mapW)
  local k = V.mapZoom(w, h)
  if mapW * k >= V.w then return k end
  return math.max(k, math.min(V.w / mapW, V.h / h))
end

local function canvas(W, H)
  local k, d = V.density(), love.graphics.getDPIScale()
  local w, h =
    math.max(1, math.min(math.ceil(W * d), math.ceil(V.w * k - 0.001))),
    math.max(1, math.min(math.ceil(H * d), math.ceil(V.h * k - 0.001)))
  local key = w .. "x" .. h
  if V.canvasKey == key and V.canvas then return end
  V.canvasKey, V.canvas = key, love.graphics.newCanvas(w, h, { dpiscale = 1 })
  V.canvas:setFilter("nearest", "nearest")
end

function V.resize()
  local W, H = love.graphics.getDimensions()
  if V.wantW then
    V.scale, V.w, V.h = V.whole(W, H, V.wantW, V.wantH)
  else
    V.w, V.h = V.usualSize(W, H)
    V.scale = math.min(W / V.w, H / V.h)
    if V.scale >= 1 and math.abs(V.scale - math.floor(V.scale + 0.5)) < 0.05 then
      V.scale = math.floor(V.scale + 0.5)
    end
  end
  canvas(W, H)
  local d = love.graphics.getDPIScale()
  V.ox, V.oy = math.floor((W - V.w * V.scale) / 2 * d) / d, math.floor((H - V.h * V.scale) / 2 * d) / d
end

function V.setSharp(on)
  if V.sharp == on then return end
  V.sharp = on
  V.resize()
end

function V.setTouch(on)
  if V.touch == on then return end
  V.touch = on
  V.resize()
end

function V.begin()
  love.graphics.setCanvas(V.canvas)
  love.graphics.clear(0.05, 0.06, 0.09, 1)
  love.graphics.origin()
  love.graphics.scale(V.zoom())
end

function V.finish()
  love.graphics.origin()
  love.graphics.setCanvas()
  love.graphics.clear(0, 0, 0, 1)
  love.graphics.setColor(1, 1, 1, 1)
  local k = 1 / love.graphics.getDPIScale()
  love.graphics.draw(V.canvas, V.ox, V.oy, 0, k, k)
  for i, paint in ipairs(V.later) do
    V.later[i] = nil
    paint()
  end
  love.graphics.setColor(1, 1, 1, 1)
end

-- A small screen with px of its own, like the upper screen of the DS: w x h px, shown about `size` px of the view wide
-- in whole px of the window, in both kinds of letters. Returns its size in px of the view; then V.screen(canvas, x, y,
-- k, alpha) shows a canvas of w x h px there in this frame, above everything else.
V.later = {}
function V.screenSize(w, h, size)
  local d = V.density()
  local n = math.max(1, math.floor(size * d / w + 0.5))
  return w * n / d, h * n / d, n / d
end
local big
-- for uneven sizes: m times as large, then smoothly smaller, so that all its px look alike
local function enlarged(canvas, m)
  local lg, w, h = love.graphics, canvas:getWidth() * m, canvas:getHeight() * m
  if not big or big:getWidth() ~= w or big:getHeight() ~= h then
    big = lg.newCanvas(w, h, { dpiscale = 1 })
    big:setFilter("linear", "linear")
  end
  lg.push("all")
  lg.reset()
  lg.setCanvas(big)
  lg.clear(0, 0, 0, 0)
  lg.setBlendMode("replace", "premultiplied")
  lg.draw(canvas, 0, 0, 0, m, m)
  lg.setCanvas()
  lg.pop()
  return big
end

function V.screen(canvas, x, y, k, alpha)
  V.later[#V.later + 1] = function()
    local d = love.graphics.getDPIScale()
    local function whole(v) return math.floor(v * d + 0.5) / d end
    local n = k * V.density()
    local m = math.ceil(n - 0.01)
    if m - n > 0.01 then
      canvas = enlarged(canvas, m)
    else
      m = 1
    end
    love.graphics.setColor(1, 1, 1, alpha or 1)
    love.graphics.draw(
      canvas,
      whole(V.ox + x * V.scale),
      whole(V.oy + y * V.scale),
      0,
      k * V.scale / m,
      k * V.scale / m
    )
  end
end

-- love.graphics.setScissor in px of the view; without arguments it ends.
function V.scissor(x, y, w, h)
  if not x then return love.graphics.setScissor() end
  local k = V.zoom()
  local x1, y1 = math.floor(x * k + 0.5), math.floor(y * k + 0.5)
  love.graphics.setScissor(
    x1,
    y1,
    math.max(0, math.floor((x + w) * k + 0.5) - x1),
    math.max(0, math.floor((y + h) * k + 0.5) - y1)
  )
end

-- A picture of w x h px made off the screen by paint(), with letters as sharp as elsewhere. Pass what it returned last
-- time to use it again.
function V.offscreen(before, w, h, paint)
  local lg, k = love.graphics, V.zoom()
  local it = before and before.k == k and before.w == w and before.h == h and before
    or { k = k, w = w, h = h, canvas = lg.newCanvas(math.ceil(w * k), math.ceil(h * k), { dpiscale = 1 }) }
  it.canvas:setFilter("nearest", "nearest")
  local old = lg.getCanvas()
  lg.push("all")
  lg.origin()
  lg.scale(k)
  lg.setScissor()
  lg.setCanvas(it.canvas)
  paint()
  lg.setCanvas(old)
  lg.pop()
  return it
end

function V.drawOffscreen(it, x, y) love.graphics.draw(it.canvas, x, y, 0, 1 / it.k, 1 / it.k) end

-- Letters are smooth, so they blur when they begin between two px of the screen. This makes every print begin on a
-- whole one.
function V.install()
  local lg = love.graphics
  for _, name in ipairs({ "print", "printf" }) do
    local plain = lg[name]
    lg[name] = function(text, x, y, ...)
      if type(x) == "number" and type(y) == "number" then
        local px, py = lg.transformPoint(x, y)
        x, y = lg.inverseTransformPoint(math.floor(px + 0.5), math.floor(py + 0.5))
      end
      return plain(text, x, y, ...)
    end
  end
end

function V.toVirtual(x, y) return (x - V.ox) / V.scale, (y - V.oy) / V.scale end

return V
