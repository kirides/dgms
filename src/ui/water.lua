-- Reflections in the water of a place: those who walk there are drawn once more, upside down, where the picture shows
-- water. An addition of ours. Where water is says content.game.maps.water[number of the picture]
-- (data/games/<id>/water.lua):
--   colours = { "52bdff", ... }  what water looks like in the layers below the people (moving colours as they are at
--     first)
--   light = { ... }              what it looks like in light layers there, which are laid over the floor
--   moving = true                every colour that moves is water, too;   empty = true: and where these layers show
--                                nothing
--   high = px the ground lies above the water, on the picture; without it that is measured for each spot (W.rise)
--   ground = { { x1, y1, x2, y2, high }, ... }  parts of the picture where the measuring does not see it, long bridges
--     for example
--   shadow = { ... }             what shadows on the water look like, for bridges;   alpha, tint = other than in
--     data/ui/field.lua
-- On the picture a point that lies `high` above the water is mirrored 2 * high below itself, however far away the edge
-- is.
local found, ffi = pcall(require, "ffi") -- not everywhere, in browsers for example
local Settings = require("src.settings")
local Layers = require("src.ui.layers")
local Native = require("src.native")
local G = require("src.gfx")
local U = require("data.ui.field").water
local Layout = require("src.ui.layout")
local W = {}
local shader

