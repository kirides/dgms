-- Writes the sprites and pictures of a game as PNG files, read from its ROM the way the engine reads them.
--   luajit tools/sprites.lua ROM FOLDER [KIND[=NUMBERS] ...]
--   luajit tools/sprites.lua game.nds out battle=12-20,45 portraits
-- Without a kind it writes all of them. Kinds, each a folder in FOLDER/<game>:
--   battle     battle sprites, by species; all pictures of their movements
--   portraits  faces of the species
--   field      walking sprites, people and things on maps
--   menu       sprites of menus and battles: buttons, signs, icons, cards
--   items      icons of items
--   behind     pictures behind battles, and what stands in front of the enemies
--   screens    whole pictures of a screen
--   places     the places, one picture for each layer; by the number of the picture, not of the place
-- Sprites with several pictures are one sheet: boxes of the same size from left to right, then down. index.tsv in each
-- folder tells their size, how many are beside each other, the animations (picture*ticks, a tick is 1/60 s, "m" is
-- mirrored) and the names.
-- The pictures belong to the game: keep them for yourself, out of this repository, of packs and of mods.
package.path = "./?.lua;" .. package.path
local Lang = require("src.lang")
local Maps = require("src.rom.maps")
local Sprites = require("src.rom.fieldsprites")
local nds = require("src.rom.nds")
local png = require("tools.png")
local ACROSS = 16 -- pictures beside each other
local KINDS = { "battle", "portraits", "field", "menu", "items", "behind", "screens", "places" }

local USAGE = "luajit tools/sprites.lua ROM FOLDER [KIND[=NUMBERS] ...], kinds: " .. table.concat(KINDS, ", ")
local path, folder = arg[1], arg[2]
if not (path and folder) then error(USAGE, 0) end

-- "12-20,45" -> which numbers are wanted; nil: all
local function numbers(text)
  if not text then return nil end
  local out = {}
  for s in text:gmatch("[^,]+") do
    local from, to = s:match("^(%d+)%-?(%d*)$")
    if not from then error("not a number or a range: " .. s, 0) end
    for n = tonumber(from), tonumber(to) or tonumber(from) do
      out[n] = true
    end
  end
  return out
end

local wanted, known = {}, {}
for _, kind in ipairs(KINDS) do
  known[kind] = true
  if not arg[3] then wanted[kind] = {} end
end
for i = 3, #arg do
  local kind, list = arg[i]:match("^(%a+)=(.+)$")
  kind = kind or arg[i]
  if not known[kind] then error("unknown kind: " .. kind .. "\n" .. USAGE, 0) end
  wanted[kind] = { only = numbers(list) }
end

-- Lost Evolution and Super Xros Wars hand who walks about only to the maps: say(state).person(n) -> { sprite, name }
local LeMaps, say = require("src.rom.lemaps"), nil
local new = LeMaps.new
function LeMaps.new(cfg)
  say = cfg.say
  return new(cfg)
end

local file = assert(io.open(path, "rb"))
local rom = require("src.rom.romfile").file(file)
local content = require("src.games").load(rom)
local id = content.game.id

-- English names for the games that are only there in Japanese
do
  local words = {}
  for _, name in ipairs({ "lostevo-texts", "lostevo-words", "xrosblue-xrosred-texts" }) do
    local f = name:find(id, 1, true) and io.open("lang/en/" .. name .. ".txt", "rb")
    if f then
      Lang.parse(f:read("*a"), words)
      f:close()
    end
  end
  Lang.set({}, {}, words)
end

-- Where the files go -----------------------------------------------------------------------------------------------------
local windows = package.config:sub(1, 1) == "\\"
local function mkdir(dir)
  if windows then
    dir = dir:gsub("/", "\\")
    os.execute(('if not exist "%s" mkdir "%s"'):format(dir, dir))
  else
    os.execute(("mkdir -p '%s'"):format(dir:gsub("'", "'\\''")))
  end
end

local function write(name, bytes)
  local out = assert(io.open(name, "wb"))
  out:write(bytes)
  out:close()
end

local function clean(name) return (tostring(name or ""):gsub("[%c]+", " ")) end

-- A name as a part of the name of a file; nothing where it has no Latin letters
local function slug(name)
  name = clean(name):lower():gsub("[^%w]+", "-"):gsub("^%-+", ""):gsub("%-+$", "")
  return name ~= "" and "-" .. name or ""
end

