-- A battle menu that refuses commands (opcode 0x158 of Dawn and Dusk): luajit tests/test_locked.lua
package.path = "./?.lua;" .. package.path
require("tests.utf8stub")
love = { graphics = {}, math = { random = math.random }, window = {}, filesystem = {}, keyboard = {}, timer = {} }
local Battle, App = require("src.scenes.battle"), require("src.app")
App.content = { game = {} }
local function battle(sp, locked)
  return setmetatable(
    { rules = { locked = locked }, actor = { sp = sp, stats = { sp = 50 }, skills = { { id = 1, sp = 10 } } } },
    Battle
  )
end
local lock = { move = true, guard = true, run = true }
local b = battle(20, lock)
assert(
  b:refuses("move") and b:refuses("guard") and b:refuses("run") and not b:refuses("skill") and not b:refuses("item")
)
b = battle(5, lock)
assert(b:refuses("move") and b:refuses("run") and not b:refuses("guard"), "without MP the turn can still end")
assert(not battle(20):refuses("move"), "any other fight refuses nothing")
print("locked menu tests passed")
