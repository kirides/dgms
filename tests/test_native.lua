-- What the engine of the PS Vita does in C++ (src/native.lua) against the Lua code, on made up pictures and broken files:
--   luajit tests/test_native.lua [library]
-- Without a library it builds one, with g++ or clang++ and the headers of LuaJIT; LZ4 comes from the system.
-- Where that is not there, only the Lua code runs.
package.path = "./?.lua;" .. package.path
local ffi = require("ffi")
local path = arg[1]
if not path then
  path = os.tmpname()
  local built = os.execute("sh tests/native.sh " .. path .. " 2>" .. path .. ".log")
  if built ~= 0 and built ~= true then
    print("skipped, no library: see " .. path .. ".log")
    return
  end
end
local open = assert(package.loadlib(path, "luaopen_dgms_pictures"))
package.preload["dgms.pictures"] = open
local engine = require("dgms.pictures")
local Native = require("src.native")
assert(Native.there, "the version of src/native.lua is not that of pictures.cpp")

local char, floor = string.char, math.floor
local state = 4711
local function dice(a, b)
  state = (state * 16807) % 2147483647
  return a + state % (b - a + 1)
end
-- few: many bytes are alike, as in pictures
local function junk(n, few)
  local out = {}
  for i = 1, n do
    out[i] = char(few and dice(1, 3) > 1 and 0 or dice(0, 255))
  end
  return table.concat(out)
end
local function u16(...)
  local out = {}
  for i, v in ipairs({ ... }) do
    out[i] = char(v % 256, floor(v / 256) % 256)
  end
  return table.concat(out)
end
local function u32(v) return u16(v % 65536, floor(v / 65536)) end

local function same(a, b, where)
  if type(a) ~= type(b) then error(where .. ": " .. type(a) .. " and " .. type(b)) end
  if type(a) ~= "table" then
    assert(a == b or a ~= a and b ~= b, where)
    return
  end
  for k, v in pairs(a) do
    same(v, b[k], where .. "." .. tostring(k))
  end
  for k in pairs(b) do
    assert(a[k] ~= nil, where .. "." .. tostring(k) .. " is new")
  end
end

local counts, time = { fine = 0, refused = 0 }, { lua = 0, cpp = 0 }
-- f with and without C++: the same results, or both refuse
local function both(name, f)
  local function go(there, key)
    Native.there = there
    local start = os.clock()
    local r = { pcall(f) }
    time[key] = time[key] + os.clock() - start
    return r
  end
  local a, b = go(false, "lua"), go(true, "cpp")
  assert(a[1] == b[1], name .. ": only one refuses: " .. tostring(a[1] and b[2] or a[2]))
  if not a[1] then
    counts.refused = counts.refused + 1
    return
  end
  counts.fine = counts.fine + 1
  same(a, b, name)
  return a[2]
end

