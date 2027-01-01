-- The places of Digimon Story: Lost Evolution, with the same functions as src/rom/dwmaps.lua.
--
-- A place is a script (src/rom/lescript.lua). They have numbers of their own; a table in the program gives the file in
-- SCRIPT_DATA_ROM.PAK. Beside its commands a file has the points of the place, where people stand and walk to and where
-- one arrives ("trigger" is the number of such a point here), and its zones, each with four corners.
-- STAGE_DATA.PAK: file 0 has 16 x s32 for each place: 0 its number, 5 its name, 3 the group of its wild ones, 8 what of
-- it holds, 6 its music, 11 the picture behind battles, 14 and 15 most enemies and percent for a single one.
--
-- Pictures: a table in the program, 8 x s16 each: numbers in MAP_INFO, MAP_COLL and MAP_NSCR, _NCGR, _NCLR for the
-- layer behind the people, then the same three for the one in front of them; -1 = none.
--   MAP_COLL  u32 w, h in pixels, u32 w, u32 bytes, then 1 bit per pixel in words of 32, highest bit first,
--             1 = blocked
--   MAP_INFO  "IPAM", 1, s16 ?, ?, x, y, u32 moving colours, where, u32 things on the map, where
--     moving colours, 16 bytes: u8 ?, row of the palette, first, last colour, u16 ticks, u16 ?, s8 step
--     things, 16 bytes: u32 name of the sprite, s16 x, y, z, u8 0 over, 1 among, 2 below the people, u8 animation
local bit = require("bit")
local Bytes = require("src.rom.bytes")
local Lang = require("src.lang")
local lescript = require("src.rom.lescript")
local nitro = require("src.rom.nitro")
local Maps = require("src.rom.maps")
local Native = require("src.native")
local Words = require("src.rom.words")
local band, rshift = bit.band, bit.rshift
local char, floor = string.char, math.floor
-- Commands of the scripts that tell about a place before it is played
local PICTURE, ZONE, STAND, LEAVE = 50, 52, 54, 70
local M = {}
-- What is where in STAGE_DATA, see the top: the numbers of each place, the first file with wild ones, and how many bytes
-- each of these takes. The records of Super Xros Wars are shorter.
M.LAYOUT = { fields = 16, group = 3, background = 4, name = 5, most = 14, one = 15, slot = 28 }

-- Script files ----------------------------------------------------------------
-- { code = Bytes, start, points = { [n] = { x, y } }, zones = { [n] = { x1, y1, ... x4, y4 } } }
function M.script(s)
  local r = Bytes.new(s)
  assert(r:str(0, 4) == "daeh", "not a script")
  local out = { code = r, start = r:u32(4), points = {}, zones = {} }
  local p = r:u32(8)
  while p + 6 <= r.n and r:s16(p) ~= -1 do
    out.points[r:s16(p)] = out.points[r:s16(p)] or { r:s16(p + 2), r:s16(p + 4) }
    p = p + 6
  end
  p = r:u32(12)
  while p + 18 <= r.n and r:s16(p) ~= -1 do
    local z = {}
    for i = 1, 8 do
      z[i] = r:s16(p + 2 * i)
    end
    out.zones[r:s16(p)] = out.zones[r:s16(p)] or z
    p = p + 18
  end
  return out
end

-- A zone as the field wants it: the cells around it, and holds(x, y) for the corners. button: it only works
-- when the player presses it
function M.zone(z, button)
  local x1, y1 = math.min(z[1], z[3], z[5], z[7]), math.min(z[2], z[4], z[6], z[8])
  local x2, y2 = math.max(z[1], z[3], z[5], z[7]), math.max(z[2], z[4], z[6], z[8])
  local function holds(x, y)
    local side
    for i = 1, 7, 2 do
      local k = i % 8 + 2
      local ax, ay, bx, by = z[i], z[i + 1], z[k > 8 and 1 or k], z[k > 8 and 2 or k + 1]
      local d = (bx - ax) * (y - ay) - (by - ay) * (x - ax)
      if d ~= 0 then
        if side and (d > 0) ~= side then return false end
        side = d > 0
      end
    end
    return x >= x1 and x <= x2 and y >= y1 and y <= y2
  end
  return {
    x1 = floor(x1 / 8),
    y1 = floor(y1 / 8),
    x2 = floor(x2 / 8),
    y2 = floor(y2 / 8),
    dirs = {},
    always = not button,
    button = button or nil,
    holds = holds,
    middle = { floor((z[1] + z[3] + z[5] + z[7]) / 4), floor((z[2] + z[4] + z[6] + z[8]) / 4) },
  }
