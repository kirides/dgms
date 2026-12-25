-- Outlined letters in src/core/batch.lua: drawn one by one at first, then as one Text with every letter on the same px
local prints, draws, made, freed = {}, {}, 0, 0
local K, OX, OY, alpha = 2, 0.25, 0.75, 1 -- the transformation: px per unit, and where it begins
local lg = {}
function lg.print(t, x, y) prints[#prints + 1] = { t, x * K + OX, y * K + OY } end
function lg.draw(it, x, y) draws[#draws + 1] = { it, x, y } end
function lg.setColor() end
function lg.getColor() return 1, 0.5, 0, alpha end
local fonts = { {}, {} }
local font = fonts[1]
function lg.getFont() return font end
function lg.transformPoint(x, y) return x * K + OX, y * K + OY end
function lg.inverseTransformPoint(x, y) return (x - OX) / K, (y - OY) / K end
function lg.newText()
  made = made + 1
  local t = { parts = {} }
  function t.add(self, what, x, y) self.parts[#self.parts + 1] = { what[2], x, y } end
  function t.release() freed = freed + 1 end
  return t
end
love = { graphics = lg }
local Batch = require("src.core.batch")
Batch.install()

local AROUND, EDGE = { -1, 0, 1.2, 0.4 }, { 0, 0, 0 }
local function put(text, x, y)
  prints, draws = {}, {}
  love.graphics.setColor(1, 0.5, 0, alpha)
  Batch.outlined(text, x, y, AROUND, 1.2, EDGE)
end
local function whole(v) return math.abs(v - math.floor(v + 0.5)) < 1e-6 end

for _ = 1, 3 do
  put("HP", 10.3, 20.2)
  assert(#prints == 3 and #draws == 0 and made == 0, "a new text is drawn plainly")
end
local plain = prints
put("HP", 10.3, 20.2)
assert(#prints == 0 and #draws == 1 and made == 1, "one that stays is a Text")
local t, x, y = draws[1][1], draws[1][2], draws[1][3]
for i, p in ipairs(t.parts) do
  local px, py = (x + p[2]) * K + OX, (y + p[3]) * K + OY
  assert(p[1] == "HP" and whole(px) and whole(py), "on whole px")
  assert(math.abs(px - plain[i][2]) < 1e-6 and math.abs(py - plain[i][3]) < 1e-6, "where it was drawn before")
end
put("HP", 30.3, 20.2)
assert(#draws == 1 and made == 1, "the same Text elsewhere")
put("HP", 30.4, 20.2)
assert(#draws == 0 and #prints == 3 and made == 1, "between other px its outline may lie differently")
put("HP", 30.3, 20.2)
assert(#draws == 1 and made == 1 and freed == 0, "and does not take the place of the first")
for i = 1, 40 do
  put("HP", 30 + i / 100, 20.2)
end
assert(made < 9, "one that moves is not kept in every place")
made, freed = 1, 0

alpha = 0.5
for _ = 1, 9 do
  put("fades", 1, 1)
end
assert(#prints == 3 and made == 1, "a text that fades is not kept")
alpha = 1
for n = 1, 1000 do
  put("damage " .. n, 1, 1)
end
assert(made == 1, "nor are numbers that change")
font = fonts[2]
for n = 1, 1000 do
  for _ = 1, 4 do
    put("name " .. n, 1, 1)
  end
end
assert(made == 1001 and made - freed <= 301, "and not too many are kept: " .. made - freed)
print("outlined tests passed")
