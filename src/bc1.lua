-- Makes BC1 (DXT1) of a picture without holes: half a byte for each px instead of four, and graphics cards read it as it
-- is. Each block of 4 x 4 px has two colours of 16 bits and two between them. Soft gradients get faint bands from that;
-- mixing the px to hide them was tried, and looked worse next to pixel art (decided 2026-12-24). Not for the pixel art
-- itself, which needs its exact colours.
--   local job = Bc1.new(rgba, w, h)   job:row() -> true when it was the last row of blocks   job:data() -> bytes
--   Bc1.dds(data, w, h) -> the same as a file that LÖVE loads
--   Bc1.first(file) -> such a file without its smaller pictures (mipmaps)
local Native = require("src.native")
local Bc1 = {}
Bc1.__index = Bc1
local floor, min, max = math.floor, math.min, math.max
local CODE = { [0] = 1, 3, 2, 0 } -- from the first colour of the line to the last
local R, G, B = {}, {}, {} -- of the 16 px of a block

-- vitaGL must not get the smaller pictures of a compressed texture: it moves the memory of the texture for each of them while
-- the graphics chip still copies the one before, which then lands in something else. The game crashed from that. An engine
-- with mipmaps = true in vita.power has room for all of them from the start (tools/vita/gl.patch).
function Bc1.first(file)
  local function u32(at)
    local a, b, c, d = file:byte(at + 1, at + 4)
    return a + b * 256 + c * 65536 + d * 16777216
  end
  local w, h = u32(16), u32(12)
  return file:sub(1, 28) .. "\1\0\0\0" .. file:sub(33, 128 + math.ceil(h / 4) * math.ceil(w / 4) * 8)
end

-- .apart: another core does it, and :row() only tells whether it is ready
function Bc1.new(rgba, w, h)
  local job = Native.there and Native.engine.start("bc1", rgba, w, h) or nil
  return setmetatable({ px = rgba, w = w, h = h, y = 0, out = {}, apart = job }, Bc1)
end

-- Lowest and highest value of a channel in the block; the other way round if it falls where green rises
local function ends(c, green)
  local low, high, sum, sumGreen, both = 255, 0, 0, 0, 0
  for i = 1, 16 do
    local v, g = c[i], green[i]
    low, high = min(low, v), max(high, v)
    sum, sumGreen, both = sum + v, sumGreen + g, both + v * g
  end
  if both * 16 < sum * sumGreen then return high, low end
  return low, high
end

local function block()
  local r0, r1 = ends(R, G)
  local g0, g1 = ends(G, G)
  local b0, b1 = ends(B, G)
  -- 5, 6 and 5 bits
  r0, r1 = floor(r0 * 31 / 255 + 0.5), floor(r1 * 31 / 255 + 0.5)
  g0, g1 = floor(g0 * 63 / 255 + 0.5), floor(g1 * 63 / 255 + 0.5)
  b0, b1 = floor(b0 * 31 / 255 + 0.5), floor(b1 * 31 / 255 + 0.5)
  local first, last = r0 * 2048 + g0 * 32 + b0, r1 * 2048 + g1 * 32 + b1
  if first > last then -- the other way round, black would be one of the four
    first, last, r0, r1, g0, g1, b0, b1 = last, first, r1, r0, g1, g0, b1, b0
  end
  local rows = { 0, 0, 0, 0 }
  if first < last then
    r0, g0, b0, r1, g1, b1 = r0 * 255 / 31, g0 * 255 / 63, b0 * 255 / 31, r1 * 255 / 31, g1 * 255 / 63, b1 * 255 / 31
    local dr, dg, db = r1 - r0, g1 - g0, b1 - b0
    local scale = 3 / (dr * dr + dg * dg + db * db)
    for i = 0, 15 do
      local t = ((R[i + 1] - r0) * dr + (G[i + 1] - g0) * dg + (B[i + 1] - b0) * db) * scale
      local row = floor(i / 4) + 1
      rows[row] = rows[row] + CODE[max(0, min(3, floor(t + 0.5)))] * 4 ^ (i % 4)
    end
  end
  return string.char(last % 256, floor(last / 256), first % 256, floor(first / 256), rows[1], rows[2], rows[3], rows[4])
end

function Bc1:row()
  if self.apart then return self.apart:done() end
  local px, w, y = self.px, self.w, self.y
  for bx = 0, w - 1, 4 do
    for i = 0, 15 do -- past the edge the last px again
      local at = 4 * (min(y + floor(i / 4), self.h - 1) * w + min(bx + i % 4, w - 1))
      R[i + 1], G[i + 1], B[i + 1] = px:byte(at + 1, at + 3)
    end
    self.out[#self.out + 1] = block()
  end
  self.y = y + 4
  return self.y >= self.h
end

function Bc1:data()
  if self.apart then return (self.apart:finish()) end
  return table.concat(self.out)
end

-- For one that is not wanted any more
function Bc1:close()
  if self.apart then self.apart:close() end
end

local function u32(...)
  local out = {}
  for i, v in ipairs({ ... }) do
    out[i] = string.char(v % 256, floor(v / 256) % 256, floor(v / 65536) % 256, floor(v / 16777216))
  end
  return table.concat(out)
end

function Bc1.dds(data, w, h)
  -- size, what is given (kind, sizes and length), h, w, length, depth, smaller pictures
  local head = u32(124, 0x81007, h, w, #data, 0, 0) .. ("\0"):rep(44)
  return "DDS " .. head .. u32(32, 4) .. "DXT1" .. ("\0"):rep(20) .. u32(0x1000) .. ("\0"):rep(16) .. data
end

return Bc1
