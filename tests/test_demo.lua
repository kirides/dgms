-- Talking on the farm of the demo, which has no words of a game for it: luajit tests/test_demo.lua
package.path = "./?.lua;" .. package.path
love = { math = { random = math.random }, filesystem = { getInfo = function() end } }
local Quests, State = require("src.quests"), require("src.state")
local content = require("src.demo").load(require("data.games.dwds.game"))
local state = State.new(content)
local m = state.party[1]
assert(content.maps.script(0, state, {}) and content.maps.script(1, state, {}), "both maps have a script")
assert(Quests.active(state, content))
assert(Quests.talk(state, content, m, {}) == nil and Quests.chat(state, content, m) == nil, "nothing to say")
m.favor = true
assert(Quests.talk(state, content, m, {}) == nil, "nor about its favour")
print("demo tests passed")
