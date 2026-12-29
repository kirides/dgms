-- Letters a font of a game does not have are made from its own ones. An invented font, no ROM.
package.path = "./?.lua;" .. package.path
local Font = require("src.rom.font")
local function u16(v) return string.char(v % 256, math.floor(v / 256)) end
-- rows of 8 signs for lines 2 to 11 of a cell of 8 x 16; "#" a letter, "." clear
local function cell(advance, top, rows)
  local out = { u16(advance) }
  for y = 0, 15 do
    local row = rows[y - top + 1] or "........"
    for x = 1, 8, 2 do
      local function v(i) return row:sub(i, i) == "#" and 1 or 0 end
      out[#out + 1] = string.char(v(x) + 16 * v(x + 1))
    end
  end
  return table.concat(out)
end
local bar = { "#..#....", "#..#....", "####....", "#..#....", "#..#...." }
local B = { "###.....", "#..#....", "###.....", "#..#....", "###....." }
local block = cell(8, 6, { "########", "########", "########", "########" })
local s = u16(0) .. u16(0) .. u16(8) .. u16(16) .. cell(5, 5, bar) .. cell(5, 5, B) .. cell(5, 5, bar) .. block:rep(5)
local f = Font.load(
  s,
  { [0] = "A", [1] = "B", [2] = "H", [3] = "\195\132", [4] = "\195\159", [5] = "\195\166", [6] = "\195\137" }
)
local px = f.rgba({ [1] = { 1, 1, 1 } })
local function row(code, y)
  local out = {}
  for x = 0, 7 do
    out[#out + 1] = px:byte(((math.floor(code / 32) * 16 + y) * f.width + code % 32 * 8 + x) * 4 + 4) > 0 and "#" or "."
  end
  return table.concat(out)
end
assert(
  row(3, 3) == "#..#...." and row(3, 4) == "........" and row(3, 5) == bar[1] and row(3, 9) == bar[5],
  "A with its two dots"
)
assert(
  row(4, 5) == ".##....." and row(4, 6) == "#..#...." and row(4, 7) == "#.#....." and row(4, 9) == "#.#.....",
  "sharp s"
)
assert(f.advance[3] == 5 and f.advance[4] == 5)
assert(
  f.code["\195\166"] == nil and f.code["\195\137"] == nil and f.code.A == 0,
  "what cannot be made is not in the font"
)

-- In a task beside the game it pauses, and gives the same
local Native, twice, pauses = require("src.native"), nil, 0
local task = Native.task(function()
  local g = Font.load(s, { [0] = "A", [1] = "B", [3] = "\195\132", [4] = "\195\159" })
  twice = g.rgba({ [1] = { 1, 1, 1 } })
end)
task.gentle = true
while not task:go() do
  pauses = pauses + 1
end
assert(not task.why and pauses > 5 and twice == px, task.why)
print("letters made: all tests passed")