-- One kind. each(put, only, try): put(number, name, picture, more) writes a file and its line, picture = { w, h, rgba,
-- count, across, notes }; try(number, call) goes on after an error
local function export(kind, each)
  if not wanted[kind] then return end
  local dir, lines, count, failed = folder .. "/" .. id .. "/" .. kind, {}, 0, 0
  mkdir(dir)
  local function put(number, name, p, more)
    local file_ = ("%04d%s%s.png"):format(number, slug(name), more or "")
    write(dir .. "/" .. file_, png(p.w * (p.across or 1), p.h * math.ceil((p.count or 1) / (p.across or 1)), p.rgba))
    local line = { file_, number, clean(name), p.w, p.h, p.count or 1, p.across or 1, p.notes or "" }
    lines[#lines + 1] = table.concat(line, "\t")
    count = count + 1
  end
  local function try(number, call)
    local ok, why = pcall(call)
    if ok then return end
    failed = failed + 1
    print(("%s %s: %s"):format(kind, number, tostring(why)))
  end
  each(put, wanted[kind].only, try)
  write(dir .. "/index.tsv", "file\tnumber\tname\tw\th\tpictures\tacross\tnotes\n" .. table.concat(lines, "\n") .. "\n")
  print(("%-10s %d files%s"):format(kind, count, failed > 0 and ", " .. failed .. " failed" or ""))
end

-- Pictures of the same size in rows of ACROSS: list of rgba -> rgba, how many are beside each other
local function grid(w, h, list)
  local across, out = math.min(ACROSS, #list), {}
  local clear = ("\0"):rep(4 * w)
  for top = 0, #list - 1, across do
    for y = 0, h - 1 do
      for k = 1, across do
        local rgba = list[top + k]
        out[#out + 1] = rgba and rgba:sub(4 * w * y + 1, 4 * w * (y + 1)) or clear
      end
    end
  end
  return table.concat(out), across
end

-- A sprite in the form of src/rom/fieldsprites.lua
local function sheet(sp)
  local list, notes, keys = {}, {}, {}
  for n = 0, sp.count - 1 do
    list[n + 1] = Sprites.box(sp, n)
  end
  for k in pairs(sp.anims or {}) do
    keys[#keys + 1] = k
  end
  table.sort(keys)
  for _, k in ipairs(keys) do
    local steps = {}
    for i, f in ipairs(sp.anims[k]) do
      steps[i] = ("%d*%d%s"):format(f.frame, f.ticks, f.flip and "m" or "")
    end
    notes[#notes + 1] = k .. ": " .. table.concat(steps, " ")
  end
  local rgba, across = grid(sp.w, sp.h, list)
  return { w = sp.w, h = sp.h, rgba = rgba, count = sp.count, across = across, notes = table.concat(notes, "; ") }
end

-- The pictures of a battle sprite in one box, so that the figure stands still
local function fighter(sp)
  local pictures, notes, at = { sp }, {}, { [0] = 1 } -- at: where a picture of the sprite stands in the sheet
  for _, pose in ipairs({ "stand", "attack", "hurt" }) do
    local steps = {}
    for _, f in ipairs(sp.poses and sp.poses[pose] or {}) do
      local p = sp.picture(f[1])
      if p and not at[f[1]] then
        pictures[#pictures + 1] = p
        at[f[1]] = #pictures
      end
      if p then steps[#steps + 1] = ("%d*%d"):format(at[f[1]] - 1, f[2]) end
    end
    if #steps > 0 then notes[#notes + 1] = pose .. ": " .. table.concat(steps, " ") end
  end
  local x0, y0, x1, y1 = math.huge, math.huge, -math.huge, -math.huge
  for _, p in ipairs(pictures) do
    x0, y0 = math.min(x0, p.x), math.min(y0, p.y)
    x1, y1 = math.max(x1, p.x + p.w), math.max(y1, p.y + p.h)
  end
  local w, h, list = x1 - x0, y1 - y0, {}
  local clear = ("\0"):rep(4 * w)
  for k, p in ipairs(pictures) do
    local rows, rgba = {}, p.rgba
    local left, right = ("\0"):rep(4 * (p.x - x0)), ("\0"):rep(4 * (x1 - p.x - p.w))
    for y = 0, h - 1 do
      local v = y + y0 - p.y
      local seen = v >= 0 and v < p.h
      rows[y + 1] = seen and left .. rgba:sub(4 * p.w * v + 1, 4 * p.w * (v + 1)) .. right or clear
    end
    list[k] = table.concat(rows)
  end
  local rgba, across = grid(w, h, list)
  notes[#notes + 1] = ("its place on the ground: %d,%d"):format(-x0, -y0)
  return { w = w, h = h, rgba = rgba, count = #list, across = across, notes = table.concat(notes, "; ") }
end

-- call(n) for the numbers that are wanted. Few tables say how long they are, and behind them stands something else: more
-- than `gap` numbers in a row that give nothing are the end.
local function all(call, last, gap, only, visit)
  local none = 0
  for n = 0, last do
    if not only or only[n] then
      local ok, sp = pcall(call, n)
      none = ok and sp and 0 or none + 1
      if none > gap and not only then return end
      if none == 0 then visit(n, sp) end
    end
  end
end

-- The kinds --------------------------------------------------------------------------------------------------------------
local species = {}
for n in pairs(content.species) do
  if type(n) == "number" then species[#species + 1] = n end
end
table.sort(species)
local function nameOf(n) return content.species[n].name end

export("battle", function(put, only, try)
  for _, n in ipairs(species) do
    local sp = (not only or only[n]) and content.sprite(n)
    if sp then try(n, function() put(n, nameOf(n), fighter(sp)) end) end
  end
end)

export("portraits", function(put, only, try)
  for _, n in ipairs(species) do
    local face = (not only or only[n]) and content.species[n].face
    if face then
      try(n, function()
        local sp = content.menuSprite(face)
        if not sp then return end
        local p = sheet(sp)
        p.notes = "menu sprite " .. face .. "; " .. p.notes
        put(n, nameOf(n), p)
      end)
    end
  end
end)

export("field", function(put, only, try)
  local of = {}
  for _, n in ipairs(species) do
    local walker = content.species[n].walker
    if walker and not of[walker] then of[walker] = nameOf(n) end
  end
  if say then -- the walking sprites stand among those of the menus there
    local people, state = say({ name = "", party = {}, flags = {} }), {}
    for n = 0, content.game.arm9.characterCount - 1 do
      local ok, p = pcall(people.person, n)
      if ok and p and p.sprite >= 0 then of[p.sprite] = of[p.sprite] or p.name or "" end
    end
    for n in pairs(of) do
      if not only or only[n] then state[n] = true end
    end
    only = state
  end
  all(content.fieldSprite, 4095, 100, only, function(n, sp)
    try(n, function() put(n, of[n], sheet(sp)) end)
  end)
end)

export("menu", function(put, only, try)
  local count = content.menuSprites -- only the archives of Lost Evolution and Super Xros Wars have a number of files
  all(content.menuSprite, (count or 4096) - 1, count or 0, only, function(n, sp)
    try(n, function() put(n, nil, sheet(sp)) end)
    if sp.pieces then collectgarbage() end -- up to 30 MB
  end)
end)

-- The games have a picture for each sort of item only: the first item that has it gives the number
export("items", function(put, only, try)
  local seen = {}
  for n = 0, 4095 do
    local p = (not only or only[n]) and content.itemIcon and content.items[n] and content.itemIcon(n)
    if p and not seen[p] then
      seen[p] = true
      try(n, function() put(n, content.items[n].category, { w = p.w, h = p.h, rgba = p.rgba }) end)
    end
  end
end)

export("behind", function(put, only, try)
  all(content.battlefield, 255, 10, only, function(n, p)
    try(n, function()
      put(n, nil, { w = p.w, h = p.h, rgba = p.rgba })
      if p.front then put(n, nil, { w = p.front.w, h = p.front.h, rgba = p.front.rgba }, "-front") end
    end)
  end)
end)

export("screens", function(put, only, try)
  if content.maps.sheet then -- Lost Evolution, Super Xros Wars: a table in the program
    return all(content.maps.sheet, 999, 10, only, function(n, pic)
      try(n, function()
        for i = 16, pic.palette[16] and 0 or 255 do -- as in src/rom/lostevo.lua
          pic.palette[i] = pic.palette[i % 16]
        end
        put(n, nil, { w = pic.w, h = pic.h, rgba = Maps.rgba(pic) })
      end)
    end)
  end
  local files, names = nds.files(rom), {} -- the others: files with names, numbered here in their order
  local _ = files["dat/bg/"] -- reads the folder
  for name in pairs(files) do
    local screen = name:match("^dat/[Bb][Gg]/(.+)%.[Nn][Ss][Cc][Rr]$")
    if screen then names[#names + 1] = screen end
  end
  table.sort(names)
  for n, name in ipairs(names) do
    if not only or only[n] then
      try(name, function()
        local p = content.battleParts.panel(name)
        if p then put(n, name, { w = p.w, h = p.h, rgba = p.rgba }) end
      end)
    end
  end
end)

export("places", function(put, only, try)
  local of, list = {}, {}
  for n = 0, content.maps.count - 1 do
    local ok, info = pcall(content.maps.info, n)
    local picture = ok and info and info.picture
    if picture and not of[picture] then
      of[picture], list[#list + 1] = { n, info.name }, picture
    end
  end
  table.sort(list)
  for _, picture in ipairs(list) do
    if not only or only[picture] then
      try(picture, function()
        for k, layer in ipairs(content.maps.load(of[picture][1]).layers) do
          local p = { w = layer.w, h = layer.h, rgba = Maps.rgba(layer), notes = "place " .. of[picture][1] }
          put(picture, of[picture][2], p, "-" .. (layer.name or k))
        end
      end)
    end
  end
end)
file:close()