end

-- Pictures --------------------------------------------------------------------
-- Where the entry of tile tx, ty stands: a picture is kept in squares of 32 x 32 tiles, those at the edge smaller
local function place(tx, ty, w, h)
  local bx, by = floor(tx / 32) * 32, floor(ty / 32) * 32
  local bw, bh = math.min(32, w - bx), math.min(32, h - by)
  return by * w + bx * bh + (ty - by) * bw + tx - bx
end

-- The entries of all tiles from left to right, row by row
local function rows(ns, w, h)
  local out = {}
  for ty = 0, h - 1 do
    for tx = 0, w - 1, 32 do
      local at = 12 + 2 * place(tx, ty, w, h)
      out[#out + 1] = ns:slice(at, at + 2 * math.min(32, w - tx))
    end
  end
  return table.concat(out)
end

-- moving: { [colour] = true }, see maps.picture in src/rom/maps.lua
function M.layer(cells, tiles, colours, moving)
  local ns, rh = nitro.sections(cells).NRCS, nitro.sections(tiles).RAHC
  local w, h = ns:u16(0) / 8, ns:u16(2) / 8
  local bpp4, from = rh:u32(4) == 3, rh:u32(20)
  local size = bpp4 and 32 or 64
  local pal, used = {}, false
  for i, c in ipairs(colours) do
    pal[i - 1] = char(floor(c[1] * 255 + 0.5), floor(c[2] * 255 + 0.5), floor(c[3] * 255 + 0.5), 255)
  end
  pal[0] = char(0, 0, 0, 0) -- never seen, also not among the moving colours of src/ui/layers.lua
  if Native.there and w % 1 == 0 and h % 1 == 0 then
    local index, seen = Native.call("cells", rows(ns, w, h), w, h, rh.s, from, bpp4)
    return { w = w * 8, h = h * 8, index = index, palette = pal, moves = Maps.uses(seen, moving, 0) }
  end
  local function paint()
    local cache = {}
    local function tile(e)
      if cache[e] then return cache[e] end
      local at, rows = from + band(e, 0x3FF) * size, {}
      for y = 0, 7 do
        local Y, row = band(e, 0x800) ~= 0 and 7 - y or y, {}
        for x = 0, 7 do
          local X = band(e, 0x400) ~= 0 and 7 - x or x
          local q = at + (bpp4 and Y * 4 + floor(X / 2) or Y * 8 + X)
          local v = q < rh.n and rh:u8(q) or 0
          if bpp4 then
            v = X % 2 == 1 and rshift(v, 4) or band(v, 15)
            if v ~= 0 then v = v + rshift(e, 12) * 16 end
          end
          if moving[v] then used = true end
          row[x + 1] = char(v)
        end
        rows[y] = table.concat(row)
      end
      cache[e] = rows
      return rows
    end
    local out = {}
    for ty = 0, h - 1 do
      local line = {}
      for tx = 0, w - 1 do
        line[tx + 1] = tile(ns:u16(12 + 2 * place(tx, ty, w, h)))
      end
      for y = 0, 7 do
        local row = {}
        for i = 1, w do
          row[i] = line[i][y]
        end
        out[#out + 1] = table.concat(row)
      end
    end
    return table.concat(out)
  end
  local index = paint()
  return { w = w * 8, h = h * 8, index = index, palette = pal, moves = used }
end

function M.mask(s)
  local r = Bytes.new(s)
  local w, h = r:u32(0), r:u32(4)
  return function(x, y)
    x, y = floor(x), floor(y)
    if x < 0 or y < 0 or x >= w or y >= h then return true end
    local at, n = 16 + 4 * floor((y * w + x) / 32), 31 - x % 32
    return floor(r:u8(at + floor(n / 8)) / 2 ^ (n % 8)) % 2 == 1
  end,
    w,
    h
end

-- What moves and what stands on a map, and how its two layers lie (0x020A942C): turned = the first one in front,
-- between = the people stand between them instead of in front, solid = percent of the front one that is seen. Things:
-- order 0 in front of the people, 1 among them, 2 behind; layer 0 in front of the map, 1 between, 2 like the people.
function M.info(s)
  local r = Bytes.new(s)
  assert(r:str(0, 4) == "IPAM", "not a map")
  local cycles, things = {}, {}
  local more = r:u32(4) == 2 -- Super Xros Wars: one word more in front of everything
  local h, at = more and 4 or 0, more and 32 or 16
  local head = { turned = r:u8(8 + h) ~= 0, between = r:u8(9 + h) ~= 0, solid = r:s16(10 + h) }
  for i = 0, r:u32(at) - 1 do
    local o = r:u32(at + 4) + 16 * i + h
    local first, last = r:u8(o + 2), r:u8(o + 3)
    cycles[#cycles + 1] = {
      from = r:u8(o + 1) * 16 + first,
      count = last - first + 1,
      step = r:s8(o + 8),
      back = false,
      wait = math.max(1, r:u16(o + 4)),
    }
  end
  for i = 0, r:u32(at + 8) - 1 do
    local o = r:u32(at + 12) + 16 * i + h
    things[#things + 1] = {
      name = r:u32(o),
      x = r:s16(o + 4),
      y = r:s16(o + 6),
      anim = r:s16(o + 8),
      order = r:u8(o + 10),
      layer = r:u8(o + 11),
    }
  end
  return cycles, things, head
end

-- Wild ones: least and most that a step adds to the counter of the field, how many species, where they begin; 28 bytes each: enemy, ?, flags that
-- have to be set or, with a minus, not to be, and at 20 how often it comes, at 24 the list of what it leaves.
-- area: the record of the place; first: the number of the first enemy
function M.group(s, area, first, layout)
  layout = layout or M.LAYOUT
  local long = layout.slot == 28
  local r = Bytes.new(s)
  local g = {
    step = { r:u32(0), r:u32(4) },
    pick = {},
    slots = {},
    area = { most = area[layout.most], one = area[layout.one] },
  }
  g.script = lescript.WILD
  for i = 0, r:u32(8) - 1 do
    local o, when, any = r:u32(12) + layout.slot * i, {}, false
    for k = 1, 4 do
      local f = r:s16(long and o + 2 + 2 * k or o + 4 * k)
      when[k] = f ~= -1 and f ~= 0 and { math.abs(f), f >= 0 }
      any = any or when[k]
    end
    g.pick[#g.pick + 1] = {
      species = first + r:s16(o),
      when = any and when or nil,
      percent = r:s16(o + 20),
      loot = long and { list = r:s16(o + 24) } or nil,
    }
  end
  return g
end

-- Which part of the picture shows none of the layers
function M.open(layers)
  local a, b = layers[1], layers[2]
  if b and (a.w ~= b.w or a.h ~= b.h) then b = nil end
  if Native.there then return Native.call("holes", a.index, b and b.index) / #a.index end
  local n, at = 0, a.index:find("\0", 1, true)
  while at do
    if not b or b.index:byte(at) == 0 then n = n + 1 end
    at = a.index:find("\0", at + 1, true)
  end
  return n / #a.index
end

-- Fills the few px where no layer shows anything with colour c, in the lowest layer: its picture gets one more colour
function M.plug(layers, c, moving)
  local a, b = layers[1], layers[2]
  if b and (a.w ~= b.w or a.h ~= b.h) then return end
  local free = 255
  while free > 0 and (moving[free] or a.index:find(char(free), 1, true)) do
    free = free - 1
  end
  if free == 0 then return end
  local out, from, at = {}, 1, a.index:find("\0", 1, true)
  while at do
    if not b or b.index:byte(at) == 0 then
      out[#out + 1], out[#out + 2], from = a.index:sub(from, at - 1), char(free), at + 1
    end
    at = a.index:find("\0", at + 1, true)
  end
  a.index = table.concat(out) .. a.index:sub(from)
  a.palette[free] = char(floor(c[1] * 255 + 0.5), floor(c[2] * 255 + 0.5), floor(c[3] * 255 + 0.5), 255)
end

-- Map picture n with all that belongs to it, as src/scenes/field.lua wants a map
function M.picture(cfg, n)
  local a9 = cfg.a9
  local at = cfg.pictures + 16 * n
  local function part(kind, i) return cfg.pak(kind).read(a9:s16(at + 2 * i)) end
  local cycles, things, head = M.info(part("MAP_INFO", 0))
  local moving = {}
  for _, c in ipairs(cycles) do
    for i = c.from, c.from + c.count - 1 do
      moving[i] = true
    end
  end
  local map =
    { layers = {}, number = n, keep = cfg.keep, spriteOver = not head.between, cycles = cycles, things = things }
  for k = 0, 1 do
    if a9:s16(at + 4 + 6 * k) >= 0 then
      local pic = cfg.keep(
        "map-" .. n .. "-" .. k,
        function()
          return M.layer(
            part("MAP_NSCR", 2 + 3 * k),
            part("MAP_NCGR", 3 + 3 * k),
            nitro.palette(part("MAP_NCLR", 4 + 3 * k)),
            moving
          )
        end
      )
      pic.name = (k == 1) ~= head.turned and "b" or "a"
      map.layers[#map.layers + 1] = pic
    end
  end
  if #map.layers == 2 then
    if head.turned then
      map.layers[1], map.layers[2] = map.layers[2], map.layers[1]
    end
    -- in sixteenths, both rounded down, so a little darker than its parts (measured in melonDS: 6 and 9 for 40 percent)
    if head.solid < 100 then
      map.layers[2].blend = { floor(head.solid * 0.16) / 16, floor((100 - head.solid) * 0.16) / 16 }
    end
  end
  -- Where no layer shows anything, there is the first of their colours (seen in melonDS). Beyond a picture without such
  -- places it is black, since our view may reach there; the single px some of them lack are filled.
  local behind = cfg.keep("map-" .. n .. "-behind", function()
    local open = M.open(map.layers)
    if open == 0 then return false end
    local c = nitro.palette(part("MAP_NCLR", 4))[1]
    return { c[1], c[2], c[3], open }
  end)
  map.back = { 0, 0, 0 }
  if behind and behind[4] < 0.01 then
    M.plug(map.layers, behind, moving)
  elseif behind then
    map.back = { behind[1], behind[2], behind[3] }
  end
  if a9:s16(at + 2) >= 0 then
    map.blocked, map.w, map.h = M.mask(part("MAP_COLL", 1))
  end
  if not map.w or map.w == 0 or map.h == 0 then
    map.blocked = function() return false end
    map.w, map.h = map.layers[1].w, map.layers[1].h
  end
  map.zone = function() return 0 end
  return map
end

-- What STAGE_DATA says about the places: [number of a place] = { [0] = 16 numbers }, see the top
function M.stages(s, layout)
  local r, out, n = Bytes.new(s), {}, (layout or M.LAYOUT).fields
  for o = 0, r.n - 4 * n, 4 * n do
    local d = {}
    for i = 0, n - 1 do
      local v = r:u32(o + 4 * i)
      d[i] = v >= 0x80000000 and v - 0x100000000 or v
    end
    out[d[0]] = d
  end
  return out
end

-- The places ------------------------------------------------------------------
-- cfg: a9 (reader of the program), scripts = { address, count }, pictures = address, pak(name) -> archive,
-- spriteOf(name of a sprite) -> number, name(n) -> name of a place and its id, say(state), hero, quiet
function M.new(cfg)
  local a9, files, places = cfg.a9, {}, {} -- place -> file and back
  local out = { count = 0, hasArrows = true, wild = lescript.WILD }
  for i = 0, cfg.scripts[2] - 1 do
    local id, file = a9:s16(cfg.scripts[1] + 4 * i), a9:s16(cfg.scripts[1] + 4 * i + 2)
    if id >= 0 and file >= 0 then
      files[id], places[file] = file, id
      out.count = math.max(out.count, id + 1)
    end
  end
  local layout, dialect = cfg.layout or M.LAYOUT, cfg.dialect
  local leave = dialect and dialect.LEAVE or LEAVE
  local scripts, stage = cfg.pak(cfg.archive or "SCRIPT_DATA_ROM"), M.stages(cfg.pak("STAGE_DATA").read(0), layout)
  out.stage = stage

  local open = {}
  local function get(index)
    if open[index] == nil then
      local s = files[index] and scripts.read(files[index])
      -- seven numbers from 4001 on have a file that is no script: they do not exist
      open[index] = s and #s > 16 and s:sub(1, 4) == "daeh" and M.script(s) or false
      if open[index] then open[index].dialect = dialect end
    end
    return open[index] or nil
  end
  out.source = get

  local info = {}
  function out.info(index)
    local s = get(index)
    if not s then return nil end
    if not info[index] then
      local d, st = { index = index, triggers = {}, exits = {} }, stage[index]
      Words.put(d, "name", cfg.name(st and st[layout.name] or -1))
      if st then
        d.background = st[layout.background]
        d.music = nil
        d.most, d.one = st[layout.most], st[layout.one]
      end
      local whole = lescript.walk(s, s.start, function(o, a)
        if o == PICTURE and not d.picture then
          d.picture = a[2]
        elseif o == ZONE and s.zones[a[1]] and a[2] > 0 then
          d.triggers[a[1]] = d.triggers[a[1]] or M.zone(s.zones[a[1]], cfg.press and a[3] == 3)
          -- the first place its script can lead to
          lescript.walk(s, a[2], function(op, b)
            if op == leave and not d.exits[a[1]] and places[b[1]] then
              d.exits[a[1]] = { map = places[b[1]], trigger = b[2] }
            end
          end)
        end
      end)
      if st and not whole then d.broken = true end -- those without a stage are no places to walk in
      info[index] = d
    end
    return info[index]
  end

  function out.arrival(index, trigger)
    local s = get(index)
    if not s then return nil end
    local p = s.points[trigger]
    if not p then -- a scene: its script says where the player stands, or shows another part of the picture
      lescript.walk(s, s.start, function(o, a)
        if o == STAND then p = p or s.points[a[2]] end
      end)
    end
    if p then return p[1], p[2] end
    return 128, 96
  end

  -- Wild ones: one group for a place, content.groups[index]
  function out.groups(index)
    local st = stage[index]
    return st and st[layout.group] >= 0 and { [0] = index } or {}
  end

  function out.picture(n) return M.picture(cfg, n) end

  -- A picture of the size of a screen: cfg.sheets = address of { NSCR, NCGR, NCLR } in the archives BG_*, as u32 or
  -- (cfg.shortSheets) s16
  function out.sheet(n)
    local function part(k)
      if cfg.shortSheets then return a9:s16(cfg.sheets + 6 * n + 2 * k) end
      return a9:u32(cfg.sheets + 12 * n + 4 * k)
    end
    return cfg.keep(
      "sheet-" .. n,
      function()
        return M.layer(
          cfg.pak("BG_NSCR").read(part(0)),
          cfg.pak("BG_NCGR").read(part(1)),
          nitro.palette(cfg.pak("BG_NCLR").read(part(2))),
          {}
        )
      end
    )
  end

  -- Super Xros Wars: a place without a map, where a script only shows pictures of its own
  local function blank()
    local map = { layers = {}, keep = cfg.keep, cycles = {}, things = {}, back = { 0, 0, 0 }, w = 256, h = 192 }
    map.blocked = function() return false end
    map.zone = function() return 0 end
    return map
  end

  function out.load(index)
    local d = out.info(index)
    if not (d and (d.picture or dialect and stage[index])) then return nil end
    local map = d.picture and out.picture(d.picture) or blank()
    map.info = d
    out.things = map.things
    return map
  end

  -- What stands on the map without a script: src/scenes/field.lua asks for it right after load()
  function out.objects()
    local list = {}
    for _, t in ipairs(out.things or {}) do
      local n = cfg.spriteOf(t.name)
      if n then
        list[#list + 1] = {
          sprite = n,
          x = t.x,
          y = t.y,
          pose = 100 + t.anim,
          layer = t.layer,
          depth = lescript.DEPTH * (1 - t.order),
          open = true,
        }
      end
    end
    return list
  end

  function out.script(index, state, host)
    local s = get(index)
    if not s then return nil end
    state.flags[cfg.hero.boyFlag] = not state.flags[cfg.hero.girlFlag] or nil
    local say = cfg.say(state)
    return lescript.new({
      code = s.code,
      dialect = dialect,
      points = s.points,
      zones = s.zones,
      zone = function(z, button) return M.zone(z, cfg.press and button) end,
      start = s.start,
      place = index,
      stage = stage[index],
      mapOf = function(file) return places[file] end,
      flags = state.flags,
      vars = state.vars,
      items = state.items,
      host = host,
      hero = cfg.hero,
      text = say.text,
      person = say.person,
      itemName = say.itemName,
      ports = cfg.ports,
      portName = function(i)
        local text, id = cfg.name(i)
        return Lang.say(id, text)
      end,
      enemy = cfg.enemy,
      file = function(n) return places[n] and get(places[n]) end, -- a script by the number of its file
      other = function(id)
        local o = get(id)
        return o and { code = o.code, points = o.points, zones = o.zones, start = o.start }
      end,
    })
  end
  return out
end

return M