-- Packed files, whole and broken -------------------------------------------------
local Lz, Okumura = require("src.rom.lz"), require("src.rom.okumura")
for i = 1, 400 do
  local n = dice(0, 3000)
  local body = junk(dice(0, 4000), i % 2 == 0)
  for _, kind in ipairs({ 0x10, 0x30 }) do
    both("lz", function() return Lz.decomp(u32(kind + 256 * n) .. body) end)
  end
  both("longer", function() return Lz.longer(u32(0x11 + 256 * n) .. body) end)
  both("expand", function() return Okumura.expand(u32(#body) .. body, n) end)
end
assert(Native.knows("backwards") and not Native.knows("nothing"))
for i = 1, 400 do
  local n, before = dice(1, 4000), dice(0, 300)
  local size = n + 8 + dice(0, 3)
  local s = junk(before, true) .. junk(n, i % 2 == 0) .. junk(size - n - 8)
  local more = i % 5 == 0 and dice(0, 9) or dice(n, 4 * n) -- how much longer it gets
  local from = i % 7 == 0 and dice(0, 255) or size - n
  s = s .. char(size % 256, floor(size / 256), i % 50 == 0 and 9 or 0, from) .. u32(more)
  local keep = i % 3 == 0 and dice(1, 9000) or nil
  both("backwards", function() return Okumura.backwards(s, keep) end)
end
both("short", function() return Lz.decomp("\16\1") end)
both("other", function() return Lz.decomp("abc") end)

-- Maps -----------------------------------------------------------------------------
local Maps, LeMaps, Nitro = require("src.rom.maps"), require("src.rom.lemaps"), require("src.rom.nitro")
local function entries(n)
  local out = {}
  for i = 1, n do
    out[i] = u16(dice(0, 65535))
  end
  return table.concat(out)
end
local function part(magic, body) return magic .. u32(#body + 8) .. body end
local function file(...) return ("\0"):rep(12) .. u16(16, select("#", ...)) .. table.concat({ ... }) end
local function tiles(four, n) -- NCGR
  return file(
    part("RAHC", ("\0"):rep(4) .. u32(four and 3 or 4) .. ("\0"):rep(8) .. u32(n) .. u32(24) .. junk(n, true))
  )
end
local function colours(n) return file(part("TTLP", ("\0"):rep(12) .. u32(16) .. entries(n))) end
local function screen(w, h) return file(part("NRCS", u16(8 * w, 8 * h) .. ("\0"):rep(8) .. entries(w * h))) end

for i = 1, 30 do
  local w, h = dice(1, 70), dice(1, 40)
  local moving = { [dice(0, 255)] = true, [dice(0, 300)] = true }
  local c, p, s = junk(4 + dice(0, 1024) * 32, true), junk(4 + 512), u16(8 * w, 8 * h) .. entries(w * h)
  Maps.memory = i % 2 == 0
  local pic = both("map", function() return Maps.picture(c, p, s, moving) end)
  both("rgba", function() return Maps.rgba(pic) end)
  local cells, sheet, pal = screen(w, h), tiles(i % 3 > 0, dice(0, 1024) * 32), Nitro.palette(colours(256))
  local a = both("layer", function() return LeMaps.layer(cells, sheet, pal, moving) end)
  local b = LeMaps.layer(screen(w, h), sheet, pal, moving)
  both("open", function() return LeMaps.open({ a, b }) end)
  both("open", function() return LeMaps.open({ a }) end)
end

-- Pictures of menus and battles ------------------------------------------------------
for i = 1, 40 do
  local four, w, h = i % 3 > 0, dice(1, 64), dice(1, 32)
  local n = dice(1, 1024) * 32
  local cg, pl, sc = tiles(four, n), colours(i % 4 == 0 and 16 or 256), screen(w, h)
  local other = require("src.rom.bytes").new(junk(900, true))
  both("screen", function()
    return Nitro.screen(cg, pl, sc, w, h, { cell = function(x, y) return y * w + x end, swap = { [3] = 9, [7] = 3 } })
  end)
  both("tiles of others", function()
    return Nitro.screen(cg, pl, sc, w, h, {
      cell = function(x, y) return (y * w + x * 7) % (w * h) end,
      tile = function(t, D)
        if t % 5 == 0 then return nil end
        if t % 5 == 1 then return other, t % 30 end
        return D, t + (t % 5 == 2 and 700 or 0)
      end,
    })
  end)
end

local Field, pieces = require("src.rom.fieldsprites"), 0
-- Sprites ------------------------------------------------------------------------------
local function cells(count, mapping) -- NCER
  local heads, objects = {}, {}
  for i = 1, count do
    local n = dice(0, 6)
    heads[i] = u16(n, 0) .. u32(6 * #objects)
    for _ = 1, n do
      objects[#objects + 1] = u16(
        dice(0, 3) * 16384 + dice(0, 255),
        dice(0, 3) * 16384 + dice(0, 3) * 4096 + (dice(-60, 60) % 512),
        dice(0, 65535)
      )
    end
  end
  return file(
    part("KBEC", u16(count, 0) .. u32(16) .. u32(mapping) .. u32(0) .. table.concat(heads) .. table.concat(objects))
  )
end
local function moves(count) -- NANR: one animation for each cell
  local seqs, frames, data = {}, {}, {}
  for i = 1, count do
    seqs[i] = u16(1, 0, 0, 0) .. u32(0) .. u32(8 * (i - 1))
    frames[i] = u32(4 * (i - 1)) .. u16(dice(1, 20), 0)
    data[i] = u16(i - 1, 0)
  end
  local a, b, c = 16, 16 + 16 * count, 16 + 24 * count
  return file(
    part(
      "KNBA",
      u16(count, 0) .. u32(a) .. u32(b) .. u32(c) .. table.concat(seqs) .. table.concat(frames) .. table.concat(data)
    )
  )
end
for i = 1, 150 do
  local four, count = i % 3 > 0, dice(1, 8)
  local cg, pl = tiles(four, dice(0, 1024) * 32), colours(i % 4 == 0 and 40 or i % 4 == 1 and 800 or 256)
  local ce, an = cells(count, dice(0, 3)), moves(count)
  local n, first = dice(0, count), 128 * dice(0, 3)
  both("sprite", function() return Nitro.sprite(cg, pl, ce, n, first) end)
  local whole = both("animated", function() return Nitro.animated(cg, pl, ce, an) end)
  if whole and whole.w * whole.h > 1 then -- as large ones are kept: in pieces, together the same
    local most = Nitro.LARGE
    Nitro.LARGE = 0
    local large = both("large", function() return Nitro.animated(cg, pl, ce, an) end)
    Nitro.LARGE = most
    assert(large.pieces and not large.rgba and Field.sheet(large) == Field.sheet(whole), "large")
    same(large.anims, whole.anims, "large")
    pieces = pieces + 1
  end
end
assert(pieces > 100)
for _ = 1, 60 do
  local size, count = dice(0, 11), dice(1, 9)
  local a = u16(size, 0xFFFF, 0, 0, 0) .. entries(7 * 5) .. u16(0xFFFE):rep(7)
  local c = u32(count) .. u32(dice(1, 64) * (dice(1, 5) == 1 and 8 or 32)) .. junk(dice(0, 9000), true)
  local p = junk(32)
  both("walker", function() return Field.decode(a, c, p) end)
end

-- Water, BC1, columns --------------------------------------------------------------------
package.loaded["src.settings"] = { reflections = true }
package.loaded["src.gfx"] = {}
local Water = require("src.ui.water")
for i = 1, 20 do
  local layers, pal = {}, {}
  for k = 0, 255 do
    pal[k] = char(dice(0, 3), 0, dice(0, 1), 255)
  end
  local w, h = dice(8, 200), dice(8, 200)
  for k = 1, dice(1, 3) do
    local lw, lh = k == 1 and w or dice(8, 220), k == 1 and h or dice(8, 220)
    layers[k] = { w = lw, h = lh, index = junk(lw * lh, true), palette = pal, blend = k == 2 and { 1, 1 } or nil }
  end
  local rule = {
    colours = { "010000", "020001" },
    light = i % 2 == 0 and { "030000" } or nil,
    moving = i % 3 == 0,
    empty = i % 4 == 0,
  }
  Water.memory = i % 5 > 0
  both("water", function() return Water.mask(layers, w, h, rule, { [4] = true, [90] = true }) end)
end
local Bc1 = require("src.bc1")
local function blocks(rgba, w, h)
  local job = Bc1.new(rgba, w, h)
  repeat
  until job:row()
  return job:data()
end
for i = 1, 30 do
  local w, h, px = dice(1, 90), dice(1, 70), {}
  for y = 0, h - 1 do
    for x = 0, w - 1 do
      px[#px + 1] = i % 2 == 0 and junk(4)
        or char(floor(20 + x * i / 16) % 256, floor(60 + (x + y) / 3), floor(110 + y / i), 255)
    end
  end
  px = table.concat(px)
  both("bc1", function() return blocks(px, w, h) end)
  local top, columns = Native.engine.run("columns", px, w, h)
  for x = 0, w - 1 do
    local first, last
    for y = 0, h - 1 do
      if px:byte(4 * (y * w + x) + 4) > 0 then
        first, last = first or y, y
      end
    end
    same({ first, last }, columns[x] or {}, "column")
    assert(not first or top <= first)
  end
end
local all, short, slow = ffi.new("uint8_t[?]", 1024), ffi.new("uint16_t[256]"), nil
for i = 0, 1023 do
  all[i] = i % 4 == 3 and (i % 8 == 3 and 255 or 0) or floor(i / 4)
end
Native.engine.run("shorten", all, short, 256)
for i = 0, 255 do
  slow = floor(i / 255 * 31 + 0.5)
  assert(short[i] == slow * 2048 + slow * 64 + slow * 2 + (i % 2 == 0 and 1 or 0), "rgb5a1")
end

-- What is kept on the disk ------------------------------------------------------------------
love = { timer = { getTime = os.clock }, filesystem = {}, data = {} }
local Disk = require("src.diskcache")
local values = { 0, 1, -1, 0.1, -0.5, 1 / 3, 1e300, 2 ^ 53, 123456789012, 1e9, true, false, "", "a}s3:\0b", junk(5000) }
values[#values + 1] = {
  w = 5,
  h = -7,
  [0] = "x",
  list = { { 1, 2 }, {}, { a = { b = { "c" } } } },
  moves = false,
  rgba = junk(70000, true),
}
for i, v in ipairs(values) do
  local packed = engine.run("bake", v)
  same(v, engine.run("unbake", packed), "value " .. i)
  assert(packed:sub(1, 4) == u32(#Disk.pack(v)), "the length of the Lua version")
  assert(not pcall(engine.run, "unbake", packed:sub(1, -2)), "cut short")
end
local nothing = engine.run("bake", { print })
assert(nothing == nil and engine.run("bake", setmetatable({}, {})) == nil)
local ring = {}
ring[1] = ring
assert(not pcall(engine.run, "bake", ring))
for _ = 1, 3000 do -- damaged: a value or an error
  local s = engine.run("bake", values[#values - 1 + dice(0, 1)])
  local at = dice(1, #s)
  pcall(engine.run, "unbake", s:sub(1, at - 1) .. junk(1) .. s:sub(at + 1))
end

-- Tasks: many at a time, in any order, with errors, and given up ------------------------------
Native.there = true
local results, list = {}, {}
for i = 1, 60 do
  local body = u32(0x30 + 256 * 60000) .. ("\255" .. char(i)):rep(i % 9 == 0 and 3 or 500) -- each ninth is broken
  list[i] = function()
    local s = Native.call("lz", body)
    results[i] = Native.call("bake", { s, i })
  end
end
local crew, most = {}, 0
while #list > 0 or #crew > 0 do
  while #crew < 8 and #list > 0 do
    crew[#crew + 1] = Native.task(table.remove(list))
  end
  local moved = false
  for i = #crew, 1, -1 do
    if crew[i]:go() then
      table.remove(crew, i)
      moved = true
    end
  end
  most = math.max(most, Native.held())
  if not moved then Native.wait(0.01) end
end
for i = 1, 60 do
  if i % 9 == 0 then
    assert(not results[i])
  else
    same({ char(i):rep(60000), i }, engine.run("unbake", results[i]), "task")
  end
end
assert(most > 60000 and most < 8 * 200000)
for i = 1, 200 do
  local task = Native.task(function() Native.call("bc1", ("\1\2\3\4"):rep(300 * 300), 300, 300) end)
  task:go()
  if i % 2 == 0 then task:close() end -- the others are left to the garbage
end
collectgarbage()
collectgarbage()
assert(Native.held() == 0, "nothing stays")
print(
  ("ok  %d the same, %d refused by both; Lua %.2f s, C++ %.2f s"):format(
    counts.fine,
    counts.refused,
    time.lua,
    time.cpp
  )
)
