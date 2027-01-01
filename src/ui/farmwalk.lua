-- How Digimon walk about on a farm, on the small view and on the farm screen.
local App = require("src.app")
local Sprites = require("src.rom.fieldsprites")
local U = require("data.ui.field").farm
local W = {}
local OCTANT = { [0] = "right", "downright", "down", "downleft", "left", "upleft", "up", "upright" }

-- That of m in `actors`, a new one stands at its place `home`
function W.actor(actors, m, home)
  local a = actors[m]
  if not a then
    a = { x = home[1], y = home[2], dir = 7, vx = 0, vy = 0, count = love.math.random(0, U.think - 1) }
    actors[m] = a
  end
  a.home = home
  return a
end

local function face(a, dx, dy)
  if dx ~= 0 or dy ~= 0 then a.dir = Sprites.DIRS[OCTANT[math.floor(math.atan2(dy, dx) / (math.pi / 4) + 0.5) % 8]] end
end

-- Someone with nothing to do (0x020C47A4, in Dawn 0x02064334): every 16 steps it stops or goes on in one of eight
-- directions, in a box around its place. In World DS it goes on every second time, in the others only every eighth.
local function stroll(a)
  a.count = a.count + 1
  if a.count >= U.think then
    a.count, a.vx, a.vy = 0, 0, 0
    if love.math.random(App.content.game.farm.rests or 2) == 1 then
      local r = love.math.random(0, 65534)
      local way, up, down = r % 3, r < 21845 and a.y > a.home[2] - U.box[2], r < 43690 and a.y < a.home[2] + U.box[2]
      local vy = up and -1 or down and 1 or 0
      if way == 0 and a.x < a.home[1] + U.box[1] then
        a.vx, a.vy = 1, vy / 2
      elseif way == 1 and a.x > a.home[1] - U.box[1] then
        a.vx, a.vy = -1, vy / 2
      else
        a.vy = vy
      end
    end
  end
  a.x, a.y, a.walks = a.x + a.vx, a.y + a.vy, a.vx ~= 0 or a.vy ~= 0
  face(a, a.vx, a.vy * 2)
end

-- One field step of someone: goes to a.goal, stands while it is busy, or wanders.
function W.step(a, busy)
  if a.goal then
    local dx, dy = a.goal[1] - a.x, a.goal[2] - a.y
    local far = math.sqrt(dx * dx + dy * dy)
    if far <= U.walk then
      a.x, a.y, a.goal, a.walks = a.goal[1], a.goal[2], nil, false
    else
      a.x, a.y, a.walks = a.x + dx / far * U.walk, a.y + dy / far * U.walk, true
      face(a, dx, dy)
    end
  elseif busy then
    a.walks = false
  else
    stroll(a)
  end
end

-- Puts a spot of src/ui/farmpicture.lua where its actor is
function W.stand(s, a)
  s.at, s.dir = { math.floor(a.x), math.floor(a.y) }, a.dir + (a.walks and 8 or 0)
end

return W
