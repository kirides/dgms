-- Words with an outline or a shadow, each kept as one object of LÖVE: drawing it is one call, instead of nine times
-- the same letters. src/core/batch.lua draws with it.
--   Words.tick()   for each picture      Words.get(...) -> a look, or nil: draw the letters one by one
--   Words.object(look)   Words.joined(looks, xs, ys, n) -> one object for all of them, for src/core/late.lua
-- An object is only made for what already looked the same in the picture before. What fades, slides or counts is
-- another one in each picture, and would make a new object every time.
local W = {
  LIMIT = 3 * 2 ^ 20, -- bytes of all objects
  LONG = 300, -- pictures after which something that was not seen goes
  AROUND = 12, -- px: more than any outline and any letter that reaches over its room
  LOOKS = 6, -- of one text in one font: colours, sizes, places between two px
}
local LETTER = 200 -- bytes for each letter that is drawn: LÖVE keeps its corners twice, with room to spare
-- [font][text] = { { at = picture, it = object or nil, bytes, drawn = picture it was drawn alone, nx, ..., run }, ... }
local held = {}
local now, swept = 0, 0
W.bytes, W.count = 0, 0

local make -- LÖVE 12 has another name for it
function W.install(lg)
  make = lg.newTextBatch or lg.newText
  W.there = make ~= nil
end

local function release(of) -- a look or a run
  if not of or not of.it then return end
  of.it:release()
  W.bytes, W.count, of.it = W.bytes - of.bytes, W.count - 1, nil
end
local function free(look)
  release(look)
  release(look.run)
end

-- Lets go what was not seen in the last `age` pictures
local function sweep(age)
  swept = now
  for font, texts in pairs(held) do
    for text, looks in pairs(texts) do
      for i = #looks, 1, -1 do
        local l = looks[i]
        if now - l.at > age then
          free(table.remove(looks, i))
        else
          if now - (l.drawn or 0) > age then release(l) end -- it is drawn together with others now
          if l.run and now - l.run.at > age then
            release(l.run)
            l.run = nil
          end
        end
      end
      if #looks == 0 then texts[text] = nil end
    end
    if not next(texts) then held[font] = nil end
  end
end

function W.tick()
  now = now + 1
  if now - swept >= W.LONG then sweep(W.LONG) end
end

function W.clear()
  now = now + 1
  sweep(0)
end

-- Place i of those that were packed into one number, in px of the screen
local BASE, HALF = 64, 32
function W.pack(all, px)
  if px < -HALF or px >= HALF then return nil end
  return all * BASE + px + HALF
end
local function unpacked(all, out)
  local n = 0
  while all > 1 do
    n = n + 1
    out[n], all = all % BASE - HALF, math.floor(all / BASE)
  end
  return n -- the last one first
end

-- Whether there is room for so many bytes more
local function room(bytes)
  if W.bytes + bytes <= W.LIMIT then return true end
  if now - swept > 60 then sweep(10) end
  return W.bytes + bytes <= W.LIMIT -- else all of it is on the screen
end

local ox, oy = {}, {}
-- Adds the letters of a look to an object, x, y px of the screen from its beginning
local function add(it, look, x, y)
  local n, sx, sy = unpacked(look.nx, ox), look.sx, look.sy
  unpacked(look.ny, oy)
  local edge = { { look.er, look.eg, look.eb, look.ea }, look.text }
  for i = n, 1, -1 do
    it:add(edge, (x + ox[i]) / sx, (y + oy[i]) / sy)
  end
  it:add({ { look.r, look.g, look.b, look.a }, look.text }, x / sx, y / sy)
end

local function sizeOf(look) return LETTER * #look.text * (unpacked(look.nx, ox) + 1) end

-- How far a look reaches from where it begins, in px of the screen; to the left and above it is AROUND
function W.size(look)
  local rows = select(2, look.text:gsub("\n", "")) + 1
  local wide, tall = look.font:getWidth(look.text) * look.sx, look.font:getHeight() * look.sy * rows * 1.5
  return wide + W.AROUND, tall + W.AROUND
end

local function keep(of, it, bytes)
  of.it, of.bytes = it, bytes
  W.bytes, W.count = W.bytes + bytes, W.count + 1
  return it
end

-- The object of a look that W.get returned
function W.object(look)
  look.drawn = now
  if look.it then return look.it end
  local it = make(look.font)
  add(it, look, 0, 0)
  return keep(look, it, sizeOf(look))
end

-- One object for n looks of the same font that begin at xs, ys, px of the screen; it is drawn where the first one begins.
-- nil: they were not the same in the picture before, or there is no room
function W.joined(looks, xs, ys, n)
  local head = looks[1]
  local run = head.run
  if not run then
    run = { n = 0, at = 0, looks = {}, xs = {}, ys = {} }
    head.run = run
  end
  local same, x0, y0 = run.n == n, xs[1], ys[1]
  for i = 1, n do
    local l, x, y = looks[i], xs[i] - x0, ys[i] - y0
    if run.looks[i] ~= l or run.xs[i] ~= x or run.ys[i] ~= y then
      same, run.looks[i], run.xs[i], run.ys[i] = false, l, x, y
    end
  end
  for i = n + 1, run.n do
    run.looks[i] = nil
  end
  run.n = n
  local before = run.at
  run.at = now
  if not same or head.sx ~= run.sx or head.sy ~= run.sy then
    release(run)
    run.sx, run.sy = head.sx, head.sy
    return nil
  end
  if run.it then return run.it end
  if before ~= now - 1 then return nil end
  local bytes = 0
  for i = 1, n do
    if looks[i].sx ~= head.sx or looks[i].sy ~= head.sy then return nil end
    bytes = bytes + sizeOf(looks[i])
  end
  if not room(bytes) then return nil end
  local it = make(head.font)
  for i = 1, n do
    add(it, looks[i], run.xs[i], run.ys[i])
  end
  return keep(run, it, bytes)
end

-- The look of a text in the colour r, g, b, a over its outline in er, eg, eb, ea. sx, sy: px of the screen for one
-- of the view; nx, ny: how far the letters of the outline are from the others, in px of the screen, by W.pack from 1 on
function W.get(font, text, sx, sy, nx, ny, r, g, b, a, er, eg, eb, ea)
  local texts = held[font]
  if not texts then
    texts = {}
    held[font] = texts
  end
  local looks = texts[text]
  if not looks then
    looks = {}
    texts[text] = looks
  end
  local oldest
  for i = 1, #looks do
    local l = looks[i]
    if
      l.a == a
      and l.r == r
      and l.g == g
      and l.b == b
      and l.nx == nx
      and l.ny == ny
      and l.sx == sx
      and l.sy == sy
      and l.er == er
      and l.eg == eg
      and l.eb == eb
      and l.ea == ea
    then
      local before = l.at
      l.at = now
      if not l.known then l.known = before == now - 1 and room(sizeOf(l)) end
      return l.known and l or nil
    end
    if not oldest or l.at < oldest.at then oldest = l end
  end
  -- noted for the next picture, in the place of one that is not seen any more
  local l = oldest
  if not l or l.at >= now - 1 then
    if #looks >= W.LOOKS then return nil end
    l = {}
    looks[#looks + 1] = l
  end
  free(l)
  l.font, l.text, l.known, l.run, l.wide = font, text, false, nil, nil
  l.at, l.sx, l.sy, l.nx, l.ny = now, sx, sy, nx, ny
  l.r, l.g, l.b, l.a, l.er, l.eg, l.eb, l.ea = r, g, b, a, er, eg, eb, ea
  return nil
end

return W
