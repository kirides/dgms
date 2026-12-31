-- Movement on a per-pixel collision mask. No LÖVE calls, so it can be tested on its own.
-- A port of the original (Digimon World DS, 0x020C6228, 0x020C6314, 0x022011CC and 0x022008C8).
local W = {}
local floor = math.floor
local band = require("bit").band

-- A step looks at each px of the body, 120 of them, and fast forward does 20 steps for a picture: that took a phone 30 ms. Who makes such a
-- function (x, y) -> blocked can therefore say here how to ask for all px of a box at once: W.whole[blocked] = function(x1, y1, x2, y2), with
-- the same answer as asking for each of them. Without it they are asked for one by one, as for the walls of a mod.
W.whole = setmetatable({}, { __mode = "k" })

-- That function for a mask in s, from byte `head` on, w x h px with one bit for each. outside: the answer for px beyond it.
-- turned: words of 32 bits, their highest bit first, and w a multiple of 32; else bytes, their lowest bit first
function W.bits(s, head, w, h, outside, turned)
  return function(x1, y1, x2, y2)
    x1, y1, x2, y2 = floor(x1), floor(y1), floor(x2), floor(y2)
    if x2 < x1 or y2 < y1 then return false end
    if x1 < 0 or y1 < 0 or x2 >= w or y2 >= h then
      if outside then return true end
      x1, y1, x2, y2 = math.max(x1, 0), math.max(y1, 0), math.min(x2, w - 1), math.min(y2, h - 1)
      if x2 < x1 or y2 < y1 then return false end
    end
    for y = y1, y2 do
      local from, to = y * w + x1, y * w + x2
      local first, last = floor(from / 8), floor(to / 8)
      for i = first, last do
        local a, b = i == first and from % 8 or 0, i == last and to % 8 or 7
        local v
        if turned then
          v, a, b = s:byte(head + i - i % 4 + 4 - i % 4), 7 - b, 7 - a
        else
          v = s:byte(head + i + 1)
        end
        if v ~= 0 and band(v, 2 ^ (b + 1) - 2 ^ a) ~= 0 then return true end
      end
    end
    return false
  end
end

-- The same for a box from x1, y1 on and before x2, y2
function W.box(x1, y1, x2, y2, ax, ay, bx, by)
  local x, y = math.max(math.ceil(x1), ax), math.max(math.ceil(y1), ay)
  return x <= bx and x < x2 and y <= by and y < y2
end

-- The same for several: wall, and .block of each in `list`
function W.join(wall, list)
  local function blocked(x, y)
    if wall(x, y) then return true end
    for i = 1, #list do
      if list[i].block(x, y) then return true end
    end
    return false
  end
  local whole = W.whole[wall]
  for i = 1, #list do
    whole = whole and W.whole[list[i].block] and whole
  end
  if whole then
    W.whole[blocked] = function(x1, y1, x2, y2)
      if whole(x1, y1, x2, y2) then return true end
      for i = 1, #list do
        if W.whole[list[i].block](x1, y1, x2, y2) then return true end
      end
      return false
    end
  end
  return blocked
end

-- Corners of the body that push it back out: { horizontal, vertical } direction of the push.
-- bits 1 upper left, 2 lower left, 4 upper right, 8 lower right
local CORNERS = { { 1, 1 }, { 1, -1 }, { -1, 1 }, { -1, -1 } }
local PUSH = { [3] = { 1, 0 }, [5] = { 0, 1 }, [10] = { 0, -1 }, [12] = { -1, 0 } } -- a whole side is blocked
local STUCK = { [6] = true, [9] = true, [15] = true } -- opposite corners: the step is undone

