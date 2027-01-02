-- Areas in 3D out of resource packs (docs/modding.md, "Areas in 3D"). For the game a place stays what it is: positions, walls,
-- exits and scripts count in px of its picture. An area says where the pictures of its places lie in one large picture,
-- and how high the ground is that one sees at each of its px. So each spot of a picture is one in space, and the
-- landscape can be drawn there instead of the picture, with everyone standing where they always did.
-- Here is what can be done without LÖVE; src/ui/landview.lua draws it.
--   L.find(content, place) -> area, or nil when there is none, the setting is off or it can't be drawn here
--   L.has(content, n, kind) -> is there one for a place ("places") or a farm ("farms"), also while it is switched off?
--   L.farm(content, n)     -> the area with picture n of a farm in it, or nil
--   L.region(content, area) -> its places as one world, for src/seamless.lua
--   L.level(area, i, name)  -> the files of part i for that level of detail, or for the next one there is, and its name
--   L.wanted(area, i, detail, x, y, now) -> the level part i should have while the player is at x, y; now: which it has
--   L.outside(eye, space, left, right, up, down) -> nothing of a box can be seen, in px from the middle of the view
--   L.seen(eye, pieces, left, right, up, down, draw, hole, clear, lods, off) -> draw(first corner, how many, at the hole?) for the pieces of a
--                                                   part in the view
--   L.open(sight, eye) -> which pieces are not behind walls from there, { [part] = { [piece] = true } or false: all of it, far = the same
--                              for that level }, or nil: no idea. sight: what an area knows about a place, { at, cells, size, bytes, parts,
--                              far, data }
--   L.height(area, x, y)    -> how high the ground is that is seen there, px
--   L.stand(area, was, x, y) -> how high someone stands there, who was at was = { x, y, h } before; nil: nowhere
--   L.look(x, y, h, deep, turn) -> eye: looks at the ground of height h that is seen at x, y; deep: in perspective;
--                              turn: from another side, { yaw, tilt, zoom }, in degrees and times; far: px to the eye instead of
--                              the usual ones, near and farthest: what is seen, in times of them
--   L.steer(turn, dx, dy), L.along(turn, dx, dy) -> a step on the screen, or on the ground before the eye, as one of the map
--   L.spot(eye, x, y, h)    -> x, y from the middle of the view, how many times as large, how far behind the middle
--   L.under(area, eye, x, y) -> which px of the area is seen there, from the middle of the view
--   L.depth(eye, into)      -> what the depth buffer says for that, 0 (near) to 1
-- Positions: x, y in px of the large picture. The ground there lies at y + h of the ground without any height.
local Log = require("src.log")
local floor, max, min = math.floor, math.max, math.min
local L = {}

-- plain and plainer have a colour for each face and no texture. In an area with "far" (L.settle) high, medium and low have the light
-- of the finest one: first the texture gets smaller, and far has colours at the corners instead
L.LEVELS = { "high", "medium", "low", "lowest", "plain", "plainer", "far" }
L.FORMAT = 2 -- of area.lua; 2: with "finest"
-- The pictures show the world from 30 degrees above, without perspective: a step to the north is half as long as one to
-- the side
local LIFT = 2 / math.sqrt(3) -- a px of height in the picture is so many in space
L.LIFT = LIFT
local FAR = 600 -- px from the eye to the middle of the view, in perspective
local NEAREST, FARTHEST = 0.15, 9 -- of that distance
local ROOM = 4000 -- px before and behind the middle, without perspective

local function having(content, index, kind)
  if require("src.settings").lands == "off" or not content then return nil end
  for _, area in ipairs(content.lands or {}) do
    if area[kind] and area[kind][index] and not area.broken then return area end
  end
end
-- Is there one at all, also while the player has it switched off? For the key that switches
function L.has(content, index, kind)
  for _, area in ipairs(content.lands or {}) do
    if area[kind] and area[kind][index] and not area.broken then return true end
  end
  return false
end
function L.find(content, index) return having(content, index, "places") end
function L.farm(content, n) return having(content, n, "farms") end

