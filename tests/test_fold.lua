-- luajit tests/test_fold.lua: pixels that are packed while nobody reads them
package.path = "./?.lua;" .. package.path
local packed, unpacked = 0, 0
love = {
  data = {
    compress = function(_, _, s)
      packed = packed + 1
      return "<" .. s
    end,
    decompress = function(_, _, s)
      unpacked = unpacked + 1
      return s:sub(2)
    end,
  },
}
local Fold = require("src.fold")
local function frames(n)
  for _ = 1, n do
    Fold.update()
  end
end
local LONG = ("abcd"):rep(4096)
local p = Fold.add({ w = 64, h = 64, rgba = LONG, below = false })
local small = Fold.add({ rgba = "abcd" })
local large = Fold.add({ pieces = { [8] = LONG .. "8", [16] = LONG .. "16" } })
local pic = Fold.add({ rgba = LONG .. "1", front = { rgba = LONG .. "2" }, changes = { { pictures = { [3] = { rgba = LONG .. "3" } } } } })
local own = Fold.add(setmetatable({ rgba = LONG .. "4" }, { __index = { x = 1 } }))
frames(30)
assert(rawget(p, "rgba") == LONG and packed == 0, "not at once")
frames(600)
assert(rawget(p, "rgba") == nil and Fold.has(p) and p.below == false and p.nothing == nil and unpacked == 0)
assert(small.rgba == "abcd" and rawget(small, "rgba") and not Fold.has({}) and Fold.has(large))
assert(rawget(own, "rgba") and own.x == 1, "one with a metatable of its own stays")
assert(rawget(large.pieces, 8) == nil and large.pieces[8] == LONG .. "8" and large.pieces[16] == LONG .. "16" and large.pieces[32] == nil)
assert(pic.rgba == LONG .. "1" and pic.front.rgba == LONG .. "2" and pic.changes[1].pictures[3].rgba == LONG .. "3")
-- read: there until nobody has read it for a while, and not packed a second time
local before, times = packed, unpacked
assert(p.rgba == LONG and p.rgba == LONG and rawget(p, "rgba") and unpacked == times + 1)
Fold.add(p)
frames(900)
assert(rawget(p, "rgba") == nil and p.rgba == LONG and packed == before)
-- other pixels are not lost
p.rgba = LONG .. "new"
frames(900)
assert(p.rgba == LONG .. "new")
-- nothing here keeps a picture
local weak = setmetatable({ p, large, pic }, { __mode = "v" })
p, large, pic = nil, nil, nil
frames(10)
collectgarbage()
collectgarbage()
assert(next(weak) == nil)
print("ok")
