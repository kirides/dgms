-- Reading 3D models of resource packs (src/glb.lua), with the one of the example: luajit tests/test_glb.lua
package.path = "./?.lua;" .. package.path
local Glb = require("src.glb")
local f = assert(io.open("examples/mods/example_resources/robot.glb", "rb"))
local bytes = f:read("*a")
f:close()
local function near(a, b) return math.abs(a - b) < 1e-4 end

local m = Glb.read(bytes)
assert(#m.joints == 7 and m.triangles == 7 * 12 and m.count == 7 * 24 and #m.parts == 1)
assert(m.names.idle and m.names.punch and near(m.anims.punch.length, 0.8))
assert(m.parts[1].picture:sub(2, 4) == "PNG")

-- As it was built every bone leaves its vertices where they are
for i, row in ipairs(Glb.pose(m)) do
  for c = 1, 4 do
    assert(near(row[c], (i - 1) % 3 + 1 == c and 1 or 0), "bone row " .. i)
  end
end
-- In the middle of the punch an arm (bone 4) is up in front: a point below the shoulder has come forward
local bones = Glb.pose(m, "punch", 0.5)
local z = bones[4 * 3 + 3]
assert(z[1] * -0.33 + z[2] * 0.5 + z[4] > 0.25)
local first = Glb.pose(m, "punch", -5)[1][4]
assert(first == Glb.pose(m, "punch", 0)[1][4], "before its beginning")

-- Where a bone stands still one key of it is kept, else all
for _, r in ipairs(m.anims.punch.tracks) do
  local still = true
  for k = r.width + 1, r.n * r.width do
    still = still and r.v[k] == r.v[k - r.width]
  end
  assert(r.n == 1 or not still)
end

-- Between two animations: share is how much is left of the first; bones into a table of one's own
local own = Glb.bones(m)
local alone = Glb.pose(m, "punch", 0.5)[4 * 3 + 3][4]
local other = Glb.pose(m, "idle", 0.2)[4 * 3 + 3][4]
assert(Glb.pose(m, "idle", 0.2, { bones = own, from = "punch", at = 0.5, share = 1 }) == own)
assert(near(own[4 * 3 + 3][4], alone))
Glb.pose(m, "idle", 0.2, { bones = own, from = "punch", at = 0.5, share = 0 })
assert(near(own[4 * 3 + 3][4], other))
Glb.pose(m, "idle", 0.2, { bones = own, from = "punch", at = 0.5, share = 0.5 })
local half = own[4 * 3 + 3][4]
assert((half - alone) * (half - other) < 0, "between them")
-- Reading can be interrupted, and gives the same
local stops = 0
Glb.pause = function()
  stops = stops + 1
  coroutine.yield()
end
local co, slow = coroutine.create(function() return Glb.read(bytes) end), nil
repeat
  local ok, got = coroutine.resume(co)
  assert(ok, got)
  slow = got
until coroutine.status(co) == "dead"
Glb.pause = nil
assert(stops > 3 and #slow.parts == #m.parts and near(Glb.pose(slow, "punch", 0.5)[4 * 3 + 3][4], alone))

-- Only the animations that are asked for are read, the names of all are known
local few = Glb.read(bytes, { idle = true })
assert(few.anims.idle and not few.anims.punch and few.names.punch)

-- A broken file raises an error and never reads outside of itself
local function broken(s, why)
  local ok, e = pcall(Glb.read, s)
  assert(not ok and (not why or tostring(e):find(why, 1, true)), tostring(e))
end
broken("", "no .glb")
broken(("x"):rep(100), "no .glb")
broken(bytes:sub(1, 3000))
local function changed(from, to)
  local a, b = bytes:find(from, 1, true)
  assert(a and #to <= #from, from)
  return bytes:sub(1, a - 1) .. to .. (" "):rep(#from - #to) .. bytes:sub(b + 1)
end
broken(changed('"count":168', '"count":nan'), "a number expected")
broken(changed('"count":168', '"count":-16'), "impossible size")
broken(changed('"count":168', '"count":1.5'), "impossible size")
broken(changed('"count":168', '"count":999'), "behind the file")
math.randomseed(1)
for _ = 1, 400 do
  local at = math.random(21, 6000)
  local one = bytes:sub(1, at - 1) .. string.char(math.random(0, 255)) .. bytes:sub(at + 1)
  local ok, got = pcall(Glb.read, one)
  if ok then pcall(Glb.pose, got, "idle", 0.3) end
end
print("glb tests passed")
