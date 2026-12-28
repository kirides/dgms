-- Pictures of what mods of others add: files of the mod (.png), those of something in the game, or the same in other
-- colours. content.modArt = { figures = { [species] = art }, walkers and faces = { [number] = art }, icons and pictures =
-- { [item] = art }, looks = { [skill] = skill whose pictures and sounds it has } }, art = { file = "x.png", width, height
-- (of one picture of a sheet), animations, ticks, feet, body, read = function(name) -> bytes, like = number in the game,
-- tint = { hue, light, red, green, blue }, over = true: takes the place of the one with this number, model: as in
-- src/model.lua }
local Log = require("src.log")
local Cache = require("src.cache")
local A = {}
local LARGEST, PICTURE = 2048, 256 -- px of a side: of a file, and of one picture in it
local CHEER = require("data.games.frames").walker.cheer
local DIRS = { up = 0, upright = 1, right = 2, downright = 3, upleft = 4, left = 5, downleft = 6, down = 7 }
-- Lines of a sheet, from the top: 1, 4 or 8 of them. Each is one direction, its first picture stands.
local LINES = {
  [1] = { {} },
  [4] = { { "down", "downleft", "downright" }, { "left" }, { "up", "upleft", "upright" }, { "right" } },
  [8] = { { "down" }, { "downleft" }, { "left" }, { "upleft" }, { "up" }, { "upright" }, { "right" }, { "downright" } },
}
LINES[9] = LINES[8] -- and a line for cheering
for name in pairs(DIRS) do
  table.insert(LINES[1][1], name)
end

-- How long a picture of the animation is seen: ticks = 8, or { stand = 20, walk = 5 }
local function ticksOf(art, name)
  if type(art.ticks) == "table" then return art.ticks[name] or 8 end
  return art.ticks or 8
end

-- Is there a readable picture? Returns { w, h, rgba }, or nil and why not. Without LÖVE (tests) nobody can tell.
function A.decode(bytes)
  if not (love and love.image) then return nil, "no pictures here" end
  local ok, out = pcall(function()
    local data = love.image.newImageData(love.filesystem.newFileData(bytes, "picture.png"))
    local w, h = data:getDimensions()
    if w > LARGEST or h > LARGEST then error("larger than 2048 px", 0) end
    if data:getFormat() ~= "rgba8" then
      local plain = love.image.newImageData(w, h)
      plain:mapPixel(function(x, y) return data:getPixel(x, y) end)
      data:release()
      data = plain
    end
    local out = { w = w, h = h, rgba = data:getString() }
    data:release() -- Lua does not know how large it is, and would keep it for long
    return out
  end)
  if ok then return out end
  return nil, tostring(out)
end

-- Colours turned by hue degrees, light times as bright, and each part times red, green, blue
local function coloured(rgba, t)
  local hue, light = math.rad(t.hue or 0), t.light or 1
  local c, s = math.cos(hue), math.sin(hue)
  local function row(a, b, d) return a + (1 - a) * c, b - b * c, d - d * c end
  local r1, r2, r3 = row(0.299, 0.587, 0.114)
  local rr, rg, rb = r1 + 0.168 * s, r2 + 0.330 * s, r3 - 0.497 * s
  local gr, gg, gb = 0.299 - 0.299 * c - 0.328 * s, 0.587 + 0.413 * c + 0.035 * s, 0.114 - 0.114 * c + 0.292 * s
  local br, bg, bb = 0.299 - 0.3 * c + 1.25 * s, 0.587 - 0.588 * c - 1.05 * s, 0.114 + 0.886 * c - 0.203 * s
  local seen = {}
  local function part(v, by) return math.max(0, math.min(255, math.floor(v * light * (by or 1) + 0.5))) end
  return (
    rgba:gsub("....", function(px)
      local new = seen[px]
      if not new then
        local r, g, b, a = px:byte(1, 4)
        new = a == 0 and px
          or string.char(
            part(rr * r + rg * g + rb * b, t.red),
            part(gr * r + gg * g + gb * b, t.green),
            part(br * r + bg * g + bb * b, t.blue),
            a
          )
        seen[px] = new
      end
      return new
    end)
  )
end
A.coloured = coloured

