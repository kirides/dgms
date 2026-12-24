-- The scene of a training on an island, and the hops of pictures in scripts
local App = require("src.app")
local shown = {}
package.loaded["src.gfx"] = { fieldSprite = function(sp, anim, t, x, y) shown[#shown + 1] = { sp, anim, t, x, y } end }
local heard = {}
package.loaded["src.sound"] = setmetatable({ effect = function(n) heard[#heard + 1] = n end }, {
  __index = function()
    return function() end
  end,
})
local S = require("src.ui.training")

assert(
  S.hop(0) == 0 and S.hop(10) == 30 and S.hop(20) == 0 and S.hop(25) == 15 and S.hop(500) == 0,
  "each hop half as high"
)
local d = S.digits(25)
assert(#d == 3 and d[1][1] == 5 and d[2][1] == 2 and d[3][1] == 10, "from the last digit on, then the sign")
assert(d[1][2] == 16 and d[2][2] == 5 and d[3][2] == -6 and d[3][3] == 20, "11 px and 10 ticks apart")
assert(S.digits(-3)[2][1] == 11, "a minus")

App.content = {
  game = { farm = { scene = { digits = 32, sound = 21 } } },
  emotes = "bubbles",
  species = { [7] = {} },
  menuSprite = function(n) return { n = n, anims = { [0] = { length = 46 } } } end,
}
local t = { show = { picture = 253, sound = 115, at = 0 }, effect = { values = { -1, 0, 1, 2 } } }
local function run(outcome)
  local s, n = S.new({ id = 7 }, t, outcome), 0
  shown, heard = {}, {}
  repeat
    n = n + 1
    local over = s:step()
    if not over then s:draw(100, 100) end
  until over or n > 999
  local seen = {}
  for _, e in ipairs(shown) do
    seen[e[1] == "bubbles" and "b" .. e[2] or e[1].n] = true
  end
  return n, seen
end
local n, seen = run(4)
assert(n == 40 + 114 + 1 and seen.b0 and seen[253] and seen[32], "a bubble, then the picture and the points")
assert(heard[1] == 21 and heard[2] == 115 and #heard == 2)
n, seen = run(3)
assert(n == 115 and not seen.b0 and seen[253] and seen[32] and #heard == 1, "without a bubble")
n, seen = run(2)
assert(n == 41 and seen.b2 and not seen[253] and not seen[32] and #heard == 0, "nothing: a drop")
n, seen = run(1)
assert(seen.b1 and seen[32] and not seen[253] and #heard == 0, "wrong: the points, no picture")
App.content.game.farm.scene = nil
assert(S.new({ id = 7 }, t, 3) == nil, "other games have none")

print("training ok")