-- What is wrong with the table of an area, nil: nothing
function L.check(a)
  local type = type -- an area has thousands of numbers, and a PS Vita looks at them without a compiler
  local function numbers(t, n)
    if type(t) ~= "table" then return false end
    for i = 1, n do
      if type(t[i]) ~= "number" then return false end
    end
    return true
  end
  if type(a) == "table" and (tonumber(a.format) or 1) > L.FORMAT then return "made for a newer version of the game" end
  if type(a) ~= "table" or type(a.w) ~= "number" or type(a.h) ~= "number" then return "w and h are missing" end
  a.places = a.places or {}
  for _, kind in ipairs({ "places", "farms" }) do
    if a[kind] and type(a[kind]) ~= "table" then return kind .. ": { [number] = { x, y } } expected" end
    for _, at in pairs(a[kind] or {}) do
      if not numbers(at, 2) then return kind .. ": { [number] = { x, y } } expected" end
    end
  end
  if not (next(a.places) or a.farms and next(a.farms)) then return "places are missing" end
  for _, way in ipairs(a.ways or {}) do
    if not numbers(way, 2) then return "ways: { { place, place }, ... } expected" end
  end
  local h = a.heights
  if type(h) ~= "table" or type(h.file) ~= "string" or not numbers({ h.cell, h.columns, h.rows, h.zero }, 4) then
    return "heights: file, cell, columns, rows and zero are needed"
  end
  if a.shores and not (type(a.shores) == "table" and type(a.shores.file) == "string" and numbers({ a.shores.cell, a.shores.reach }, 2)) then
    return "shores: file, cell and reach are needed"
  end
  if a.sea and not (type(a.sea) == "table" and type(a.sea.height) == "number" and numbers(a.sea.colour, 3)) then
    return "sea: height and colour are needed"
  end
  if a.under and a.under ~= true and not (type(a.under) == "table" and (not a.under.haze or numbers(a.under.haze, 3))) then
    return "under: true, or { haze = a colour }"
  end
  for _, name in pairs(a.skies or {}) do
    if type(name) ~= "string" then return "skies: a name for each place is needed" end
  end
  for _, c in pairs(a.backs or {}) do
    if not numbers(c, 3) then return "backs: a colour for each place is needed" end
  end
  for _, kind in ipairs({ "fluids", "films" }) do
    for _, f in ipairs(a[kind] or {}) do
      local whole = type(f) == "table" and type(f.file) == "string" and numbers({ f.vertices, f.corners }, 2)
      if not whole or not numbers(f.box, 4) or f.space and not numbers(f.space, 6) or not numbers(f.colour, 3) or not numbers(f.bright, 3) then
        return kind .. ": file, vertices, corners, box, colour and bright are needed"
      end
      if f.round and not numbers(f.round, 3) then return kind .. ": round = { x, y, radius } expected" end
    end
  end
  local any, parts, new = false, L.files(a, "high"), a.finest
  if new then
    for _, level in ipairs({ "high", "medium", "low", "far" }) do
      if type(new) ~= "table" or type(new[level]) ~= "table" or #new[level] == 0 then return "finest: high, medium, low and far are needed" end
      if #new[level] ~= #(parts or new.high) then return "finest: as many parts as in the others are needed" end
    end
  end
  local function wrong(level, list)
    for _, p in ipairs(list or {}) do
      any = true
      local names = type(p) == "table" and type(p.file) == "string" and type(p.texture) == "string"
      local more = names and (not p.space or numbers(p.space, 6)) and (not p.compressed or type(p.compressed) == "string")
      more = more and (not p.pieces or type(p.pieces) == "table" and numbers(p.pieces, #p.pieces) and #p.pieces % 5 == 0)
      if more and p.lods then
        local l = p.lods
        more = type(l) == "table" and type(l.errors) == "table" and #l.errors > 0 and numbers(l.errors, #l.errors)
        more = more and type(l.pieces) == "table" and numbers(l.pieces, #l.pieces) and #l.pieces % (4 + #l.errors) == 0
      end
      more = more and (not p.sprite or type(p.sprite) == "number" and numbers(p.at, 2))
      if not more or not numbers({ p.vertices, p.corners }, 2) or not numbers(p.box, 4) then
        return level .. ": file, texture, vertices, corners and box are needed"
      end
    end
  end
  for _, level in ipairs(L.LEVELS) do
    local why = wrong(level, a[level]) or new and wrong("finest " .. level, new[level])
    if why then return why end
  end
  if not any then return "high, medium, low or lowest is needed" end
  for _, level in ipairs(L.LEVELS) do
    if a[level] and #a[level] ~= #parts then return level .. ": as many parts as in the others are needed" end
  end
end

-- finest = { high, medium, low, far } of an area (tools/places3d/lods.py) are levels that all have the light of the finest one. They
-- take the place of the others when has(file) says that they are there: a pack can be without them, or without the others. They
-- are a table of their own so that a game that does not know them draws the others, and not all their triangles at once.
function L.settle(area, has)
  local new = area.finest
  if new and has(new.high[1].file) then
    area.high, area.medium, area.low, area.far, area.lowest = new.high, new.medium, new.low, new.far, nil
  end
  for _, level in ipairs(L.LEVELS) do -- a pack for a small device has only some of them
    if area[level] and not has(area[level][1].file) then area[level] = nil end
  end
  return L.files(area, "high") ~= nil
end

function L.fail(area, why)
  area.broken = true -- the pictures from now on
  Log.warn("mod", "3D area %s: %s", tostring(area.name), tostring(why))
end

local ORDER = {
  high = { "high", "medium", "low", "lowest", "plain", "plainer", "far" },
  medium = { "medium", "low", "high", "lowest", "plain", "plainer", "far" },
  low = { "low", "lowest", "medium", "high", "plain", "plainer", "far" },
  lowest = { "lowest", "low", "medium", "high", "plainer", "plain", "far" },
  plain = { "plain", "plainer", "far", "lowest", "low", "medium", "high" },
  plainer = { "plainer", "plain", "far", "lowest", "low", "medium", "high" },
  far = { "far", "plainer", "lowest", "low", "medium", "high", "plain" },
}
-- The files of a level of detail: that one, or the next one there is
function L.files(area, detail)
  for _, name in ipairs(ORDER[detail] or ORDER.high) do
    if area[name] then return area[name], name end
  end
end

function L.level(area, i, detail)
  for _, name in ipairs(ORDER[detail] or ORDER.high) do
    if area[name] and area[name][i] then return area[name][i], name end
  end
end

-- Only what is near the player is as fine as the setting says; from the first of these distances on it is one level
-- simpler, from the second on two. In px of the picture, those to the north and south count twice as they are half as long.
local RINGS = { high = { 700, 2000 }, medium = { 500, 1500 }, low = { 150 }, lowest = {}, plain = { 150 }, plainer = {} }
local SLACK = 120 -- further than that until it gets simpler again: who walks along such a line does not load all the time
local AT = { high = 1, medium = 2, low = 3, lowest = 4, plain = 5, plainer = 6 }
function L.far(box, x, y)
  local dx, dy = max(box[1] - x, x - box[3], 0), max(box[2] - y, y - box[4], 0) * 2
  return math.sqrt(dx * dx + dy * dy)
end
-- The same where the light does not change: these are about the size of the texture, as the triangles follow the view, see L.seen
local STEPS = { "high", "medium", "low", "far" }
local TEXTURES = { high = { 400, 1200, 2000 }, medium = { 300, 1200 }, low = { 500 }, lowest = { 300 } }
local STEP_AT = { high = 1, medium = 2, low = 3, lowest = 3, plain = 4, plainer = 4, far = 4 }
local function steps(rings, far)
  local n = 0
  for _, ring in ipairs(rings) do
    if far > ring then n = n + 1 end
  end
  return n
end
function L.wanted(area, i, detail, x, y, now)
  local spec = L.level(area, i, detail)
  local names, at, rings = L.LEVELS, AT, RINGS[detail]
  if area.far and AT[detail] < AT.plain then
    names, at, rings = STEPS, STEP_AT, TEXTURES[detail]
  end
  local far, first = L.far(spec.box, x, y), at[detail]
  local n = steps(rings, far)
  if now and at[now] - first < n then n = max(steps(rings, far - SLACK), 0) end
  return select(2, L.level(area, i, names[min(#names, first + n)]))
end

function L.height(area, x, y)
  local h = area.heights
  if not h.bytes then
    h.bytes = area.read(h.file) or ""
    if #h.bytes ~= h.columns * h.rows then error(h.file .. ": columns times rows bytes expected", 0) end
  end
  local i = max(0, min(h.columns - 1, floor(x / h.cell)))
  local j = max(0, min(h.rows - 1, floor(y / h.cell)))
  return h.bytes:byte(j * h.columns + i + 1) * (h.step or 1) - h.zero
end

-- Is there something of another place in front of this spot, as one sees it from where the pictures were drawn?
function L.covered(area, x, y)
  local h = area.heights
  if not h.cover then return false end
  h.covers = h.covers or area.read(h.cover) or ""
  local i, j = floor(x / h.cell), floor(y / h.cell)
  return i >= 0 and j >= 0 and i < h.columns and j < h.rows and h.covers:byte(j * h.columns + i + 1) == 1
end

-- In the picture one may walk a few px behind the edge of something that is higher, or before one that is lower. The way up
-- and down is a slope there, also on a ladder: with a jump the ground of someone stays, unless it goes on like that.
local JUMP, LASTS, AWAY = 10, 28, 16 -- px of height, of the way, and in one step
-- Has someone been put there, instead of having walked?
function L.fresh(was, x, y) return not (was and was.x) or math.abs(x - was.x) + math.abs(y - was.y) > AWAY end
-- How someone stands who arrives at x, y: where that lies in a wall, as high as the next ground. free(dx, dy): is it ground there?
local BESIDE = 20 -- px
function L.enter(area, x, y, free)
  local best, h = math.huge, L.height(area, x, y)
  if not free(0, 0) then
    for dy = -BESIDE, BESIDE, 4 do
      for dx = -BESIDE, BESIDE, 4 do
        local far = dx * dx + dy * dy
        if far < best and free(dx, dy) then
          best, h = far, L.height(area, x + dx, y + dy)
        end
      end
    end
  end
  return { x = x, y = y, h = h, off = 0 }
end
function L.stand(area, was, x, y)
  local h = L.height(area, x, y)
  local way = was.x and math.abs(x - was.x) + math.abs(y - was.y) or AWAY + 1
  if way > AWAY or math.abs(h - was.h) <= JUMP then
    was.h, was.off = h, 0
  else
    was.off = was.off + way
    if was.off > LASTS then
      was.h, was.off = h, 0
    end
  end
  was.x, was.y = x, y
  return was.h
end

function L.look(x, y, h, deep, turn)
  local yaw, tilt = math.rad(turn and turn.yaw or 0), math.rad(turn and turn.tilt or 30)
  local eye = { x = x, y = y + h, h = h, far = deep and (turn and turn.far or FAR / (turn and turn.zoom or 1)) or nil, free = turn ~= nil }
  eye.near = turn and turn.near or NEAREST
  eye.cos, eye.sin, eye.down, eye.flat = math.cos(yaw), math.sin(yaw), math.sin(tilt), math.cos(tilt)
  if deep then
    local farthest = turn and turn.farthest or FARTHEST
    local a = farthest / (farthest - eye.near)
    eye.a, eye.b = a / eye.far, a - eye.near * a
  else
    eye.a, eye.b = 1 / (2 * ROOM), 0.5
  end
  return eye
end

local function from(eye, x, y, h)
  local dx, dy, up = x - eye.x, 2 * (y + h - eye.y), LIFT * (h - eye.h)
  local rx, ry = dx * eye.cos + dy * eye.sin, dy * eye.cos - dx * eye.sin
  return rx, ry * eye.down - up * eye.flat, -(ry * eye.flat + up * eye.down)
end

function L.outside(eye, space, left, right, up, down)
  local a, b, c, d, e = true, true, true, true, eye.far ~= nil
  for i = 0, 7 do
    local x, y, h = space[i % 2 * 3 + 1], space[floor(i / 2) % 2 * 3 + 2], space[floor(i / 4) * 3 + 3]
    -- the ground of a point lies at its y without height, see from()
    local rx, ry, into = from(eye, x, y - h, h)
    local w = eye.far and 1 + into / eye.far or 1
    a, b = a and rx < -left * w, b and rx > right * w
    c, d = c and ry < -up * w, d and ry > down * w
    e = e and w <= eye.near
  end
  return a or b or c or d or e
end

-- A piece is five numbers: its corners, and a ball around it in px of space: x, 2 y, LIFT h, radius. One call costs as much
-- as a few hundred corners, so what lies between two pieces in the view is drawn with them when it is less than that.
-- hole = { x, y, reach, row, h }: a hole in the picture, x, y and reach as L.spot has them, through what is nearer than the
-- row (turned as in from()) and higher than h. Pieces that may be cut there are drawn on their own.
-- clear: with the eye behind the player, so many of the first pieces are left out where they are between the two: trees and the
-- like, which are no wall for the eye (see src/solid.lua).
-- lods = { errors, pieces } of a part: each piece is there several times, with fewer and fewer triangles. off: so many px of space
-- a surface may be away from where it is, at the distance of the middle of the view; further away it may be more.
-- open: { [piece] = true }, the others are behind walls.
local PIECE, BETWEEN = 5, 600
-- For each piece the ball, then for each level of it how many corners, after which one they begin, and the level they are stored with
local function unfold(lods)
  local n, from = #lods.errors, lods.pieces
  local size, flat, at = 4 + n, {}, 0
  local wide = 4 + 3 * n
  for i = 0, #from / size - 1 do -- in the order of the table, so that it stays an array
    for j = 1, 4 do
      flat[i * wide + j] = from[i * size + j]
    end
    for j = 5, wide do
      flat[i * wide + j] = 0
    end
  end
  for k = 1, n do
    for i = 0, #from / size - 1 do
      local count, own = from[i * size + 4 + k], i * wide + 1 + 3 * k
      if count > 0 or k == 1 then
        flat[own + 1], flat[own + 2], flat[own + 3] = count, at, k
        at = at + count
      else
        flat[own + 1], flat[own + 2], flat[own + 3] = flat[own - 2], flat[own - 1], flat[own]
      end
    end
  end
  lods.flat, lods.wide = flat, wide
end
local CLEAR = { reach = 8, down = 4, before = 0.94, over = 16 } -- px around the line to him, how far below what the eye looks
-- at, nearer than that part of the way, how far above his feet it reaches at least
local NOTHING = {}
L.NOTHING = NOTHING -- no piece of a part is seen
function L.seen(eye, pieces, left, right, up, down, draw, hole, clear, lods, off, open)
  local errors, size, shift, level, was = nil, PIECE, 0, 1, 1
  if lods then
    if not lods.flat then unfold(lods) end
    errors, pieces, size, shift = lods.errors, lods.flat, lods.wide, -1
  end
  local cos, sin, low, flat, far = eye.cos, eye.sin, eye.down, eye.flat, eye.far
  local ex, ey, eh = eye.x, 2 * eye.y, LIFT * eye.h
  local per = far and 1 / far or 0
  -- the sides of the view lean outwards, and with them the ball reaches further
  local l, r = math.sqrt(1 + (left * per) ^ 2), math.sqrt(1 + (right * per) ^ 2)
  local u, d = math.sqrt(1 + (up * per) ^ 2), math.sqrt(1 + (down * per) ^ 2)
  local at, from_, to, cut = 0, nil, nil, false
  local wide = hole and math.max(l, r, u, d)
  for i = 1, #pieces, size do
    local j = i + shift
    local n, dx, dy, dh, ball = pieces[i], pieces[j + 1] - ex, pieces[j + 2] - ey, pieces[j + 3] - eh, pieces[j + 4]
    -- height moves the ground of a point up in the picture, and from() adds it again: see there
    local ry = dy * cos - dx * sin
    local row, rx, into = ry, dx * cos + dy * sin, -(ry * flat + dh * low)
    ry = ry * low - dh * flat
    local w = 1 + into * per
    if
      (not open or open[(i - 1) / size + 1])
      and rx + ball * l >= -left * w
      and rx - ball * r <= right * w
      and ry + ball * u >= -up * w
      and ry - ball * d <= down * w
      and (not far or w + ball * per > eye.near)
    then
      local cuts, gone = false, false
      if errors then
        local may, k = off * max(w - ball * per, eye.near or 1), #errors
        while k > 1 and errors[k] > may do
          k = k - 1
        end
        k = i + 1 + 3 * k
        -- a little finer, when it goes on from the piece before then
        if from_ and was < pieces[k + 2] and pieces[i + 1 + 3 * was] - pieces[k] < BETWEEN then k = i + 1 + 3 * was end
        n, at, level = pieces[k], pieces[k + 1], pieces[k + 2]
      end
      if clear and i <= clear * size and w < CLEAR.before and dh + ball > CLEAR.over then
        local ay, reach = ry - CLEAR.down * w, ball + CLEAR.reach * w
        gone = rx * rx + ay * ay < reach * reach
      end
      if hole and row + ball > hole.row and eye.h + (dh + ball) / LIFT > hole.h then
        local ax, ay, reach = rx - hole.x * w, ry - hole.y * w, ball * wide + hole.reach * (w + ball * per)
        cuts = ax * ax + ay * ay < reach * reach
      end
      if from_ and (gone or cuts ~= cut or level ~= was or at - to > BETWEEN) then
        draw(from_ + 1, to - from_, cut)
        from_ = nil
      end
      if not gone then
        cut, was = cuts, level
        from_, to = from_ or at, at + n
      end
    end
    at = at + n
  end
  if from_ then draw(from_ + 1, to - from_, cut) end
end

-- Space is cut into cells (sight.cells along x, 2 y and LIFT h from sight.at, each sight.size px). sight.data: for each cell two bytes, which
-- row is for it, 0: the eye does not get there; then the rows, with a bit for each piece that can be seen from in there, whichever way the
-- eye looks. sight.parts: how many pieces each part has, 0: it is always drawn. sight.far: the same for the level "far", where it is cut into
-- others, 0: into the same ones. Made by tools/places3d/sight.py.
function L.open(sight, eye)
  if not eye.far then return nil end
  local at, n, size = sight.at, sight.cells, sight.size
  local back = eye.far * eye.flat -- from what it looks at to the eye
  local i = math.floor((eye.x - back * eye.sin - at[1]) / size)
  local j = math.floor((2 * eye.y + back * eye.cos - at[2]) / size)
  local k = math.floor((LIFT * eye.h + eye.far * eye.down - at[3]) / size)
  if i < 0 or j < 0 or k < 0 or i >= n[1] or j >= n[2] or k >= n[3] then return nil end
  local cell = ((i * n[2]) + j) * n[3] + k
  if sight.cell == cell then return sight.open end
  sight.cell, sight.open = cell, nil
  local low, high = sight.data:byte(2 * cell + 1, 2 * cell + 2)
  local row = low + 256 * high
  if row == 0 then return nil end
  local open, bit, from = {}, 0, 2 * n[1] * n[2] * n[3] + (row - 1) * sight.bytes
  local bytes = { sight.data:byte(from + 1, from + sight.bytes) }
  local function take(pieces)
    local o = pieces > 0 and {} or false
    for piece = 1, pieces do
      if math.floor(bytes[math.floor(bit / 8) + 1] / 2 ^ (bit % 8)) % 2 == 1 then o[piece] = true end
      bit = bit + 1
    end
    return o and next(o) == nil and NOTHING or o
  end
  for part, pieces in ipairs(sight.parts) do
    open[part] = take(pieces)
  end
  open.far = {}
  for part, pieces in ipairs(sight.far or {}) do
    open.far[part] = pieces > 0 and take(pieces) or open[part]
  end
  sight.open = open
  return open
end

-- Is that spot behind the eye?
function L.behind(eye, into) return eye.far ~= nil and 1 + into / eye.far <= eye.near end

-- From another side: along the line of sight until it meets the ground. The heights only know what the picture shows, so
-- what lies behind a wall there is passed.
local STEP, SKIN = 4, 9 -- px
local function meet(area, eye, x, y)
  for into = -0.8 * eye.far, 6 * eye.far, STEP do
    local w = 1 + into / eye.far
    local rx, down = x * w, y * w
    local ry, up = down * eye.down - into * eye.flat, -down * eye.flat - into * eye.down
    local h = eye.h + up / LIFT
    local ax, ay = eye.x + rx * eye.cos - ry * eye.sin, eye.y + (rx * eye.sin + ry * eye.cos) / 2 - h
    local under = L.height(area, ax, ay) - h
    if under >= 0 and under < SKIN then return ax, ay end
  end
end

-- A step to the right and down of the view, as one of the picture; as long as before
function L.steer(turn, dx, dy)
  local yaw = math.rad(turn.yaw)
  local ry = dy / math.sin(math.rad(turn.tilt))
  local x, y = dx * math.cos(yaw) - ry * math.sin(yaw), (dx * math.sin(yaw) + ry * math.cos(yaw)) / 2
  local long, was = math.sqrt(x * x + y * y), math.sqrt(dx * dx + dy * dy)
  if long == 0 then return 0, 0 end
  return x / long * was, y / long * was
end

-- The same on the ground itself, where all ways are as long in space: up is away from the eye
L.PACE = 1.35 -- times as fast as the px of the picture, which are twice as long to the north
function L.along(turn, dx, dy)
  local yaw = math.rad(turn.yaw)
  local cos, sin = math.cos(yaw) * L.PACE, math.sin(yaw) * L.PACE
  return dx * cos - dy * sin, (dx * sin + dy * cos) / 2
end

-- Who looks that way (Sprites.DIRS) is seen like this
local ROUND = { 0, 1, 2, 3, 7, 6, 5, 4 } -- clockwise
local AT = {}
for i, dir in ipairs(ROUND) do
  AT[dir] = i - 1
end
function L.facing(turn, dir) return AT[dir] and ROUND[(AT[dir] - floor(turn.yaw / 45 + 0.5)) % 8 + 1] or dir end

function L.spot(eye, x, y, h)
  local across, down, into = from(eye, x, y, h)
  local s = eye.far and 1 / max(eye.near, 1 + into / eye.far) or 1
  return across * s, down * s, s, into
end

function L.under(area, eye, x, y)
  if eye.free then return meet(area, eye, x, y) end
  local ax, ay = eye.x + x, eye.y - eye.h + y
  if not eye.far then return ax, ay end
  for _ = 1, 8 do
    local sx, sy, s = L.spot(eye, ax, ay, L.height(area, ax, ay))
    ax, ay = ax + (x - sx) / s, ay + (y - sy) / s
  end
  return ax, ay
end

function L.depth(eye, into)
  local z = eye.a * into + eye.b
  return eye.far and z / max(eye.near, 1 + into / eye.far) or z
end

-- Parts that are there only in some places: what the story changes, or what lies elsewhere for one place
function L.shown(part, place)
  return not (part.only and not part.only[place]) and not (part.except and part.except[place])
end

-- Closed rooms: places whose ground is there only for who is inside, like the Digi-Arena. Not what the story changes: there
-- everybody else sees another ground in its place (except). And a strip of something is no ground.
local GROUND = 100 -- px, each way
local function ground(p) -- the px it lies on
  local b = p.space
  if b then return b[1], b[2], b[4], b[5] end
  return unpack(p.box)
end
local function instead(p, q) -- do both fill the same place?
  local a, b, c, d = ground(p)
  local e, f, g, h = ground(q)
  local both = max(0, min(c, g) - max(a, e)) * max(0, min(d, h) - max(b, f))
  return both > 0.5 * max((c - a) * (d - b), (g - e) * (h - f))
end
function L.closed(area, place)
  if not area.rooms then
    area.rooms = {}
    local parts = L.files(area, "high")
    for _, p in ipairs(parts) do
      local a, b, c, d = ground(p)
      for k in pairs(not p.lit and min(c - a, d - b) >= GROUND and p.only or {}) do
        local open = false
        for _, q in ipairs(parts) do
          open = open or q.except ~= nil and q.except[k] == true and instead(p, q)
        end
        area.rooms[k] = area.rooms[k] or not open
      end
    end
  end
  return area.rooms[place] == true
end

-- Can't one see from one place into the other?
function L.apart(area, a, b)
  return a ~= b and (L.closed(area, a) or L.closed(area, b))
end

-- Two places are joined at an exit when both lie beside each other there: whoever takes it arrives where he already is.
-- area.ways names those with a longer way between them, like a bridge that the picture shows only the ends of.
local NEAR = 110 -- px between an exit and where one arrives
function L.region(content, area)
  if area.region then return area.region end
  local maps, region = content.maps, { land = area, places = {}, arrows = area.arrows or {}, open = {}, w = area.w, h = area.h }
  local list = {}
  for index in pairs(area.places) do
    list[#list + 1] = index
  end
  table.sort(list)
  for _, index in ipairs(list) do
    local at, info = area.places[index], maps.info(index)
    if info then
      local p = { place = index, x = at[1], y = at[2], parts = {}, joins = {} }
      for k, e in pairs(info.exits or {}) do
        local to, t = area.places[e.map], info.triggers[k]
        local x, y
        if to and e.map ~= index and t and t.x1 and not t.button then x, y = maps.arrival(e.map, e.trigger) end
        local long = false
        for _, way in ipairs(area.ways or {}) do
          long = long or way[1] == index and way[2] == e.map or way[2] == index and way[1] == e.map
        end
        if x then
          local dx = x + to[1] - at[1] - (t.x1 + t.x2 + 1) * 4
          local dy = y + to[2] - at[2] - (t.y1 + t.y2 + 1) * 4
          if long or math.abs(dx) < NEAR and math.abs(dy) < NEAR then p.joins[k] = e.map end
        end
      end
      region.places[#region.places + 1] = p
    end
  end
  area.region = region
  return region
end

return L