-- A battle figure in other colours, with all it does
local function figure(sp, t)
  if not sp.rgba then return sp end
  local out = {}
  for k, v in pairs(sp) do
    out[k] = v
  end
  out.rgba = coloured(sp.rgba, t)
  if sp.picture then
    out.picture = function(n)
      local p = sp.picture(n)
      if not p then return nil end
      local new = {}
      for k, v in pairs(p) do
        new[k] = v
      end
      new.rgba = p.rgba and coloured(p.rgba, t)
      return new
    end
  end
  return out
end

-- A walking or menu sprite in other colours
local function sprite(sp, t)
  local out = {}
  for k, v in pairs(sp) do
    out[k] = v
  end
  out.rgba, out.pieces = coloured(require("src.rom.fieldsprites").sheet(sp), t), nil
  return out
end

-- Picture n of a sheet, from 0 on: beside each other, then line after line
local function cut(p, w, h, n)
  local across, out = math.floor(p.w / w), {}
  local left, top = n % across * w, math.floor(n / across) * h
  for y = 0, h - 1 do
    local at = 4 * ((top + y) * p.w + left)
    out[y + 1] = p.rgba:sub(at + 1, at + 4 * w)
  end
  return table.concat(out)
end

-- The part of picture n that begins left, top px in it, w x h px large
local function piece(p, across, wide, high, n, left, top, w, h)
  local x0, y0, out = n % across * wide + left, math.floor(n / across) * high + top, {}
  for y = 0, h - 1 do
    local at = 4 * ((y0 + y) * p.w + x0)
    out[y + 1] = p.rgba:sub(at + 1, at + 4 * w)
  end
  return table.concat(out)
end

-- How a file is divided: the size of one picture, how many beside each other, and lines of them; raises an error when
-- the size does not fit
local function divided(p, art)
  local w, h = art.width or p.w, art.height or p.h
  if w < 1 or h < 1 or w ~= math.floor(w) or h ~= math.floor(h) or p.w % w ~= 0 or p.h % h ~= 0 then
    error(("%dx%d cannot be divided into pictures of %sx%s"):format(p.w, p.h, tostring(w), tostring(h)), 0)
  end
  if w > PICTURE or h > PICTURE then error(("one picture is larger than %d px"):format(PICTURE), 0) end
  return w, h, p.w / w, p.h / h
end

-- One animation of an author, { 1, 2, 3, ticks = 8, flip = true } or with { 2, ticks = 4, flip = true } for one
-- picture, as a list of { n = picture from 0 on, ticks, flip }
local function steps(list, name, count, ticks)
  if type(list) == "number" then list = { list } end
  if type(list) ~= "table" or #list == 0 then error(("animation %s: a list of pictures expected"):format(name), 0) end
  local out = {}
  for i, f in ipairs(list) do
    if type(f) ~= "table" then f = { f } end
    local n, t = f[1], f.ticks or list.ticks or ticks or 8
    if type(n) ~= "number" or n ~= math.floor(n) or n < 1 or n > count then
      error(("animation %s: there is no picture %s, only 1 to %d"):format(name, tostring(n), count), 0)
    end
    if type(t) ~= "number" or not (t >= 1 and t <= 3600) then
      error(("animation %s: ticks are 1 to 3600"):format(name), 0)
    end
    local flip = f.flip
    if flip == nil then flip = list.flip end
    out[i] = { n = n - 1, ticks = math.floor(t), flip = flip == true }
  end
  return out
end

local function pair(v, x, y)
  if type(v) ~= "table" then return x, y end
  return tonumber(v[1]) or x, tonumber(v[2]) or y
end

