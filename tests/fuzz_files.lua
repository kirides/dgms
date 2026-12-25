-- Broken files for everything that reads files: packed ones, exported saves, saves of the originals, ROMs and their
-- parts. A reader may refuse a file with an error, that is caught where it is opened; it must not hang, fill the
-- memory or, where nobody catches it, raise an error.
--   luajit tests/fuzz_files.lua [seconds] [seed] [ROM ...]
-- With ROMs of the player it also breaks those and saves of these games; without them that is left out.
package.path = "./?.lua;" .. package.path
local SECONDS, SEED = tonumber(arg[1]) or 20, tonumber(arg[2]) or 1
local STEPS = 4e8 -- instructions of one reader until it counts as hanging
local MEMORY = 700 -- MB of Lua while one reads

-- LÖVE's part: unpacking hands back what is there, as what is in a packed file is broken here as well
love = love or { data = { decompress = function(_, _, s) return s end } }
require("src.lang")
local Archive, Saves, Sav = require("src.archive"), require("src.saves"), require("src.sav")
local Bytes, Lz, Nitro = require("src.rom.bytes"), require("src.rom.lz"), require("src.rom.nitro")
local floor, char = math.floor, string.char

local state = SEED * 7919 % 2147483646 + 1
local function dice(a, b)
  state = (state * 16807) % 2147483647
  return a + state % (b - a + 1)
