-- Words in another colour: luajit tests/test_marked.lua
package.path = "./?.lua;" .. package.path
local M = require("src.ui.marked")
local plain, marks = M.split("Are you \1Light Fang\1?")
assert(plain == "Are you Light Fang?" and marks and #marks == 16)
local function show(...)
  local o = {}
  for _, r in ipairs(M.runs(...)) do
    o[#o + 1] = r[1] .. "[" .. r[2] .. "]"
  end
  return table.concat(o)
end
assert(show(plain, marks) == "0[Are you ]1[Light Fang]0[?]", show(plain, marks))
-- broken into lines or cut in the middle of a word nothing changes its colour
assert(
  show("Light", marks, 6) == "1[Light]"
    and show("Fang?", marks, 11) == "1[Fang]0[?]"
    and show("Lig", marks, 6) == "1[Lig]"
)
assert(show("Are you\nLight", marks) == "0[Are you\n]1[Light]")
-- none, several, two next to each other, letters of two bytes, one that is never closed
assert(select(2, M.split("abc")) == nil and select(2, M.split("\1\1abc")) == nil and M.split("\1\1abc") == "abc")
plain, marks = M.split("\2\195\164b\2\3c d\3 e\1f")
assert(plain == "\195\164bc d ef" and show(plain, marks) == "2[\195\164b]3[c d ]0[e]1[f]", show(plain, marks))
assert(M.letters("\195\164b c\n") == 3)
assert(show("", marks) == "" and show("  ", marks) == "0[  ]")
-- as LÖVE prints it
local t = M.print("a b", { 0, 1 }, 0, "plain", { "red" })
assert(t[1] == "plain" and t[2] == "a " and t[3] == "red" and t[4] == "b" and M.print("a b", nil) == "a b")
-- The codes of the ROM become these bytes only where someone speaks
local marks3 = require("src.rom.words").marks
assert(marks3[0xFFEE] == "\1" and marks3[0xFFEA] == "\2" and marks3[0xFFE9] == "\3")
print("marked tests passed")
