-- The line around a 3D model: vertices of one place go the same way (src/model.lua). luajit tests/test_rims.lua
package.path = "./?.lua;" .. package.path
local M = require("src.model")
local function v(x, y, z, a, b, c) return { x, y, z, a, b, c, 0, 0, 0, 0, 0, 0, 1, 0, 0, 0 } end
local r = math.sqrt(0.5)
local corner = { v(1, 2, 3, 1, 0, 0), v(-1, 0, 0, 0, 0, 1) }
local other = { v(1, 2, 3, 0, 1, 0), v(5, 0, 0, 0, 0, 1), v(5, 0, 0, 0, 0, -1) }
M.rims({ { vertices = corner }, { vertices = other } })
local function is(p, x, y, z) assert(math.abs(p[17] - x) + math.abs(p[18] - y) + math.abs(p[19] - z) < 1e-6) end
is(corner[1], r, r, 0) -- a hard edge between two parts
is(other[1], r, r, 0)
is(corner[2], 0, 0, 1)
is(other[2], 0, 0, 1) -- the two sides of a wing
is(other[3], 0, 0, -1)
print("ok")