-- One byte for each px of the picture, 255 for water. layers: those below the people, the lowest first; w, h: size of
-- the first one. A place has a million of these numbers, so they are read as they lie in memory where that is possible
-- (W.memory).
W.memory = found
function W.mask(layers, w, h, rule, moving)
  local quick = Native.there
  for _, l in ipairs(layers) do
    quick = quick and l.index
  end
  local function set(colours)
    local out = {}
    for _, c in ipairs(colours or {}) do -- in memory red comes first, the lowest byte
      out[tonumber(c:sub(5, 6) .. c:sub(3, 4) .. c:sub(1, 2), 16)] = true
    end
    return out
  end
  local wet, light, out =
    set(rule.colours), set(rule.light), not quick and W.memory and ffi.new("uint8_t[?]", w * h) or {}
  if not W.memory and not quick then
    for i = 0, w * h - 1 do
      out[i] = 0
    end
  end
  if rule.empty and not quick then
    for i = 0, w * h - 1 do
      out[i] = 255
    end
  end
  local function number(rgba) -- of a colour, nil for none
    local r, g, b, a = rgba:byte(1, 4)
    return a > 0 and r + g * 256 + b * 65536 or nil
  end
  local list, code = {}, { [0] = "\1", [255] = "\2" } -- for C++
  for _, l in ipairs(layers) do
    if l.index and (not l.blend or rule.light) then
      local is = {} -- number of a colour -> what it makes of the px below, nil: nothing
      for i = 1, 255 do
        local c = l.palette[i] and number(l.palette[i])
        if c and not l.blend then
          is[i] = (wet[c] or rule.moving and moving[i]) and 255 or 0
        elseif c and light[c] then
          is[i] = 255
        end
      end
      if quick then
        local makes = {}
        for i = 0, 255 do
          makes[i + 1] = code[is[i]] or "\0"
        end
        for _, v in ipairs({ l.index, l.w, l.h, table.concat(makes) }) do
          list[#list + 1] = v
        end
      end
      local px = W.memory and ffi.cast("const uint8_t *", l.index)
      for y = 0, quick and -1 or math.min(h, l.h) - 1 do
        local from, to = y * l.w, y * w
        for x = 0, math.min(w, l.w) - 1 do
          local v = is[px and px[from + x] or l.index:byte(from + x + 1)]
          if v then out[to + x] = v end
        end
      end
    elseif not l.blend or rule.light then
      local px = W.memory and ffi.cast("const uint32_t *", l.rgba)
      for y = 0, math.min(h, l.h) - 1 do
        local from, to = y * l.w, y * w
        for x = 0, math.min(w, l.w) - 1 do
          local c
          if px then
            c = px[from + x]
          else
            local r, g, b, a = l.rgba:byte(4 * (from + x) + 1, 4 * (from + x) + 4)
            c = r + g * 256 + b * 65536 + a * 0x1000000
          end
          if c >= 0x1000000 then -- not see-through
            c = c % 0x1000000
            if not l.blend then
              out[to + x] = wet[c] and 255 or 0
            elseif light[c] then
              out[to + x] = 255
            end
          end
        end
      end
    end
  end
  if quick then return Native.call("water", list, w, h, rule.empty) end
  if W.memory then return ffi.string(out, w * h) end
  local rows = {}
  for y = 0, h - 1 do
    local row = {}
    for x = 0, w - 1 do
      row[x + 1] = out[y * w + x] == 255 and "\255" or "\0"
    end
    rows[y + 1] = table.concat(row)
  end
  return table.concat(rows)
end

-- What tells one rule from another
local function mark(rule)
  local n = 7
  local words = table.concat(rule.colours or {}, ",") .. "|" .. table.concat(rule.light or {}, ",")
  words = words .. "|" .. table.concat(rule.shadow or {}, ",") .. tostring(rule.empty) .. tostring(rule.moving)
  for i = 1, #words do
    n = (n * 31 + words:byte(i)) % 4294967291
  end
  return ("%.0f"):format(n)
end

-- Before Layers.prepare(), which needs the px no longer; rule: nil for a place without water
-- Without reflections nothing is made, and map.dry keeps the rule for W.switch.
function W.prepare(map, rule)
  if not rule then return map end
  if not Settings.reflections then
    map.dry = rule
    return map
  end
  local moving = {}
  for _, c in ipairs(map.cycles or {}) do
    for i = c.from, c.from + c.count - 1 do
      moving[i] = true
    end
  end
  local below = {}
  for _, l in ipairs(map.layers) do
    if Layers.below(map, l) then below[#below + 1] = l end
  end
  if #below == 0 then return map end
  local w, h = below[1].w, below[1].h
  local function make()
    local dark = not rule.high and rule.shadow and W.mask(below, w, h, { colours = rule.shadow }, {}) or nil
    return { water = W.mask(below, w, h, rule, moving), dark = dark }
  end
  -- from the disk if the map says how (src/diskcache.lua); map.fill: they are only put there
  local m = map.keep and map.keep("water-" .. map.number .. "-" .. mark(rule), make) or make()
  if map.fill then return map end
  local mask = love.graphics.newImage(love.image.newImageData(w, h, "r8", m.water))
  mask:setFilter("nearest", "nearest")
  map.water = { mask = mask, w = w, h = h, rule = rule, last = {} }
  if not rule.high then map.water.rise = W.rise(w, h, map.blocked, m.water, m.dark) end
  return map
end

-- When the player turns the reflections on or off in this place. load: gives the map once more, with its px
function W.switch(map, load, of)
  if map.dry and Settings.reflections then
    map.water, map.dry = W.prepare(load(of), map.dry).water, nil
  elseif map.water and not Settings.reflections then
    map.water, map.dry = nil, map.water.rule
  end
end

-- How high the ground lies above the water, measured in the picture: returns a function (x, y) -> px, nil where no
-- water is below. Looking down from the feet there is free ground, then the wall down to the water; what is blocked is
-- the wall. Heights come in steps of 16 px.
-- A thin edge is a beach, or a bridge if its shadow lies in the water below: that lies as far down as the bridge is
-- high.
function W.rise(w, h, blocked, water, shadow)
  local function wet(x, y) return water:byte(y * w + x + 1) == 255 end
  local function dark(x, y) return shadow:byte(y * w + x + 1) == 255 end
  local function step(px) return math.floor(px / 16 + 0.5) * 16 end
  local function column(x, y)
    if x < 0 or x >= w or y < 0 then return nil end
    local wall, edge = 0, nil
    for at = y, math.min(h - 6, y + U.reach) do
      if not edge and wet(x, at) then return 0 end -- wading
      if wet(x, at) and wet(x, at + 2) and wet(x, at + 5) then
        if wall >= 9 then return step(wall) end
        if not shadow or not edge then return 0 end
        local from
        for s = at, math.min(h - 1, at + U.bridge) do
          if dark(x, s) then
            from = from or s
          elseif from then
            if s - from >= 6 then return step(s - edge) end
            from = nil
          end
        end
        return 0
      elseif blocked(x, at) then
        wall, edge = wall + 1, edge or at
      elseif not edge and at - y > U.inland then
        return nil
      end
    end
  end
  local known = {}
  return function(x, y)
    x, y = math.floor(x / 4) * 4, math.floor(y / 4) * 4
    local key = y * w + x
    if known[key] == nil then
      -- What stands at the edge makes the wall look higher, so the lowest one nearby counts. Water level only counts
      -- close by.
      local least = column(x, y) or false
      for side = -1, 1, 2 do
        for d = 4, U.aside, 4 do
          if x + side * d < 0 or x + side * d >= w or blocked(x + side * d, y) then break end
          local high = column(x + side * d, y)
          if high and (high > 0 or d <= 8) and (not least or high < least) then least = high end
        end
      end
      -- At the foot of an island one wades: there is free water right behind.
      for up = 4, 16, 4 do
        if y < up or blocked(x, y - up) then break end
        if wet(x, y - up) then least = 0 end
      end
      known[key] = least
    end
    return known[key] or nil
  end
end

-- How high somebody at x, y stands above the water: as given for the spot, for the place, or measured
function W.high(water, x, y)
  for _, g in ipairs(water.rule.ground or {}) do
    if x >= g[1] and y >= g[2] and x <= g[3] and y <= g[4] then return g[5] end
  end
  return water.rule.high or water.rise(x, y)
end

local pair = {}
local function sendPair(name, a, b)
  pair[1], pair[2] = a, b
  shader:send(name, pair)
end

-- list = { { x, y = feet on the picture, sprite, pose, ticks = as G.fieldSprite takes them }, ... };
-- cx, cy: the point of the picture that lies at 0, 0 now
function W.draw(map, list, cx, cy, t)
  local water, lg = map.water, love.graphics
  if not water or not Settings.reflections or #list == 0 then return end
  shader = shader
    or lg.newShader([[
    // Places are counted in px: the short numbers of phones would not do for those of a large screen.
    #ifndef LOVE_HIGHP_OR_MEDIUMP
    #define LOVE_HIGHP_OR_MEDIUMP
    #endif
    #define LONG LOVE_HIGHP_OR_MEDIUMP
    extern Image mask; extern LONG vec2 origin; extern LONG vec2 zoom; extern LONG vec2 size; extern LONG vec2 wave;
    extern vec3 tint; extern float mix_; extern LONG float foot; extern LONG float fade; extern LONG float px;
    vec4 effect(vec4 c, Image t, vec2 uv, vec2 p) {
      LONG vec2 spot = p;
      #ifdef love_PixelCoord
      spot = love_PixelCoord; // the same, but p is short
      #endif
      LONG vec2 at = floor((spot - origin) / zoom) + 0.5;
      if (at.x < 0.0 || at.y < 0.0 || at.x >= size.x || at.y >= size.y) return vec4(0.0);
      uv.x += floor(sin(at.y * wave.y + wave.x) * (1.0 + (at.y - foot) * 0.02) + 0.5) * px;
      if (uv.x < 0.0 || uv.x > 1.0) return vec4(0.0);
      vec4 s = Texel(t, uv);
      float a = s.a * c.a * Texel(mask, at / size).r * clamp(1.0 - (at.y - foot) * fade, 0.0, 1.0);
      return vec4(mix(s.rgb, tint, mix_), a);
    }]])
  local rule, d = water.rule, lg.getCanvas() and lg.getCanvas():getDPIScale() or lg.getDPIScale()
  local ox, oy = lg.transformPoint(-cx, -cy)
  local ex, ey = lg.transformPoint(1 - cx, 1 - cy)
  shader:send("mask", water.mask)
  sendPair("size", water.w, water.h)
  sendPair("origin", ox * d, oy * d)
  sendPair("zoom", (ex - ox) * d, (ey - oy) * d)
  sendPair("wave", t * U.speed % (2 * math.pi), U.wave) -- small, for the short numbers of phones
  shader:send("tint", rule.tint or U.tint)
  shader:send("mix_", U.mix)
  shader:send("fade", U.fade)
  local step = math.max(0, t - (water.t or t)) * U.settle
  water.t = t
  for i, o in ipairs(list) do
    local high, last = W.high(water, o.x, o.y), water.last[#list - i] -- the player is the last one
    if last and math.abs(o.x - last.x) + math.abs(o.y - last.y) < 32 then -- up a ladder it does not jump
      high = last.high + Layout.clamp((high or last.high) - last.high, -step, step)
    end
    last = last or {}
    last.high, last.x, last.y = high or 0, o.x, o.y
    water.last[#list - i] = last
    local y = math.floor(o.y + 2 * (high or 0) + 0.5)
    shader:send("foot", y)
    shader:send("px", 1 / o.sprite.w)
    lg.setShader(shader)
    lg.push()
    lg.translate(o.x - cx, y - cy)
    lg.scale(1, -1)
    G.fieldSprite(o.sprite, o.pose, o.ticks, 0, 0, rule.alpha or U.alpha, nil, true)
    lg.pop()
    lg.setShader() -- sends the drawing off, before the next one has other values
  end
  lg.setColor(1, 1, 1)
end

return W
