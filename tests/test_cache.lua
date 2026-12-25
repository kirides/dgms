-- What src/cache.lua keeps and lets go:  luajit tests/test_cache.lua
package.path = "./?.lua;" .. package.path
local Cache = require("src.cache")
local function pass(n)
  for _ = 1, n do
    Cache.tick()
  end
end

local c = Cache.new(8)
for i = 1, 8 do
  c:put(i, "v" .. i)
  pass(1)
end
pass(200)
assert(c:get(1) == "v1", "used again")
c:put(9, "v9")
assert(c:get(1) and c:get(9) and c:get(8) and not c:get(2) and not c:get(3), "the oldest have gone")
assert(c.count == 7)

-- more than fits, all of them on the screen: none may go
for i = 10, 40 do
  c:put(i, false)
end
for _ = 1, 300 do
  pass(1)
  for i = 10, 40 do
    assert(c:get(i) == false, "what is not there is remembered as well")
  end
end
c:put(41, 1)
assert(c.count == 32 and c:get(10) == false and c:get(1) == nil)
pass(200)
c:put(42, 2)
assert(c.count == 7, "afterwards it is small again")
c:put(42, 3)
assert(c.count == 7 and c:get(42) == 3)
c:clear()
assert(c.count == 0 and c:get(42) == nil)

-- images, with a limit of 1000 bytes: ten of 5 x 5 px
local alive = 0
local function image()
  alive = alive + 1
  local freed
  return {
    getWidth = function() return 5 end,
    getFormat = function() return "rgba8" end,
    getHeight = function() return 5 end,
    release = function()
      assert(not freed, "freed twice")
      freed, alive = true, alive - 1
    end,
  }
end
local pictures = Cache.images(100, function() return 1000 end)
for i = 1, 10 do
  pictures:put(i, image())
  pass(1)
end
assert(pictures.bytes == 1000 and alive == 10)
pass(20)
pictures:get(1)
local held = pictures:get(2)
pictures:put(11, image())
assert(alive == 11, "not freed while the frame is drawn")
pass(1)
assert(pictures.bytes == 700 and alive == 7, "down to three quarters with the new one")
assert(pictures:get(1) and pictures:get(2) == held and not pictures:get(3))
for i = 20, 60 do -- all in one frame
  pictures:put(i, image())
end
for i = 20, 60 do
  assert(pictures:get(i), "what is on the screen stays above the limit")
end
pictures:put(60, image())
pictures:put(61, false)
assert(pictures:get(61) == false)
pass(1)
assert(alive == pictures.count - 1)
pictures:clear()
pass(1)
assert(alive == 0 and pictures.bytes == 0 and pictures.count == 0)
print("ok")
