-- The numbers of the performance overlay: luajit tests/test_perf.lua
package.path = "./?.lua;" .. package.path
local now = 0
love = { timer = { getTime = function() return now end } }
package.loaded["src.settings"] = { perf = "off", started = {} }
package.loaded["src.sound"] = { spent = 0 }
local Settings, Sound = require("src.settings"), require("src.sound")
local P = require("src.perf")
local function near(a, b) return math.abs(a - b) < 1e-9 end

-- One picture: rules, drawing, and then waiting for the display
local function picture(update, draw, wait, synth)
  P.begin()
  now, Sound.spent = now + update, synth or 0
  P.lap("update")
  now = now + draw
  P.lap("draw")
  now = now + wait
end

picture(0.002, 0.003, 0.005)
assert(P.summary() == nil, "nothing is measured while it is off")

Settings.perf = "all"
for _ = 1, 50 do
  picture(0.002, 0.003, 0.005, 0.001)
end
P.begin()
local mean, most = P.summary()
assert(near(mean[1], 0.01) and near(mean[2], 0.002) and near(mean[3], 0.003) and near(mean[4], 0.001))
assert(near(most[1], 0.01))

-- One slow picture shows among the most, also when a second has gone by; later it is forgotten
picture(0.002, 0.3, 0)
for _ = 1, 101 do
  picture(0.002, 0.003, 0.005)
end
P.begin()
mean, most = P.summary()
assert(near(mean[1], 0.01) and near(most[3], 0.3), "the mean is that of the last second")
for _ = 1, P.KEEP do
  picture(0.002, 0.003, 0.005)
end
P.begin()
mean, most = P.summary()
assert(near(most[3], 0.003), "only the last ones are kept")

-- The time out of sight is no slow picture
P.pause()
now = now + 100
picture(0.002, 0.003, 0.005)
P.begin()
mean, most = P.summary()
assert(near(most[1], 0.01))

-- The file: a row for every 2 seconds, written now and then and when the overlay goes
local file, appends = nil, 0
love.filesystem = {
  getInfo = function() return file and { size = #file } end,
  append = function(_, text)
    file, appends = (file or "") .. text, appends + 1
  end,
}
local letter = {}
for name, value in pairs({ getWidth = 10, getHeight = 8, getBaseline = 6 }) do
  letter[name] = function() return value end
end
local printed = 0
love.graphics = {
  getStats = function() return { texturememory = 2 ^ 21, drawcalls = 7 } end,
  getDPIScale = function() return 1 end,
  print = function() printed = printed + 1 end,
  newCanvas = function(w, h)
    return { getWidth = function() return w end, getHeight = function() return h end, setFilter = function() end }
  end,
}
package.loaded["src.app"] = { state = { map = 12 }, fonts = { tiny = letter, small = letter } }
package.loaded["src.core.scenes"] = { top = function() end }
package.loaded["src.report"] = { about = function() return "test" end }
package.loaded["src.lang"] = { text = function(id) return id end }
package.loaded["src.core.view"] = { ox = 0, oy = 0, scale = 1, h = 300 }
package.loaded["src.fonts"] = { scaled = function(_, paint) paint() end }
for _, name in ipairs({
  "push",
  "origin",
  "translate",
  "scale",
  "pop",
  "reset",
  "setCanvas",
  "clear",
  "rectangle",
  "setColor",
  "setBlendMode",
  "setFont",
  "draw",
}) do
  love.graphics[name] = function() end
end
Settings.perf = "fps"
P.pause()
file, appends = nil, 0
for _ = 1, 2500 do
  P.begin()
  now = now + 0.002
  P.lap("update")
  now = now + 0.003
  P.lap("draw")
  P.draw()
  now = now + 0.005
end
assert(appends >= 2 and appends <= 3, "not for each row")
assert(printed >= 2 * 49 and printed <= 2 * 51, "painted twice a second, not with each picture")
Settings.perf = "off"
P.begin()
local count = 0
for line in file:gmatch("%d%d:%d%d:%d%d\t[^\n]+") do
  count = count + 1
  assert(line:match("^%S+\t100%.0\t10%.0\t10%.0\t2%.0\t0%.0\t3%.0\t0%.0\t5%.0\t"), line)
  assert(select(2, line:gsub("\t", "")) == select(2, P.COLUMNS:gsub("\t", "")))
end
assert(count == 12, count)
local size = #file
P.begin()
P.draw()
P.pause()
assert(#file == size, "nothing is written while it is off")

-- The Vita has no F3: its right stick opens them, and nothing else is there
love._os = "Vita"
local vita = dofile("data/input.lua").bindings
local uses = 0
for _, list in pairs(vita) do
  for _, b in ipairs(list) do
    uses = uses + (b == "axis:rightx-" and 1 or 0)
  end
end
assert(uses == 1 and vita.perf[2] == "axis:rightx-")
love._os = nil
assert(#dofile("data/input.lua").bindings.perf == 1)

Settings.perf = "off"
P.begin()
assert(P.summary() == nil, "off: everything is forgotten")
print("ok")
