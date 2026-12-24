-- The frame of the scan at every size, and its numbers: luajit tests/test_scan.lua
package.path = "./?.lua;" .. package.path
love = { math = { random = math.random }, filesystem = { getInfo = function() end }, graphics = {} }
local Scan = require("src.ui.battle.scan")

for _, size in ipairs({
  { 256, 192 },
  { 257, 193 },
  { 341, 192 },
  { 426, 240 },
  { 472, 256 },
  { 256, 256 },
  { 300, 333 },
  { 100, 100 },
}) do
  local list, w, h = Scan.pieces(size[1], size[2])
  assert(w == math.max(256, size[1]) and h >= 192 and h <= math.max(192, size[2]) and h % 2 == 0)
  local seen, area = {}, 0
  for _, q in ipairs(list) do
    assert(q[1] >= 0 and q[2] >= 0 and q[1] + q[3] <= 256 and q[2] + q[4] <= 192, "inside the picture")
    assert((q[2] - q[6]) % 2 == 0, "the stripes go on")
    assert(q[4] == q[8] and (q[3] == q[7] or q[3] == 1), "only single columns are made wider")
    area = area + q[7] * q[8]
    for y = q[6], q[6] + q[8] - 1, 7 do
      for x = q[5], q[5] + q[7] - 1 do
        assert(x < w and y < h and not seen[y * 1000 + x], "nothing twice")
        seen[y * 1000 + x] = true
      end
    end
  end
  assert(area == w * h, "and no hole")
end

local function said(n) return table.concat(Scan.digits(n), " ") end
assert(said(15) == "5 1" and said(100) == "0 0 1" and said(999) == "9 9 9" and said(1234) == "9 9 9" and said(0) == "0")
assert(said(nil) == "13 13 13" and said(false) == "13 13 13", "question marks")
assert(Scan.fine(100) and Scan.fine(999) and not Scan.fine(99) and not Scan.fine(nil) and not Scan.fine(false))
assert(not Scan.ready(), "without a ROM the scan is our own")
print("scan tests passed")
