-- BC1 (src/bc1.lua), read back as a graphics card does:  luajit tests/test_bc1.lua
package.path = "./?.lua;" .. package.path
local Bc1 = require("src.bc1")

local function made(w, h, colour)
  local px = {}
  for y = 0, h - 1 do
    for x = 0, w - 1 do
      px[#px + 1] = string.char(colour(x, y))
      px[#px + 1] = "\255"
    end
  end
  local job = Bc1.new(table.concat(px), w, h)
  repeat
  until job:row()
  return job:data()
end

-- -> function (x, y) -> r, g, b
local function shown(data, w)
  return function(x, y)
    local at = (math.floor(y / 4) * math.ceil(w / 4) + math.floor(x / 4)) * 8
    local a, b = data:byte(at + 1) + 256 * data:byte(at + 2), data:byte(at + 3) + 256 * data:byte(at + 4)
    local n = math.floor(data:byte(at + 5 + y % 4) / 4 ^ (x % 4)) % 4
    assert(a >= b, "three colours and black")
    local t = ({ [0] = 0, 1, 1 / 3, 2 / 3 })[n]
    local function mix(div, steps)
      local p, q = math.floor(a / div) % (steps + 1), math.floor(b / div) % (steps + 1)
      return (p + (q - p) * t) * 255 / steps
    end
    return mix(2048, 31), mix(32, 63), mix(1, 31)
  end
end

-- a line on a ground stays as it is, but for the coarser colours
local function line(x, y)
  if y == 5 then return 255, 200, 0 end
  return 0, 40, 100
end
local see = shown(made(16, 16, line), 16)
for y = 0, 15 do
  for x = 0, 15 do
    local r, g, b = see(x, y)
    local R, G, B = line(x, y)
    assert(math.abs(r - R) <= 5 and math.abs(g - G) <= 3 and math.abs(b - B) <= 5, x .. "," .. y)
  end
end

-- a soft gradient is nowhere off by more than a step of the coarser colours
local function soft(x, y) return math.floor(20 + x / 16), math.floor(60 + (x + y) / 12), math.floor(110 + y / 16) end
see = shown(made(128, 64, soft), 128)
for y = 0, 63 do
  for x = 0, 127 do
    local s, c = { see(x, y) }, { soft(x, y) }
    for k = 1, 3 do
      assert(math.abs(s[k] - c[k]) <= 5, x .. "," .. y)
    end
  end
end

-- a size that is no multiple of 4, and the file around it
local data = made(6, 5, line)
assert(#data == 2 * 2 * 8)
local dds = Bc1.dds(data, 6, 5)
assert(#dds == 128 + #data and dds:sub(1, 4) == "DDS " and dds:sub(85, 88) == "DXT1")
print("ok")
