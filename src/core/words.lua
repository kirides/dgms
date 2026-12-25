-- Words with an outline or a shadow, each kept as one object of LÖVE: drawing it is one call, instead of nine times
-- the same letters. src/core/batch.lua draws with it.
--   Words.tick()   for each picture      Words.get(...) -> object, or nil: draw the letters one by one
-- An object is only made for what already looked the same in the picture before. What fades, slides or counts is
-- another one in each picture, and would make a new object every time.
local W = {
  LIMIT = 3 * 2 ^ 20, -- bytes of all objects
  LONG = 300, -- pictures after which something that was not seen goes
  LOOKS = 6, -- of one text in one font: colours, sizes, places between two px
}
local LETTER = 200 -- bytes for each letter that is drawn: LÖVE keeps its corners twice, with room to spare
local held = {} -- [font][text] = { { at = picture, it = object or nil, bytes, nx, ... }, ... }
local now, swept = 0, 0
W.bytes, W.count = 0, 0

local make -- LÖVE 12 has another name for it
function W.install(lg)
  make = lg.newTextBatch or lg.newText
  W.there = make ~= nil
end

local function free(look)
  if not look.it then return end
  look.it:release()
  W.bytes, W.count, look.it = W.bytes - look.bytes, W.count - 1, nil
end

-- Lets go what was not seen in the last `age` pictures
local function sweep(age)
  swept = now
  for font, texts in pairs(held) do
    for text, looks in pairs(texts) do
      for i = #looks, 1, -1 do
        if now - looks[i].at > age then free(table.remove(looks, i)) end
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

local xs, ys = {}, {}
local function made(look, font, text)
  local n = unpacked(look.nx, xs)
  unpacked(look.ny, ys)
  local bytes = LETTER * #text * (n + 1)
  if W.bytes + bytes > W.LIMIT then
    if now - swept > 60 then sweep(10) end
    if W.bytes + bytes > W.LIMIT then return nil end -- all of it is on the screen
  end
  local it = make(font)
  local edge = { { look.er, look.eg, look.eb, look.ea }, text }
  for i = n, 1, -1 do
    it:add(edge, xs[i] / look.sx, ys[i] / look.sy)
  end
  it:add({ { look.r, look.g, look.b, look.a }, text }, 0, 0)
  look.it, look.bytes = it, bytes
  W.bytes, W.count = W.bytes + bytes, W.count + 1
  return it
end

-- The object for a text in the colour r, g, b, a over its outline in er, eg, eb, ea. sx, sy: px of the screen for one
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
      return l.it or before == now - 1 and made(l, font, text) or nil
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
  l.at, l.sx, l.sy, l.nx, l.ny = now, sx, sy, nx, ny
  l.r, l.g, l.b, l.a, l.er, l.eg, l.eb, l.ea = r, g, b, a, er, eg, eb, ea
  return nil
end

return W