end
local function one(list) return list[dice(1, #list)] end
local function junk(n)
  local out = {}
  for i = 1, n do
    out[i] = char(dice(0, 255))
  end
  return table.concat(out)
end

local SPECIAL = { 0, 1, 127, 128, 254, 255 }
-- One to a few changes: other bytes, a piece that is missing, doubled or cut off. from, to: only there
local function broken(s, from, to)
  from, to = from or 1, to or #s
  for _ = 1, dice(1, 4) do
    local at, kind, n = dice(from, math.max(from, to)), dice(1, 10), dice(1, 8)
    if kind <= 4 then
      s = s:sub(1, at - 1) .. char(one(SPECIAL)):rep(n) .. s:sub(at + n)
    elseif kind <= 7 then
      s = s:sub(1, at - 1) .. junk(n) .. s:sub(at + n)
    elseif kind == 8 then
      s = s:sub(1, at - 1) .. s:sub(at + n)
    elseif kind == 9 then
      s = s:sub(1, at) .. s:sub(math.max(1, at - n * 4), at) .. s:sub(at + 1)
    else
      s = s:sub(1, at)
    end
  end
  return s
end

local faults, counts = {}, {}
local function fault(name, what, seed)
  local key = name .. ": " .. what:gsub("%d+ MB", "MB")
  if not faults[key] then
    faults[key] = true
    faults[#faults + 1] = ("%s  (state %d)"):format(key, seed)
    print("FAULT " .. faults[#faults])
  end
end

local HANGS, FULL = {}, {}
-- clean: every error is a fault, as nobody catches it
local function try(name, clean, f, ...)
  local before = state
  counts[name] = (counts[name] or 0) + 1
  local steps = 0
  debug.sethook(function()
    steps = steps + 1e6
    if steps > STEPS then error(HANGS) end
    if collectgarbage("count") > MEMORY * 1024 then error(FULL) end
  end, "", 1e6)
  local args = { ... }
  local ok, why = xpcall(
    function() return f(unpack(args)) end,
    function(e) return (e == HANGS or e == FULL) and { e, debug.traceback() } or e end
  )
  debug.sethook()
  if ok then return end
  if type(why) == "table" then
    collectgarbage()
    local where = why[2]:match("(src/[^\n]*)") or "?"
    fault(name, (why[1] == HANGS and "hangs in " or "fills the memory in ") .. where, before)
  elseif clean then
    fault(name, tostring(why), before)
  end
end
jit.off(true, true) -- else a loop that was translated does not count its steps

-- What is broken --------------------------------------------------------------

local targets = {}
local function target(weight, name, act)
  for _ = 1, weight do
    targets[#targets + 1] = { name, act }
  end
end

local function source(name)
  local f = assert(io.open("tests/" .. name))
  local s = f:read("*a")
  f:close()
  return s
end
local packed = {}
for hex in source("test_archive.lua"):gmatch("local LZMA2? = bytes(%b())") do
  packed[#packed + 1] = hex:gsub("[^%x]", ""):gsub("..", function(h) return char(tonumber(h, 16)) end)
end
packed[#packed + 1] = Archive.zip({ { "a.nds", ("rom"):rep(50) }, { "b.sav", "x" }, { "c.dwsave", "y" } })
local function tar(name, data)
  local head = name .. ("\0"):rep(124 - #name) .. ("%011o\0"):format(#data) .. ("\0"):rep(20) .. "0"
  head = head .. ("\0"):rep(257 - #head) .. "ustar"
  return head .. ("\0"):rep(512 - #head) .. data .. ("\0"):rep(512 - #data % 512)
end
packed[#packed + 1] = tar("a.nds", ("rom"):rep(99)) .. tar("b.sav", "x") .. ("\0"):rep(1024)
packed[#packed + 1] = "\31\139\8\0" .. junk(60)
local crc = Archive.crc
target(6, "archive", function()
  Archive.crc = dice(1, 2) == 1 and crc or function() end -- without the checksum more gets through
  local s = broken(one(packed))
  if not Archive.kind(s) then
    Archive.crc = crc
    return
  end
  try("archive", false, function()
    for _, f in ipairs(Archive.files(s)) do
      f.read()
    end
  end)
  try("archive of a save", true, Saves.unpack, s)
  Archive.crc = crc
end)

local function text(v)
  if type(v) ~= "table" then return type(v) == "string" and ("%q"):format(v) or tostring(v) end
  local out = {}
  for k, x in pairs(v) do
    out[#out + 1] = "[" .. text(k) .. "] = " .. text(x)
  end
  return "{" .. table.concat(out, ",\n") .. "}"
end
local export = "-- dwds-engine save: dwds\nreturn "
  .. text({ name = 'J\\"\n\1ö', party = { { id = 5, level = 3, hp = 2.5 } }, flags = { [7] = true }, x = { { {} } } })
target(4, "export", function()
  local s = broken(export, 28)
  if Saves.isExport(s) then try("export", true, Saves.parse, s) end
end)
try("export", true, Saves.parse, "-- dwds-engine save: dwds\nreturn " .. ("{[1]="):rep(1e5))

target(3, "sav", function()
  local s = dice(1, 2) == 1 and junk(dice(0, 300)) or ("\0"):rep(0x10000)
  try("sav", true, Sav.find, broken(s .. " "))
end)

local tiny = "\16\40\0\0\12ABCD\240\3\240\3"
target(
  3,
  "lz",
  function() try("lz", false, Lz.decomp, broken(one({ tiny, "\48\6\0\0\129A\1BC", "\16\255\255\255" .. junk(40) }))) end
)

target(2, "sprites", function()
  local r = broken("RGCN\255\254\1\1" .. junk(200))
  for name, f in pairs(Nitro) do
    if type(f) == "function" then try("nitro." .. name, false, f, r, r, r) end
  end
end)

target(1, "settings", function()
  -- as src/settings.lua, src/library.lua and src/core/input.lua read their files
  local file = one({ "settings", "bindings", "library/dwds/manifest" })
  local s =
    broken('return { theme = "classic", parts = { rom = 1 }, primary = { "key:z" }, mods = { a = true }, up = 5 }')
  love.filesystem = {
    getInfo = function(f) return f == file .. ".lua" and { type = "file" } or nil end,
    load = function() return loadstring(s) end,
    read = function() return s end,
    write = function() return true end,
  }
  love.keyboard = { getKeyFromScancode = function(k) return k end }
  love.window = love.window or { getFullscreen = function() return false end, setFullscreen = function() end }
  local Settings, Input, Library = require("src.settings"), require("src.core.input"), require("src.library")
  try("settings", true, Settings.load)
  try("bindings", true, function()
    Input.load()
    Input.hint("primary")
    Input.keypressed("z")
    Input.keyreleased("z")
  end)
  Input.reset()
  try("manifest", true, Library.state, require("data.games.dwds.game"))
  love.filesystem = nil
end)

-- ROMs and saves of these games -------------------------------------------------

-- Lost Evolution's pictures in other languages are packed with gzip, which there is none for here; they are our own
local Lang = require("src.lang")
local file = Lang.file
function Lang.file(name)
  if not name:match("%.pictures$") then return file(name) end
end

for i = 3, #arg do
  local f = assert(io.open(arg[i], "rb"))
  local rom = f:read("*a")
  f:close()
  local content = require("src.games").load(rom)
  local St, id = require("src.state"), content.game.id
  local places = {}
  for n = 0, content.maps.count - 1 do
    if content.maps.info(n) then places[#places + 1] = n end
  end
  print(id, #places .. " places")
  local function look(c) -- something of everything
    for _ = 1, 6 do
      local n = one(places)
      if c.maps.info(n) then c.maps.load(n) end
      local k = dice(1, 400)
      if c.species[k] and c.sprite then c.sprite(k) end
      if c.menuSprite then c.menuSprite(dice(0, 60)) end
    end
  end
  target(1, "rom " .. id, function()
    local h = Bytes.new(rom)
    local arm9, fnt, fat = h:u32(0x20), h:u32(0x40), h:u32(0x48)
    local from, to = unpack(
      one({ { 0x20, 0x90 }, { arm9, arm9 + 0x150000 }, { fnt, fnt + 0x4000 }, { fat, fat + 0x4000 }, { arm9, #rom } })
    )
    local at = dice(from, to)
    local s
    if dice(1, 6) == 1 then
      s = rom:sub(1, at)
    else
      local n = dice(1, 4) == 1 and dice(1, 2000) or 4
      s = rom:sub(1, at) .. (dice(1, 2) == 1 and junk(n) or char(one(SPECIAL)):rep(n)) .. rom:sub(at + n + 1)
    end
    try("rom " .. id, false, function()
      local c = require("src.games").load(s)
      for _ = 1, 8 do -- one that fails must not keep the others from being tried
        pcall(look, c)
      end
    end)
    collectgarbage()
  end)
  if content.game.save then
    local s = St.new(content)
    s.map, s.pos = 1, { 100, 100 }
    for map = 0, content.maps.count - 1 do
      s.map = map
      if content.maps.info(map) then try("write .sav " .. id .. " on map " .. map, true, Sav.write, s, content) end
    end
    s.map = content.game.maps.start.map
    local ok, bytes = pcall(Sav.write, s, content)
    if ok then
      local at = content.game.save
      target(8, "sav " .. id, function()
        local b = broken(bytes, 17, at.size)
        try("sav " .. id, true, Sav.find, b)
        b = b:sub(1, 0x10000) .. ("\255"):rep(0x10000 - #b)
        for _, from in ipairs(at.copies) do -- with the right checksum, as a broken cheat tool would write it
          local own = b:sub(from + 17, from + at.size)
          if #own == at.size - 16 then
            b = b:sub(1, from) .. Sav.md5(("\0"):rep(16) .. own) .. own .. b:sub(from + at.size + 1)
          end
        end
        try("sav " .. id, true, Sav.slots, b, id)
        try("sav " .. id, false, function() St.text(Sav.read(b, 1, content)) end)
      end)
    end
  end
end

local start = os.clock()
while os.clock() - start < SECONDS do
  local t = one(targets)
  t[2]()
end
local names, all = {}, 0
for name, n in pairs(counts) do
  if not name:find("on map") then names[#names + 1] = ("%s %d"):format(name, n) end
  all = all + n
end
table.sort(names)
print(table.concat(names, ", "))
print(("%d files, %d faults"):format(all, #faults))
os.exit(#faults == 0 and 0 or 1)
