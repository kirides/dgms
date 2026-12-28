-- Which enemies the original battle screens draw: luajit tests/test_fallen.lua
package.path = "./?.lua;" .. package.path
local nothing = function() end
love = {
  graphics = setmetatable({}, { __index = function() return nothing end }),
  keyboard = {},
  system = { getOS = function() return "Windows" end },
  timer = {},
  math = { newRandomGenerator = nothing },
}
local App, G = require("src.app"), require("src.gfx")
local M, Battle = require("src.ui.battle.classic"), require("src.scenes.battle")

local drawn
App.content = { species = {}, menuSprite = nothing }
local image = { getWidth = function() return 40 end, getHeight = function() return 40 end }
G.image = function() return image end
G.pose = function(_, id)
  drawn[#drawn + 1] = id
  return image, 0, 0, 1
end
G.shape = nothing
M.spot = function(_, e) return { e.place * 48, 100 } end

-- the parts of the game that M.draw takes from the content: it has no shadows
for i = 1, math.huge do
  local name = debug.getupvalue(M.drawField, i)
  assert(name, "drawField no longer uses C")
  if name == "C" then
    debug.setupvalue(M.drawField, i, { shadows = {} })
    break
  end
end

local function seen(phase, fx, enemies)
  drawn = {}
  local battle = setmetatable({ phase = phase, fx = fx, enemies = enemies, party = {}, t = 0 }, {
    __index = { struck = Battle.struck, whiteOf = function() return 0 end, pose = nothing },
  })
  M.drawEnemies(battle, 0, 0)
  return table.concat(drawn, " ")
end

local up = { id = 1, place = 2, hp = 9, enemy = true }
local down = { id = 2, place = 3, hp = 0, enemy = true }
local both = { up, down }
for _, phase in ipairs({ "command", "target", "enemy", "wait", "cast" }) do
  assert(seen(phase, {}, both) == "1", "a fallen enemy stays away: " .. phase)
end
-- it is still there while one sees how it was hit, also when the next skill begins meanwhile
for _, phase in ipairs({ "wait", "cast" }) do
  assert(seen(phase, { { who = down, hit = true, t = 0.8 } }, both) == "1 2", phase)
  assert(seen(phase, { { who = down, hit = true, t = 1.05 } }, both) == "1", phase)
end
print("fallen enemies: ok")
