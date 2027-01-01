-- The parts the original menus are made of, cut out of the game's own pictures (game.menu names them,
-- data/games/<id>/menu.lua). new(parts, panel, sprite, colours) returns get(name): { w, h, rgba, l, t, r, b, out } or
-- nil. l, t, r, b: how much stays as it is at each side when the part takes another size (compose), what is between
-- them is repeated.
local Sprites = require("src.rom.fieldsprites")
local Native = require("src.native")
local Fold = require("src.fold")
local M = {}

local CLEAR = string.char(0, 0, 0, 0)

local function bytes(c)
  return string.char(math.floor(c[1] * 255 + 0.5), math.floor(c[2] * 255 + 0.5), math.floor(c[3] * 255 + 0.5))
end

local function hex(s)
  return (s:gsub("..", function(d) return string.char(tonumber(d, 16)) end))
end

-- The box { x, y, w, h } of a picture as rows of pixels, each a string with four bytes for one: a table for each pixel
-- took a PS Vita ten times as long
local function crop(p, box)
  local rows = {}
  local x, wide = box[1], math.max(0, math.min(box[3], p.w - box[1]))
  local beside = CLEAR:rep(box[3] - wide)
  for y = 0, box[4] - 1 do
    if y % 32 == 31 then Native.pause() end
    local at = ((box[2] + y) * p.w + x) * 4
    rows[y + 1] = box[2] + y < p.h and p.rgba:sub(at + 1, at + wide * 4) .. beside or CLEAR:rep(box[3])
  end
  return rows
end

-- The pixels of a row through f(pixel) -> another one or nil; f is asked once for each colour
local function through(f)
  return setmetatable({}, {
    __index = function(known, px)
      known[px] = f(px) or px
      return known[px]
    end,
  })
end

local function put(row, x, w, px) return row:sub(1, x * 4) .. px:rep(w) .. row:sub((x + w) * 4 + 1) end

-- What can be done with the pixels, in this order: every step is { kind, ... }, places count from the corner of the
-- part.
local STEPS = {
  -- takes n columns or rows out
  columns = function(rows, from, n)
    for y, row in ipairs(rows) do
      rows[y] = row:sub(1, from * 4) .. row:sub((from + n) * 4 + 1)
    end
  end,
  rows = function(rows, from, n)
    for _ = 1, n do
      table.remove(rows, from + 1)
    end
  end,
  -- fills a box with the pixels of one column of the same rows: takes words off a plate
  wipe = function(rows, x, y, w, h, from)
    for j = y + 1, y + h do
      rows[j] = put(rows[j], x, w, rows[j]:sub(from * 4 + 1, from * 4 + 4))
    end
  end,
  -- takes the pixels of some colours out
  drop = function(rows, ...)
    local gone = {}
    for _, c in ipairs({ ... }) do
      gone[hex(c)] = true
    end
    local to = through(function(px) return gone[px:sub(1, 3)] and CLEAR end)
    for y, row in ipairs(rows) do
      rows[y] = row:gsub("....", to)
    end
  end,
  -- clears a box
  clear = function(rows, x, y, w, h)
    for j = y + 1, y + h do
      rows[j] = put(rows[j], x, w, CLEAR)
    end
  end,
}

