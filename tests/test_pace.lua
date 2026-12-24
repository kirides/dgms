-- The limit of pictures per second: luajit tests/test_pace.lua
package.path = "./?.lua;" .. package.path
local P = require("src.pace")
local now = 0
local function clock() return now end
local function sleep(s) now = now + s end

-- Pictures in ten seconds on a display that shows `hz`, when each takes `work` seconds
local function rate(limit, hz, work)
  P.wait(0)
  local start, n = now, 0
  while now - start < 10 do
    P.wait(limit, sleep, clock)
    now = now + work
    now = math.ceil(now * hz - 1e-6) / hz -- the display takes it at its next picture
    n = n + 1
  end
  return n / 10
end
for _, c in ipairs({
  { 20, 60 },
  { 30, 60 },
  { 60, 60 },
  { 20, 120 },
  { 30, 120 },
  { 60, 120 },
  { 120, 120 },
  { 30, 90 },
}) do
  local got = rate(c[1], c[2], 0.004)
  assert(math.abs(got - c[1]) < c[1] * 0.02, c[1] .. " at " .. c[2] .. " Hz: " .. got)
end
local odd = rate(90, 120, 0.004)
assert(odd > 88 and odd < 97, "in the mean: " .. odd)
assert(rate(0, 120, 0.004) > 119, "without a limit")
assert(rate(120, 60, 0.004) > 59, "not more than the display has")

-- After a long pause it goes on at once and makes up for nothing
P.wait(30, sleep, clock)
now = now + 100
local at = now
P.wait(30, sleep, clock)
assert(now == at)
P.wait(30, sleep, clock)
assert(now > at + 0.028)
print("ok")
