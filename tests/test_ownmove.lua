-- Which move a Digimon is known for (src/ownmove.lua), and the pose it is shown with:  luajit tests/test_ownmove.lua
package.path = "./?.lua;" .. package.path
local OwnMove = require("src.ownmove")
local function species(...) return { base = { skills = { ... } } } end
local content = {
  game = { ownMoves = { [3] = 10 } },
  skills = {},
  species = {
    species({ id = 10, level = 0, own = true }, { id = 11, level = 5 }, { id = 12, level = 9 }), -- marked, as in Dawn
    species({ id = 10, level = 1 }, { id = 11, level = 8 }, { id = 13, level = 16 }, { id = 14, level = 20 }),
    species({ id = 10, level = 1 }, { id = 15, level = 8 }), -- in the list of the game
    species({ id = 16, level = 1 }, { id = 17, level = 4 }), -- both only its own: the later one
    { base = { skills = {} } },
    {},
  },
}
for id = 10, 17 do
  content.skills[id] = { id = id, kind = id == 14 and 1 or 0 } -- 14 helps, it is no attack
end
for id, want in pairs({ 10, 13, 10, 17, false, false }) do
  for skill = 10, 17 do
    assert(OwnMove.is(content, id, content.skills[skill]) == (skill == want), id .. " " .. skill)
  end
end
assert(not OwnMove.is(content, 1, nil) and not OwnMove.is(content, 99, content.skills[10]))
assert(not OwnMove.is(content, 5, {}), "the plain attack has no number")

-- A sheet with a fourth line
local Art = require("src.modding.art")
local sheet = { w = 2 * 2, h = 4 * 2, rgba = ("\1\2\3\255"):rep(4 * 8) }
local sp = Art.figure(sheet, { width = 2, height = 2, ticks = { special = 12, attack = 7 } })
assert(sp.poses.special.ticks == 24 and sp.poses.attack.ticks == 14 and sp.poses.special[1][1] == 7)
sheet = { w = 2, h = 5 * 2, rgba = ("\1\2\3\255"):rep(2 * 10) }
assert(not pcall(Art.figure, sheet, { width = 2, height = 2 }), "no fifth line")
print("own moves: ok")
