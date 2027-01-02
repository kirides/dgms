-- For authors of mods (docs/modding.md): what there is in a game, by number and name, and pictures of all sprites that
-- stand about on maps, to pick the numbers for mod.games.<game>.npc_sprite(n) from.
--   luajit tools/modlists.lua ROM FOLDER
-- Writes <game>.txt and <game>-npc-1.png, -2.png, ... The pictures belong to the game: keep them for yourself, and out
-- of mods and of this repository.
package.path = "./?.lua;" .. package.path
local bit = require("bit")
local Lang = require("src.lang")
local path, folder = arg[1], arg[2] or "."
local f = assert(io.open(assert(path, "luajit tools/modlists.lua ROM FOLDER"), "rb"))
local content = require("src.games").load(f:read("*a"))
f:close()
local id = content.game.id

-- PNG without compression ---------------------------------------------------------------------------------------------
local crcs = {}
for n = 0, 255 do
  local c = n
  for _ = 1, 8 do
    c = bit.band(c, 1) == 1 and bit.bxor(0xEDB88320, bit.rshift(c, 1)) or bit.rshift(c, 1)
  end
  crcs[n] = c
end
local function be32(v)
  return string.char(
    bit.rshift(v, 24),
    bit.band(bit.rshift(v, 16), 255),
    bit.band(bit.rshift(v, 8), 255),
    bit.band(v, 255)
  )