-- A walking sprite from a sheet. Without `animations` there is a line for each direction, see LINES. With them:
-- "stand" and "walk" for all directions, "walk_left" and so on for one, "cheer", or the number the game knows it by.
function A.walker(p, art)
  local w, h, across, down = divided(p, art)
  local rgba, count = {}, across * down
  for n = 0, count - 1 do
    rgba[n + 1] = cut(p, w, h, n)
  end
  local sp = { w = w, h = h, count = count, rgba = table.concat(rgba), anims = {} }
  local k = art.scale or 1 -- px of the sheet for one of the map
  local ax, ay = pair(art.feet, math.floor(w / 2), h - 1)
  local bw, bh = pair(art.body, math.min(24, math.floor(w / k)), math.min(16, math.floor(h / k)))
  if k ~= 1 then sp.scale = k end
  local function put(anim, list)
    local out = {}
    for i, f in ipairs(list) do
      out[i] = { ax = ax, ay = ay, bw = bw, bh = bh, flip = f.flip, frame = f.n, ticks = f.ticks }
      if k ~= 1 then
        out[i].turn, out[i].sx, out[i].sy, out[i].dx, out[i].dy = 0, 1 / k, 1 / k, 0, 0
      end
    end
    sp.anims[anim] = out
  end
  if not art.animations then
    local lines = LINES[down]
    if not lines then error("a sheet has 1, 4, 8 or 9 lines of pictures, or animations", 0) end
    local still = art.stand or 0
    if still >= across then error("stand: there have to be more pictures in a line, for the walk", 0) end
    local function row(line, from, to, name)
      local out = {}
      for k = from, to do
        out[#out + 1] = { n = (line - 1) * across + k - 1, ticks = ticksOf(art, name), flip = false }
      end
      return out
    end
    for line, dirs in ipairs(lines) do
      for _, dir in ipairs(dirs) do
        put(DIRS[dir], row(line, 1, math.max(1, still), "stand"))
        put(8 + DIRS[dir], row(line, still + 1, across, "walk"))
      end
    end
    if down == 9 then put(CHEER, row(9, 1, across, "cheer")) end
    return sp
  end
  local lists = {}
  for name, list in pairs(art.animations) do
    lists[name] = steps(list, tostring(name), count, ticksOf(art, name))
    local kind, dir = tostring(name):match("^(%a+)_(%a+)$")
    local known = name == "stand" or name == "walk" or name == "cheer" or type(name) == "number"
    if not known and not ((kind == "stand" or kind == "walk") and DIRS[dir]) then
      error(("there is no animation %s for a walking sprite"):format(tostring(name)), 0)
    end
  end
  local function first(...) -- of several names
    for _, name in ipairs({ ... }) do
      if lists[name] then return lists[name] end
    end
  end
  for dir, n in pairs(DIRS) do
    local near = dir:match("left$") or dir:match("right$") or dir -- slanting: as to that side
    local walk = first("walk_" .. dir, "walk_" .. near, "walk")
    local stand = first("stand_" .. dir, "stand_" .. near) or walk and { walk[1] }
    stand = lists.stand and not first("stand_" .. dir, "stand_" .. near) and lists.stand or stand
    stand = stand or first("stand_down", "walk_down") or select(2, next(lists))
    put(n, stand)
    put(8 + n, walk or stand)
  end
  if lists.cheer then put(CHEER, lists.cheer) end
  for name, list in pairs(lists) do
    if type(name) == "number" then put(name, list) end
  end
  return sp
end

-- A battle figure, one picture or a sheet: `animations` has stand, attack, hurt and special (its own move, see
-- src/ownmove.lua; without it attack is shown), else the lines are these, from the top. As src/rom/nitro.lua makes them. body: how large it is while it stands, from its feet up; the rest of a picture is
-- room for its movements, and does not count when it is fitted into a place.
local POSES = { "stand", "attack", "hurt", "special" }
local IS = { stand = true, attack = true, hurt = true, special = true }
-- again() -> p: reads the file once more, so that it need not stay in memory for poses that are seen later or never
function A.figure(p, art, again)
  local w, h, across, down = divided(p, art)
  local count = across * down
  again = again or function() return p end
  local fx, fy = pair(art.feet, math.floor(w / 2), h)
  local bw, bh = pair(art.body, w, h)
  local left, top = math.floor(fx) - math.floor(bw / 2), math.floor(fy) - bh
  if bw % 1 ~= 0 or bh % 1 ~= 0 or bw < 1 or bh < 1 or left < 0 or top < 0 or left + bw > w or top + bh > h then
    error("body and feet: there is less room in one picture", 0)
  end
  local function picture(n)
    return { w = w, h = h, rgba = cut(again(), w, h, n), x = -math.floor(bw / 2) - left, y = -bh - top }
  end
  local lists = {}
  for name, list in pairs(art.animations or {}) do
    if not IS[name] then
      error(("a battle figure has stand, attack, hurt and special, not %s"):format(tostring(name)), 0)
    end
    lists[name] = steps(list, name, count, ticksOf(art, name))
  end
  if not art.animations and count > 1 then
    if down > #POSES then error("a battle figure has up to 4 lines: stand, attack, hurt, special", 0) end
    for line = 1, down do
      local list = {}
      for k = 1, across do
        list[k] = { n = (line - 1) * across + k - 1, ticks = ticksOf(art, POSES[line]) }
      end
      lists[POSES[line]] = list
    end
  end
  local base = lists.stand and lists.stand[1].n or 0
  local sp = { w = bw, h = bh, x = -math.floor(bw / 2), y = -bh, middle = { 0, -math.floor(bh / 2) } }
  sp.rgba = piece(p, across, w, h, base, left, top, bw, bh)
  if not next(lists) then return sp end
  lists.stand = lists.stand or { { n = base, ticks = 60 } }
  sp.poses = {}
  for name, list in pairs(lists) do
    local row = { ticks = 0, even = true }
    for i, f in ipairs(list) do
      row[i], row.ticks = { f.n + 1, f.ticks }, row.ticks + f.ticks
    end
    sp.poses[name] = row
  end
  function sp.picture(n) return picture(n - 1) end
  if art.model then
    local m = {}
    for key, v in pairs(art.model) do
      m[key] = v
    end
    -- a little more room than in the sheet, for what is seen from behind; back: where that picture begins
    local more = 8
    m.w, m.h, m.fx, m.fy = w + 2 * more, h + 2 * more, fx + more, fy + more
    m.x, m.y = -math.floor(bw / 2) - left - more, -bh - top - more
    m.back = -(m.w - m.fx)
    sp.model = m
  end
  return sp
end

-- A picture of an item; from a sheet it moves (src/ui/icons.lua)
function A.item(p, art)
  local w, h, across, down = divided(p, art)
  local count = across * down
  if count == 1 then return p end
  local out = { w = w, h = h, rgba = cut(p, w, h, 0), frames = {} }
  local list = art.animations and select(2, next(art.animations))
  if not list then
    list = {}
    for k = 1, count do
      list[k] = k
    end
  end
  local made = {}
  for i, f in ipairs(steps(list, "of the item", count, ticksOf(art, "stand"))) do
    made[f.n] = made[f.n] or { w = w, h = h, rgba = cut(p, w, h, f.n) }
    out.frames[i] = { picture = made[f.n], ticks = f.ticks }
  end
  return out
end

-- A portrait beside what somebody says
function A.portrait(p)
  local f = { ax = 0, ay = 0, bw = p.w, bh = p.h, flip = false, frame = 0, ticks = 1 }
  return { w = p.w, h = p.h, count = 1, rgba = p.rgba, anims = { [0] = { f } } }
end

-- The same in other colours
local function thing(p, t)
  if not p.rgba then return p end
  return { w = p.w, h = p.h, rgba = coloured(p.rgba, t) }
end
local TINT = { figures = figure, walkers = sprite, faces = sprite, icons = thing, pictures = thing }

local MAKE = { figures = A.figure, walkers = A.walker, faces = A.portrait, icons = A.item, pictures = A.item }

-- The files of battle figures read last, whole. One can be 16 MB, and each pose is cut out only when it is first seen.
local sheets = Cache.sized(8, 24 * 2 ^ 20, function(p) return #p.rgba end)

-- Reads a file of a mod and makes of it what its kind needs, or returns nil and why not
function A.make(kind, art)
  local p, why = A.decode(art.read(art.file) or "")
  if not p then return nil, why end
  local again
  if kind == "figures" then
    sheets:put(art, p)
    function again() return sheets:get(art) or sheets:put(art, assert(A.decode(art.read(art.file) or ""))) end
  end
  local ok, out = pcall(MAKE[kind], p, art, again)
  if ok then return out end
  return nil, tostring(out)
end

-- What takes the place of something in the game has to stand where that stood, and to know all that it could do
local FIT = {}
function FIT.walkers(sp, old, art)
  local usual = old.anims[7] or select(2, next(old.anims))
  sp.below, sp.shadow, sp.body = old.below, old.shadow, old.body
  for n, list in pairs(sp.anims) do
    local f = (old.anims[n] or usual or {})[1]
    for _, own in ipairs(not art.body and f and list or {}) do
      own.bw, own.bh = f.bw, f.bh
    end
  end
  for n in pairs(old.anims) do
    sp.anims[n] = sp.anims[n] or sp.anims[7]
  end
end
function FIT.figures(sp, old)
  if not old.y then return end
  local down, picture = old.y + old.h - (sp.y + sp.h), sp.picture
  sp.y, sp.middle[2], sp.shadow = sp.y + down, sp.middle[2] + down, old.shadow
  if sp.model then sp.model.y = sp.model.y + down end
  function sp.picture(n)
    local p = picture and picture(n) -- a new one each time
    if p then p.y = p.y + down end
    return p
  end
end

local function load(kind, art, old)
  local out, why = A.make(kind, art)
  if not out then Log.warn("mod", "%s: %s", art.file, tostring(why)) end
  if out and old and art.over and FIT[kind] then FIT[kind](out, old, art) end
  if out and kind == "figures" then out.over = art.over end
  return out or art.over and old
end

-- As many as of the game's own stay in memory (src/rom/shared.lua), and no more than so many bytes of each kind: a mod
-- can bring pictures for every Digimon there is.
local KEPT, BYTES = { figures = 40, walkers = 80, faces = 40, icons = 160, pictures = 40 }, 16 * 2 ^ 20
local function sizeOf(p)
  local n = #(p.rgba or "")
  for _, f in ipairs(p.frames or {}) do
    n = n + #(f.picture.rgba or "")
  end
  return n
end

-- The functions of the content that give pictures also answer for what mods have added
function A.join(content, set)
  local art = content.modArt
  -- What comes back has to be the same table for as long as it is seen: the screens keep what they made of it
  local function layer(name, kind, make)
    local own, made = content[name], Cache.sized(KEPT[kind], BYTES, sizeOf)
    if not next(art[kind]) then return end
    set(content, name, function(n, ...)
      local a = n and art[kind][n]
      -- the player wants the figures of the game, not those of resource packs
      local classic = a and a.over and kind == "figures" and require("src.settings").models == "off"
      if not a or classic then return own and own(n, ...) end
      local had = made:get(n)
      if had == nil and a.make then -- of a game
        local sp = a.make()
        had = made:put(n, sp and a.tint and TINT[kind](sp, a.tint) or sp or false)
      elseif had == nil then
        had = made:put(n, make(a, own) or false)
      end
      return had or nil
    end)
  end
  layer("sprite", "figures", function(a, own)
    if a.file then return load("figures", a, a.over and own and own(a.number)) end
    local sp = own and own(a.like)
    return sp and a.tint and figure(sp, a.tint) or sp
  end)
  layer("fieldSprite", "walkers", function(a, own)
    if a.file then return load("walkers", a, a.over and own and own(a.number)) end
    local sp = own and own(a.like)
    return sp and a.tint and sprite(sp, a.tint) or sp
  end)
  layer("menuSprite", "faces", function(a, own)
    if a.file then return load("faces", a) end
    local sp = own and own(a.like)
    return sp and a.tint and sprite(sp, a.tint) or sp
  end)
  local function thing(a, own)
    if a.file then return load("icons", a) end
    return own and own(a.like)
  end
  local plain = content.itemPicture -- the game's own, not one of these icons
  layer("itemIcon", "icons", thing)
  if next(art.icons) or next(art.pictures) then
    for id, a in pairs(art.icons) do
      art.pictures[id] = art.pictures[id] or a
    end
    layer("itemPicture", "pictures", function(a)
      if a.file then return load("pictures", a) end
      return plain and plain(a.like) or content.itemIcon and content.itemIcon(a.like)
    end)
  end
  local fx = content.skillFx
  if fx and next(art.looks) then
    local function look(id)
      for _ = 1, 10 do -- one that looks like another one of a mod
        if not art.looks[id] then break end
        id = art.looks[id]
      end
      return id
    end
    local mine = setmetatable({}, { __index = fx })
    function mine.timeline(id, party) return fx.timeline(look(id), party) end
    set(content, "skillFx", mine)
  end
  local text = content.skillText
  set(content, "skillText", function(id)
    local s = content.skills[id]
    if s and s.text then return s.text end
    return text and text(id)
  end)
  local itemText, itemName = content.itemText, content.itemName
  set(content, "itemText", function(id)
    local it = content.items and content.items[id]
    if it and art.items[id] then return it.text end
    return itemText and itemText(id)
  end)
  set(content, "itemName", function(id)
    if art.items[id] and content.items[id] then return content.items[id].name end
    return itemName and itemName(id) or tostring(id)
  end)
end

return A