-- Which corners of a body standing at x, y (its lower middle) touch a wall. body = { w, h }, half its size.
local function corners(blocked, x, y, body)
  local w, h, cy = body.w, body.h, y - body.h
  local whole = W.whole[blocked]
  if whole then
    if not whole(x - w, cy - h, x + w - 1, cy + h - 1) then return 0 end
    return (whole(x - w, cy - h, x - 1, cy - 1) and 1 or 0)
      + (whole(x - w, cy, x - 1, cy + h - 1) and 2 or 0)
      + (whole(x, cy - h, x + w - 1, cy - 1) and 4 or 0)
      + (whole(x, cy, x + w - 1, cy + h - 1) and 8 or 0)
  end
  local function hit(x1, y1, x2, y2)
    for py = y1, y2 do
      for px = x1, x2 do
        if blocked(px, py) then return true end
      end
    end
    return false
  end
  return (hit(x - w, cy - h, x - 1, cy - 1) and 1 or 0)
    + (hit(x - w, cy, x - 1, cy + h - 1) and 2 or 0)
    + (hit(x, cy - h, x + w - 1, cy - 1) and 4 or 0)
    + (hit(x, cy, x + w - 1, cy + h - 1) and 8 or 0)
end
W.corners = corners

-- One step of (vx, vy) pixels. A blocked corner pushes the body away by one pixel, up to eight times, which
-- is what makes it slide along diagonal walls. Returns true if p moved.
function W.step(blocked, p, vx, vy, body)
  if vx == 0 and vy == 0 then return false end
  local ox, oy = p.x, p.y
  local x, y = ox + vx, oy + vy
  local first = vy ~= 0 and (vx ~= 0 and 8 or 0) or 1
  for i = first, first + 7 do
    local c = corners(blocked, floor(x), floor(y), body)
    if c == 0 then break end
    if STUCK[c] then
      x, y = ox, oy
      break
    end
    local push = PUSH[c]
    if push then
      x, y = x + push[1], y + push[2]
    else
      for b, d in ipairs(CORNERS) do
        if floor(c / 2 ^ (b - 1)) % 2 == 1 then
          if i % 2 == 0 then x = x + d[1] end
          if i % 2 == 1 or i >= 8 then y = y + d[2] end
        end
      end
    end
  end
  p.x, p.y = x, y
  return x ~= ox or y ~= oy
end

-- Eight-way step for a direction: `speed` pixels along x or y, and half of that vertically on a diagonal.
function W.velocity(dx, dy, speed)
  local ax, ay = math.abs(dx), math.abs(dy)
  if ax == 0 and ay == 0 then return 0, 0 end
  local sx, sy = dx < 0 and -1 or 1, dy < 0 and -1 or 1
  if ay < ax * 0.41 then return sx * speed, 0 end
  if ax < ay * 0.41 then return 0, sy * speed end
  return sx * speed, sy * speed / 2
end

-- Who of `list` ({ block = function (x, y) }) stops a body at x, y. Whom it only touches does, unless it could not move
-- at all then: those let it out.
function W.solid(wall, list, x, y, body, speed)
  local free, all = {}, {}
  for i, o in ipairs(list) do
    all[i] = o
    if corners(o.block, floor(x), floor(y), body) == 0 then free[#free + 1] = o end
  end
  if #free == #all then return all end
  local blocked = W.join(wall, all)
  for dx = -1, 1 do
    for dy = -1, 1 do
      local vx, vy = W.velocity(dx, dy, speed)
      if W.step(blocked, { x = x, y = y }, vx, vy, body) then return all end
    end
  end
  return free
end

-- Rectangles are numbered; the lowest one that holds the cell of pixel x, y counts (inclusive, 8x8 cells). Those of
-- Lost Evolution have slanting sides: holds(x, y).
function W.trigger(triggers, x, y)
  local cx, cy = floor(x / 8), floor(y / 8)
  local best
  for k, t in pairs(triggers) do
    if
      cx >= t.x1
      and cx <= t.x2
      and cy >= t.y1
      and cy <= t.y2
      and (not best or k < best)
      and (not t.holds or t.holds(x, y))
    then
      best = k
    end
  end
  return best
end

-- Rectangle fired by walking in direction vx, vy, or nil (0x022018E4). `last` is the one fired or arrived in
-- before: it stays silent until the player has left every rectangle. Returns the fired one and the new `last`.
function W.fire(triggers, x, y, vx, vy, last)
  local k = W.trigger(triggers, x, y)
  if not k then return nil, nil end
  local t = triggers[k]
  local d = t.dirs
  local on = t.always or (vx < 0 and d.left) or (vx > 0 and d.right) or (vy < 0 and d.up) or (vy > 0 and d.down)
  if on and k ~= last then return k, k end
  return nil, last
end
return W