end
local function part(name, data)
  local c, all = -1, name .. data
  for i = 1, #all do
    c = bit.bxor(crcs[bit.band(bit.bxor(c, all:byte(i)), 255)], bit.rshift(c, 8))
  end
  return be32(#data) .. all .. be32(bit.bnot(c))
end
local function png(w, h, rgba)
  local lines, out, a, b = {}, { "\120\1" }, 1, 0
  for y = 0, h - 1 do
    lines[y + 1] = "\0" .. rgba:sub(4 * w * y + 1, 4 * w * (y + 1))
  end
  local raw = table.concat(lines)
  for i = 1, #raw, 65535 do
    local s = raw:sub(i, i + 65534)
    local n, last = #s, i + 65535 > #raw and 1 or 0
    out[#out + 1] = string.char(last, n % 256, math.floor(n / 256), 255 - n % 256, 255 - math.floor(n / 256)) .. s
  end
  for i = 1, #raw do
    a = (a + raw:byte(i)) % 65521
    b = (b + a) % 65521
  end
  out[#out + 1] = string.char(math.floor(b / 256), b % 256, math.floor(a / 256), a % 256)
  local head = be32(w) .. be32(h) .. "\8\6\0\0\0"
  return "\137PNG\r\n\26\n" .. part("IHDR", head) .. part("IDAT", table.concat(out)) .. part("IEND", "")
end

-- Letters for the numbers, 3 x 5
local DIGITS = {
  [0] = { 7, 5, 5, 5, 7 },
  { 2, 6, 2, 2, 7 },
  { 7, 1, 7, 4, 7 },
  { 7, 1, 7, 1, 7 },
  { 5, 5, 7, 1, 1 },
  { 7, 4, 7, 1, 7 },
  { 7, 4, 7, 5, 7 },
  { 7, 1, 1, 2, 2 },
  { 7, 5, 7, 5, 7 },
  { 7, 5, 7, 1, 7 },
}

-- Sprites -------------------------------------------------------------------------------------------------------------
local Sprites = require("src.rom.fieldsprites")
local CELL, ACROSS, DOWN = 72, 14, 14
local page, cells = 0, {}
local function flush()
  if #cells == 0 then return end
  page = page + 1
  local W, H = CELL * ACROSS, CELL * math.ceil(#cells / ACROSS)
  local rows = {}
  for y = 0, H - 1 do
    local row = {}
    for x = 1, W do
      row[x] = "\56\64\80\255"
    end
    rows[y] = row
  end
  for i, c in ipairs(cells) do
    local left, top = (i - 1) % ACROSS * CELL, math.floor((i - 1) / ACROSS) * CELL
    for y = 0, math.min(c.h, CELL - 8) - 1 do
      for x = 0, math.min(c.w, CELL - 2) - 1 do
        local px = c.rgba:sub(4 * (y * c.w + x) + 1, 4 * (y * c.w + x) + 4)
        if px:byte(4) and px:byte(4) > 0 then rows[top + 8 + y][left + x + 1] = px end
      end
    end
    for k, digit in ipairs({ tostring(c.n):byte(1, -1) }) do
      for y, line in ipairs(DIGITS[digit - 48]) do
        for x = 0, 2 do
          if bit.band(line, bit.lshift(1, 2 - x)) ~= 0 then rows[top + y][left + 4 * k + x - 1] = "\255\255\255\255" end
        end
      end
    end
  end
  for y = 0, H - 1 do
    rows[y] = table.concat(rows[y])
  end
  local text = rows[0]
  text = text .. table.concat(rows, "", 1, H - 1)
  local out = assert(io.open(("%s/%s-npc-%d.png"):format(folder, id, page), "wb"))
  out:write(png(W, H, text))
  out:close()
  cells = {}
end
local count, none = 0, 0
for n = 0, 4095 do
  local ok, sp = pcall(content.fieldSprite, n)
  local frame = ok and sp and sp.anims and Sprites.at(sp, 7, 0)
  if frame then
    local fine, rgba = pcall(Sprites.box, sp, frame.frame)
    if fine and rgba then
      cells[#cells + 1], count, none = { n = n, w = sp.w, h = sp.h, rgba = rgba }, count + 1, 0
    end
  else
    none = none + 1
    if none > 300 then break end
  end
  if #cells == ACROSS * DOWN then flush() end
end
flush()

-- Lists ---------------------------------------------------------------------------------------------------------------
local out = assert(io.open(("%s/%s.txt"):format(folder, id), "wb"))
local function list(title, t, more)
  out:write("\n== ", title, "\n")
  local keys = {}
  for k in pairs(t or {}) do
    if type(k) == "number" then keys[#keys + 1] = k end
  end
  table.sort(keys)
  for _, k in ipairs(keys) do
    local name = t[k]
    if type(name) == "table" then name = title:find("^Groups") and "" or Lang.original(name, "name") end
    out:write(("%d\t%s%s\n"):format(k, tostring(name), more and more(t[k], k) or ""))
  end
end
out:write(content.game.title, ": numbers and names for mods\n")
list("Digimon", content.species, function(sp)
  local wild = sp.wild and sp.wild.level and ("\twild Lv %d"):format(sp.wild.level) or ""
  return wild .. (sp.walker and ("\tnpc_sprite %d"):format(sp.walker) or "") .. (sp.of and "\t(enemy only)" or "")
end)
list("Skills", content.skills)
list("Items and equipment", content.items, function(it) return "\t" .. tostring(it.category) end)
list("Traits", content.traits)
list("Elements", content.game.elements)
list("Species (race)", content.game.races)
list("Shops", content.shops, function(s) return "\t" .. tostring(s.type or "") end)
local places = {}
for n = 0, 2047 do
  local ok, info = pcall(content.maps.info, n)
  if ok and info and info.name then places[n] = info.name end
end
list("Places", places)
list("Groups of wild Digimon", content.groups, function(g)
  local names, seen = {}, {}
  for _, s in ipairs(g.pick or g.slots or {}) do
    local sp = content.species[s.species]
    if sp and not seen[s.species] then
      seen[s.species], names[#names + 1] = true, Lang.original(sp, "name")
    end
  end
  local area = type(g.area) == "number" and "\tarea " .. g.area or ""
  return area .. "\t" .. table.concat(names, ", ")
end)
out:close()
print(("%s: %d sprites on %d pictures, and %s.txt"):format(id, count, page, id))
