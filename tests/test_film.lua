-- The films of a changing form, with made-up files: which picture is shown when, and that only the wanted lines come
-- out.
local Film = require("src.rom.film")
local function le(n, v)
  local o = {}
  for _ = 1, n do
    o[#o + 1] = string.char(v % 256)
    v = math.floor(v / 256)
  end
  return table.concat(o)
end

local function file(magic, tag, body)
  return magic .. "\255\254\0\1" .. le(4, 24 + #body) .. le(2, 16) .. le(2, 1) .. tag .. le(4, 8 + #body) .. body
end
local red, green = le(2, 31), le(2, 31 * 32)
local pal =
  file("RLCN", "TTLP", le(4, 4) .. le(4, 0) .. le(4, 512) .. le(4, 16) .. le(2, 0) .. red .. green .. ("\0"):rep(506))
local map = {}
for t = 0, 1023 do
  map[t + 1] = le(2, t < 64 and 0 or 1)
end -- rows 0 and 1: tile 0, below: tile 1
local screen = file("RCSN", "NRCS", le(2, 256) .. le(2, 256) .. le(4, 0) .. le(4, 2048) .. table.concat(map))
local function tiles(a, b)
  local d = a:rep(64) .. b:rep(64)
  return file("RGCN", "RAHC", le(4, 0x100010) .. le(4, 4) .. le(4, 0) .. le(4, 0) .. le(4, #d) .. le(4, 24) .. d)
end
local files = { ["2p"] = pal, ["2s"] = screen }
for k = 0, 9 do
  files["2_" .. k .. "c"] = tiles("\0", k < 4 and "\1" or "\2")
end
local film = Film.new({ round = 4, ticks = 4, y = 8, h = 16 }, function(name, test)
  if test then return files[name] ~= nil end
  return files[name]
end)
local f = film(2)
assert(f and f.count == 10 and f == film(2) and film(3) == nil)
local p = f.picture(0)
assert(#p == 256 * 16 * 4, #p)
assert(p:byte(4) == 0 and p:sub(256 * 8 * 4 + 1, 256 * 8 * 4 + 4) == "\255\0\0\255")
assert(f.picture(9):sub(-4) == "\0\255\0\255")
-- four round ones, the burst of six from tick 40 on, then round again
assert(Film.at(f, 0, 40) == 0 and Film.at(f, 15, 40) == 3 and Film.at(f, 16, 40) == 0 and Film.at(f, 39, 40) == 1)
assert(Film.at(f, 40, 40) == 4 and Film.at(f, 63, 40) == 9 and Film.at(f, 64, 40) == 0)
assert(select(2, Film.at(f, 63, 40)) == -1 and select(2, Film.at(f, 70, 40)) == 6)
-- in an archive (Lost Evolution): screen, colours, tiles, each packed with copies of three lengths
local lz = require("src.rom.lz")
local function long(n, body) return "\17" .. string.char(n % 256, math.floor(n / 256), 0) .. body end
assert(lz.longer(long(6, "\32ab\48\1")) == "ababab")
assert(lz.longer(long(1 + 0x12, "\64a\0\16\0")) == ("a"):rep(0x13))
assert(lz.longer(long(1 + 0x113, "\64a\16\0\32\0")) == ("a"):rep(0x114))
local function plain(s) -- packed without any copy
  return long(#s, (s:gsub("........", "\0%0"):gsub("^$", "")))
end
local list = { [0] = plain(screen .. ("\0"):rep(-#screen % 8)), plain(pal .. ("\0"):rep(-#pal % 8)) }
for k = 0, 2 do
  local t = tiles("\0", k < 2 and "\1" or "\2")
  list[k + 2] = plain(t .. ("\0"):rep(-#t % 8))
end
local packed = Film.pak({ round = 2, ticks = 4, y = 8, h = 16 }, {
  count = 5,
  read = function(i) return list[i] end,
})(0)
assert(packed.count == 3 and packed.picture(0) == p and packed.picture(2) == f.picture(9))
print("ok")
