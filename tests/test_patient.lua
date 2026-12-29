-- A Digimon in a menu whose pictures are not there yet does not hold up the frame:  luajit tests/test_patient.lua
package.path = "./?.lua;" .. package.path
local drawn = 0
local image = { getDimensions = function() return 8, 8 end, setFilter = function() end }
love = {
  timer = { getTime = os.clock },
  graphics = setmetatable({ draw = function() drawn = drawn + 1 end }, {
    __index = function()
      return function() return 1, 1 end
    end,
  }),
}
local Native, G, Ahead = require("src.native"), require("src.gfx"), require("src.ahead")
package.loaded["src.memory"].spare = function() return true end
local read = {}
local content = {
  sprite = function(id)
    Native.pause()
    read[#read + 1] = id
    return { w = 8, h = 8 }
  end,
}
G.made = function() return image, 0, {} end
Native.there = true
local function frame(patient, ...)
  drawn, G.patient = 0, patient
  for _, id in ipairs({ ... }) do
    G.digimon(content, id, 0, 0, 8)
  end
  G.patient = false
  Ahead.step()
  return drawn
end
assert(frame(true, 1, 2) == 0 and #read <= 1)
for _ = 1, 20 do
  frame(true, 1, 2)
end
assert(frame(true, 1, 2) == 2, "both are there after a while")
assert(frame(false, 3) == 1, "elsewhere it is read at once")
-- one that is no longer shown holds up nobody
frame(true, 4)
for _ = 1, 20 do
  frame(true, 5)
end
assert(frame(true, 5) == 1)
content.sprite = function() error("broken") end -- as before: whoever draws it hears of it
frame(true, 6)
assert(not pcall(frame, true, 6))

-- a face beside words comes a little later; where nothing works beside the game it is read at once, almost
local asked = 0
content.menuSprite = function(n)
  Native.pause()
  asked = asked + 1
  return n < 9 and { n } or nil
end
local function look(n, works)
  for i = 1, 100 do
    local f = G.face(content, n)
    if f then return f[1], i end
    if works then Ahead.step() end
  end
end
local n, frames = look(3, true)
assert(n == 3 and frames > 1 and frames < 10)
assert(select(2, look(3, true)) == 1)
n, frames = look(4, false)
assert(n == 4 and frames > 1 and frames <= 6, frames)
assert(not look(9, true))
Native.there = false
assert(select(2, look(5, false)) == 1)
print("patient drawing: ok")