-- A number for everything a part is made from, so that one kept on the disk is made anew when its description changes
local function sum(v, n)
  local s
  if type(v) == "table" then
    local keys = {}
    for k in pairs(v) do
      keys[#keys + 1] = k
    end
    table.sort(keys, function(a, b) return tostring(a) < tostring(b) end)
    for _, k in ipairs(keys) do
      n = sum(v[k], sum(k, n))
    end
    s = "{" .. #keys
  else
    s = tostring(v)
  end
  for i = 1, #s do
    n = (n * 31 + s:byte(i)) % 4294967291
  end
  return n
end

-- get(name) for the parts of a game. panel(name, colours, nil, tiles) and sprite(number) read its pictures,
-- colours[key] = { r, g, b }: what the fills of a part are changed to, since those of the original are too light for
-- thin letters. keep: as in src/diskcache.lua, or nil.
function M.new(parts, panel, sprite, colours, keep)
  local made = {}
  local function source(def)
    if def.panel then return panel(def.panel, def.colours, nil, def.tiles) end
    local s = sprite(def.sprite)
    local f = def.frame or 0
    if not s or f >= s.count then return nil end
    return { w = s.w, h = s.h, rgba = Sprites.box(s, f) }
  end
  local get
  local function make(def)
    local p = source(def)
    if not p then return nil end
    Native.pause()
    local rows = crop(p, def.box or { 0, 0, p.w, p.h })
    for _, s in ipairs(def.steps or {}) do
      STEPS[s[1]](rows, s[2], s[3], s[4], s[5], s[6])
    end
    local new = {}
    for from, key in pairs(def.fills or {}) do
      new[hex(from)] = colours[key] and bytes(colours[key]) or nil
    end
    if next(new) then
      local to = through(function(px)
        local n = new[px:sub(1, 3)]
        return n and px:byte(4) > 0 and n .. px:sub(4)
      end)
      for y, row in ipairs(rows) do
        if y % 16 == 0 then Native.pause() end
        rows[y] = row:gsub("....", to)
      end
    end
    if def.without then -- only what differs from another part: a sign without its plate
      local b = get(def.without)
      if not b then return nil end
      for y, row in ipairs(rows) do
        if y % 8 == 0 then Native.pause() end
        local out, from = {}, (y - 1 + (def.dy or 0)) * b.w + (def.dx or 0)
        for x = 0, #row / 4 - 1 do
          local px, at = row:sub(x * 4 + 1, x * 4 + 4), (from + x) * 4
          out[x + 1] = px == b.rgba:sub(at + 1, at + 4) and CLEAR or px
        end
        rows[y] = table.concat(out)
      end
    end
    local e = def.edges or { 0, 0, 0, 0 }
    return {
      w = #rows[1] / 4,
      h = #rows,
      rgba = table.concat(rows),
      l = e[1],
      t = e[2],
      r = e[3],
      b = e[4],
      out = def.out or 0,
    }
  end
  function get(name)
    if made[name] == nil then
      local def = parts[name]
      if not def or not keep then
        made[name] = def and make(def) or false
      else
        local n = sum(def, 7)
        for _, key in pairs(def.fills or {}) do -- in any order
          n = (n + sum({ key, colours[key] or false }, 7)) % 4294967291
        end
        if def.without then n = sum(parts[def.without], n) end
        made[name] = keep(("part-%s-%.0f"):format((name:gsub("%s", "_")), n), function() return make(def) end) or false
      end
      Fold.add(made[name])
    end
    return made[name] or nil
  end
  return get
end

-- One direction of compose: pieces { from, to, n } so that a, a repeated middle and b fill `size`
local function along(whole, a, b, size)
  local out = {}
  if size <= a + b then
    a = math.min(a, math.floor(size / 2))
    b = math.min(b, size - a)
  end
  if a > 0 then out[1] = { 0, 0, a } end
  local middle, at = whole - a - b, a
  while at < size - b and middle > 0 do
    local n = math.min(middle, size - b - at)
    out[#out + 1] = { a, at, n }
    at = at + n
  end
  if b > 0 then out[#out + 1] = { whole - b, size - b, b } end
  return out
end

-- What to copy for a part to become w x h: a list of { from x, from y, to x, to y, w, h }
function M.compose(p, w, h)
  local out = {}
  for _, y in ipairs(along(p.h, p.t, p.b, h)) do
    for _, x in ipairs(along(p.w, p.l, p.r, w)) do
      out[#out + 1] = { x[1], y[1], x[2], y[2], x[3], y[3] }
    end
  end
  return out
end

return M
