-- The keyboard for names, without a window: luajit tests/test_naming.lua
package.path = "./?.lua;" .. package.path
package.loaded["src.core.view"] = package.loaded["src.core.view"]
  or { w = 640, h = 360, toVirtual = function(x, y) return x, y end }
package.loaded["src.gfx"] = package.loaded["src.gfx"] or {}
require("tests.utf8stub")
local Input, Scenes = require("src.core.input"), require("src.core.scenes")
local Naming = require("src.scenes.naming")
local got, calls
local function open(def)
  got, calls = nil, 0
  def.done = function(t)
    got, calls = t, calls + 1
  end
  local n = Naming.new(def)
  Scenes.push(n)
  return n
end

local function do_(n, ...)
  for _, a in ipairs({ ... }) do
    n:pressed(a)
  end
end

local n = open({ title = "?", max = 5 })
assert(Input.typing, "letters are text now")
n:finish()
assert(calls == 0, "an empty name is refused")
do_(n, "finish", "secondary")
assert(n.text == "")
do_(n, "primary", "right", "primary", "down", "primary")
assert(n.text == "ABO")
do_(n, "secondary")
assert(n.text == "AB")
n:typed("x")
n:typed("%")
n:typed(" ")
n:typed("y")
n:typed("z")
assert(n.text == "ABx z", "at most five, the last one is written over; only what the keyboard has")
do_(n, "finish")
assert(got == "ABx z" and calls == 1 and not Input.typing)

-- up from the first row is the last one: Space, Delete, Done
n = open({ title = "?", max = 8, text = "Bo", back = true })
do_(n, "primary")
assert(got == "Bo", "a name is there: the cursor is on Done")
n = open({ title = "?", max = 8, back = true })
n:add("B")
n:add("o")
do_(n, "up")
assert(n.row == #n.rows and n.col == 1)
do_(n, "right", "right", "primary")
assert(got == "Bo")

n = open({ title = "?", max = 8, back = true })
do_(n, "primary", "menu", "menu")
assert(calls == 0 and n.rows[n.row][n.col].call == "finish", "Start goes to Done and no further")
do_(n, "primary")
assert(got == "A" and calls == 1)

n = open({ title = "?", max = 3, back = true })
do_(n, "secondary")
assert(calls == 1 and got == nil, "back without a name")
n = open({ title = "?", max = 3 })
do_(n, "secondary")
assert(calls == 0, "a name is needed")
n:close("x")

n = open({ title = "?", max = 3, digits = true, exact = true, back = true })
n:typed("a")
n:typed("4")
n:typed("2")
do_(n, "finish")
assert(calls == 0 and n.text == "42", "all digits are needed")
n:typed("0")
do_(n, "finish")
assert(got == "420")

-- what is typed is not an action, what is bound to other keys still is
Input.typing = true
local seen = {}
Input.onPressed = function(a) seen[#seen + 1] = a end
Input.onTyped = function(t) seen[#seen + 1] = "text " .. t end
Input.keypressed("w")
Input.textinput("w")
Input.keypressed("up")
Input.keyreleased("up")
Input.keypressed("backspace")
Input.keypressed("return")
assert(table.concat(seen, ",") == "text w,up,delete,finish", table.concat(seen, ","))
Input.typing = false
-- World DS: a new farm gets up to five letters, the game adds "Farm"; Dawn and Dusk take the name as it is
do
  local App, Events = require("src.app"), require("src.events")
  local state, content = App.state, App.content
  App.state, App.content =
    { farms = { { name = "Old" }, {} } }, { game = { farm = { surname = { max = 5, text = "Farm" } } } }
  local ended = 0
  local n = Events.naming({}, "farm", function() ended = ended + 1 end)
  assert(n.def.max == 5)
  n.def.done("Malfy")
  assert(App.state.farms[2].name == "MalfyFarm" and App.state.farms[1].name == "Old" and ended == 1)
  Events.naming({}, "farm", function() end).def.done(nil)
  assert(App.state.farms[2].name == "MalfyFarm", "left without an answer")
  App.content.game.farm.surname = nil
  Events.naming({}, "farm", function() end).def.done("Isle")
  assert(App.state.farms[2].name == "Isle")
  App.state, App.content = state, content
end
-- The keyboard of Lost Evolution: two pages of letters, moving by where the keys lie
do
  local App = require("src.app")
  local content = App.content
  App.content = { battleParts = {}, game = { start = require("data.games.lostevo.start"), playerName = "Kazuma" } }
  local n = open({ title = "?", max = 6, default = function() return "Kazuma" end, back = true })
  assert(n.page == "capitals" and n.rows[2][1].char == "A" and #n.rows == 6)
  do_(n, "down", "primary", "down", "down", "primary") -- A, then U: the key for capitals stands left of it
  assert(n.text == "AU" and n.rows[n.row][n.col].char == "U")
  do_(n, "left", "down", "primary")
  assert(n.page == "small" and n.rows[2][1].char == "a", "the key below turns to small letters")
  n:typed("B")
  n:typed("c")
  assert(n.text == "AUBc" and n.page == "small")
  n:clear()
  n:default()
  assert(n.text == "Kazuma" and not n:room())
  do_(n, "finish")
  n = open({ title = "?", max = 2, digits = true, exact = true, back = true })
  assert(n.page == "digits" and n.rows[1][10].char == "0" and #n.rows == 3)
  n:close("x")
  App.content = content
end

-- The question at the end, as in World DS, Dawn and Dusk
n = open({ title = "?", max = 8, text = "Agu", ask = "Agumon", back = true })
do_(n, "finish")
assert(n.question and n.question.cursor == 2 and not Input.typing, '"No" is chosen at first')
do_(n, "primary")
assert(n.question == nil and n.text == "Agu" and Input.typing, "back to the keyboard with the name")
do_(n, "finish", "left", "primary")
assert(n.question == nil and got == "Agu" and calls == 1, "yes")
print("naming tests passed")
