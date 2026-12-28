-- The game the launcher has open, read in pieces: luajit tests/test_launchopen.lua
package.path = "./?.lua;" .. package.path
local now = 0
love = { _os = "Vita", timer = { getTime = function() return now end } }
local Slice = require("src.slice")
local opened, closed, shut, broken = 0, 0, 0, false
package.preload["src.log"] = function()
  return { warn = function() end }
end
package.preload["src.library"] = function()
  return {
    open = function(game, files)
      opened = opened + 1
      files[1] = { close = function() shut = shut + 1 end }
      local n = 0
      local ok, why = pcall(function() -- as in Store.open
        for i = 1, 10 do
          now, n = now + 1, i
          Slice.rest()
          if broken and i == 3 then error("broken", 0) end
        end
        Slice.whole(function()
          now = now + 100
          Slice.rest()
          n = n + 1
        end)
      end)
      if not ok then error(why, 0) end
      return { game = game, n = n, close = function() closed = closed + 1 end }
    end,
  }
end
local O = require("src.opening")
local a, b = { id = "a" }, { id = "b" }

-- A little at a time
O.begin(a)
O.step(3)
assert(now == 3 and not O.ready(a) and O.busy())
O.begin(a) -- goes on
O.step(4)
assert(now == 7 and opened == 1)
O.step(3)
O.step(1)
assert(O.ready(a).n == 11 and not O.ready(b), "nothing rests in what is to be done as a whole")
O.step(1)

-- What the page has opened is what is played, and belongs to the game then
local content = O.take(a)
assert(content.n == 11 and opened == 1 and not O.busy())
O.drop()
assert(closed == 0)

-- In the middle of it: the rest at once
O.begin(a)
O.step(2)
assert(O.take(a).n == 11 and opened == 2)

-- Another one, before and after it is there: no file stays open
O.begin(a)
O.step(2)
O.begin(b)
assert(shut == 1 and closed == 0)
O.step(1000)
assert(O.ready(b).game == b)
O.drop()
assert(closed == 1 and shut == 1 and not O.busy())

-- One that can't be opened says why, and is tried again when the player wants to play it
broken = true
O.begin(a)
O.step(1000)
assert(not O.ready(a) and O.busy())
local count = opened
O.step(1000)
assert(opened == count, "not in every frame")
local ok, why = pcall(O.take, a)
assert(not ok and why == "broken" and opened == count + 1 and not O.busy())
broken = false
assert(O.take(a).n == 11)

-- Elsewhere nothing rests
Slice.rest()
print("launchopen ok")
