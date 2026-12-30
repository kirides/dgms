-- What of an area in 3D (src/land.lua) is in the way of a camera: its simplest meshes, without what stands about many times,
-- like trees. In px of space: x, 2 y, Land.LIFT h, with y as the ground of a point without any height.
--   S.new(area, x, y) -> solid           empty at first; what is near this spot is read first
--   S.more(solid, seconds)               reads some of them, as long as that; true: that was all
--   S.free(solid, x, y, z, u, v, w, place)   how much of the way from one point to another is free, 0 to 1
local Land = require("src.land")
local floor, max, min = math.floor, math.max, math.min
local S = {}

local CELL, WIDE = 64, 4096 -- px of a cell of the ground, and cells in a row
local BYTES = 20 -- of a vertex, see src/ui/landview.lua
local hasFFI, ffi = pcall(require, "ffi")

-- numbers(bytes) -> at(i): the three numbers of a vertex, corner(i): the vertex of a corner, both from 0
local function reader(bytes, vertices)
  if hasFFI then
    local p = ffi.cast("const char *", bytes)
    local corners = ffi.cast("const uint16_t *", p + vertices * BYTES)
    return function(i)
      local v = ffi.cast("const float *", p + i * BYTES)
      return v[0], v[1], v[2]
    end, function(i) return corners[i] end
  end
  local unpack = love.data.unpack
  return function(i) return unpack("<fff", bytes, i * BYTES + 1) end,
    function(i) return (unpack("<I2", bytes, vertices * BYTES + i * 2 + 1)) end
end

-- What the meshes are made of: ax, ay, az, bx - ax, by - ay, bz - az, cx - ax, cy - ay, cz - az one after the other, s.of says of
-- which part. The cells of the ground hold the numbers of those that are above them. A large area has 70000
local FIELDS, BLOCK = 9, 4096 -- in one block
local function block() return hasFFI and ffi.new("float[?]", BLOCK * FIELDS) or {} end
local function add(s, p, bytes, from, to)
  s.of[#s.of + 1], s.from[#s.from + 1] = p, s.n
  local at, corner = reader(bytes, p.vertices)
  for k = from, to, 3 do
    local ax, ay, az = at(corner(k))
    local bx, by, bz = at(corner(k + 1))
    local cx, cy, cz = at(corner(k + 2))
    ay, by, cy, az, bz, cz = 2 * ay, 2 * by, 2 * cy, Land.LIFT * az, Land.LIFT * bz, Land.LIFT * cz
    local n = s.n
    s.n = n + 1
    local b = floor(n / BLOCK)
    s.blocks[b] = s.blocks[b] or block()
    local t, i = s.blocks[b], n % BLOCK * FIELDS
    t[i], t[i + 1], t[i + 2], t[i + 3], t[i + 4], t[i + 5] = ax, ay, az, bx - ax, by - ay, bz - az
    t[i + 6], t[i + 7], t[i + 8] = cx - ax, cy - ay, cz - az
    for j = floor(min(ay, by, cy) / CELL), floor(max(ay, by, cy) / CELL) do
      for q = floor(min(ax, bx, cx) / CELL), floor(max(ax, bx, cx) / CELL) do
        local key = j * WIDE + q
        local cell = s.cells[key] or {}
        s.cells[key] = cell
        cell[#cell + 1] = n
      end
    end
  end
end

-- From near to far, small ones first where one is in several
local function sorted(area, x, y)
  local list, far = {}, {}
  while true do
    local p = Land.level(area, #list + 1, "lowest")
    if not p then break end
    local b = p.space or { -math.huge, -math.huge, 0, math.huge, math.huge, 0 }
    list[#list + 1] = p
    far[p] = max(b[1] - (x or 0), (x or 0) - b[4], 0) + 2 * max(b[2] - (y or 0), (y or 0) - b[5], 0)
  end
  table.sort(list, function(a, b)
    if far[a] ~= far[b] then return far[a] < far[b] end
    if a.corners ~= b.corners then return a.corners < b.corners end
    return a.file < b.file
  end)
  return list
end

function S.new(area, x, y) return { list = sorted(area, x, y), area = area, cells = {}, blocks = {}, of = {}, from = {}, n = 0, part = 0 } end

local SOME = 300 -- triangles between two looks at the clock
function S.more(s, seconds)
  local clock = love and love.timer and love.timer.getTime or os.clock
  local till = clock() + seconds
  while not s.ready do
    if not s.bytes then
      s.part = s.part + 1
      local p = s.list[s.part]
      if not p then
        s.ready = true
        break
      end
      s.p, s.at, s.bytes = p, 0, not p.lit and not p.sprite and s.area.read(p.file) or nil
    end
    if s.bytes then
      local to = min(s.at + SOME * 3, s.p.corners)
      add(s, s.p, s.bytes, s.at, to - 3)
      s.at = to
      if to >= s.p.corners then s.bytes = nil end
    end
    if clock() >= till then break end
  end
  return s.ready
end

-- The part that triangle n is of
local function owner(s, n)
  local low, high = 1, #s.from
  while low < high do
    local mid = floor((low + high + 1) / 2)
    if s.from[mid] <= n then
      low = mid
    else
      high = mid - 1
    end
  end
  return s.of[low]
end

function S.free(s, x, y, z, u, v, w, place)
  local dx, dy, dz, best = u - x, v - y, w - z, 1
  for j = floor(min(y, v) / CELL), floor(max(y, v) / CELL) do
    for q = floor(min(x, u) / CELL), floor(max(x, u) / CELL) do
      for _, n in ipairs(s.cells[j * WIDE + q] or {}) do
        local t, i = s.blocks[floor(n / BLOCK)], n % BLOCK * FIELDS
        -- where the way meets the triangle, after Möller and Trumbore
        local ex, ey, ez, fx, fy, fz = t[i + 3], t[i + 4], t[i + 5], t[i + 6], t[i + 7], t[i + 8]
        local px, py, pz = dy * fz - dz * fy, dz * fx - dx * fz, dx * fy - dy * fx
        local det = ex * px + ey * py + ez * pz
        if det > 1e-6 or det < -1e-6 then
          local tx, ty, tz = x - t[i], y - t[i + 1], z - t[i + 2]
          local a = (tx * px + ty * py + tz * pz) / det
          if a >= 0 and a <= 1 then
            local qx, qy, qz = ty * ez - tz * ey, tz * ex - tx * ez, tx * ey - ty * ex
            local b = (dx * qx + dy * qy + dz * qz) / det
            if b >= 0 and a + b <= 1 then
              local far = (fx * qx + fy * qy + fz * qz) / det
              if far > 0 and far < best and Land.shown(owner(s, n), place) then best = far end
            end
          end
        end
      end
    end
  end
  return best
end

return S
