-- Letters of a game as a font for the screens, with an invented font.
local M = require("src.ui.gamefont")
-- cells of 8 x 16: H is a bar of 3 px in rows 2 to 11, g reaches down to row 13
local function rgba()
  local out = {}
  for y = 0, 15 do
    for x = 0, 255 do
      local on = (x < 3 and y >= 2 and y <= 11) or (x >= 8 and x < 10 and y >= 6 and y <= 13)
      out[#out + 1] = on and "\255\255\255\255" or "\0\0\0\0"
    end
  end
  return table.concat(out)
end
local font =
  { w = 8, h = 16, width = 256, height = 16, advance = { [0] = 4, [1] = 3 }, code = { H = 0, g = 1 }, rgba = rgba }
M.wanted = { "H", "g", "$", "?" }
local w, px, names = M.sheet(font, 14, 11, function(ch)
  if ch == "$" then return { w = 2, ink = function(_, y) return y == 10 end } end
end)
assert(names == "Hg$", "letters it has, borrowed ones, none that nobody has")
assert(w == 1 + 5 + 4 + 3 and #px == w * 14 * 4)
local function at(x, y) return px:sub((y * w + x) * 4 + 1, (y * w + x) * 4 + 4) end
for y = 0, 13 do
  for _, x in ipairs({ 0, 5, 9, 12 }) do
    assert(at(x, y) == "\255\0\255\255", "a line between the letters")
  end
end
assert(at(1, 10):byte(4) == 255 and at(1, 11):byte(4) == 0, "capitals stand on the line of the other font")
assert(at(1, 1):byte(4) == 255 and at(1, 0):byte(4) == 0)
assert(at(6, 12):byte(4) == 255 and at(6, 13):byte(4) == 0, "and g goes below it")
assert(at(4, 5):byte(4) == 0, "room to the next letter")
assert(at(10, 10):byte(4) == 255 and at(10, 9):byte(4) == 0, "borrowed letters stay where they are")
print("ok")
