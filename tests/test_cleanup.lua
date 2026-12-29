-- Cleaning up a little in each picture (src/memory.lua): luajit tests/test_cleanup.lua
package.path = "./?.lua;" .. package.path
local MB = 2 ^ 20
local textures, now, whole = 0, 0, 0
package.preload["src.places"] = function()
  return { held = function() return 0 end }
end
love = {
  graphics = { getStats = function() return { texturememory = textures } end },
  timer = {
    getTime = function()
      now = now + 0.0005
      return now
    end,
  },
}
local real = collectgarbage
function collectgarbage(what, n)
  if what == nil or what == "collect" then whole = whole + 1 end
  return real(what or "collect", n)
end
real("stop") -- only what src/memory.lua does counts here
local Memory = require("src.memory")

local function picture(mb) -- an image: small for Lua, large on the card
  local p = newproxy(true)
  getmetatable(p).__gc = function() textures = textures - mb * MB end
  textures = textures + mb * MB
  return p
end
local ballast = {} -- so that one round takes many pictures
for i = 1, 100000 do
  ballast[i] = { i }
end

local kept = picture(3)
for _ = 1, 10 do
  picture(1)
end
for _ = 1, 100 do
  Memory.update()
end
assert(textures == 13 * MB, "not worth it yet")

for _ = 1, 5 do
  picture(1)
end
local frames = 0
while textures > 3 * MB do
  Memory.update()
  frames = frames + 1
  assert(frames < 100000, "never cleaned up")
end
assert(whole == 0 and frames > 35, "spread over many pictures")
assert(kept and textures == 3 * MB)

-- What was let go while a round went on is found, too: more comes before the first is done
for _ = 1, 100000 do
  Memory.update()
end
for _ = 1, 13 do
  picture(1)
end
for _ = 1, 40 do
  Memory.update()
end
picture(1)
for _ = 1, 100000 do
  Memory.update()
end
assert(textures == 3 * MB and whole == 0)

-- Other work in the spare time of the pictures: by turns while something is cleaned up, else always
assert(Memory.spare())
for _ = 1, 13 do
  picture(1)
end
local turns, both = {}, 0
while textures > 3 * MB do
  local before = real("count")
  Memory.update()
  local may = Memory.spare()
  if may and real("count") < before then both = both + 1 end
  turns[#turns + 1] = may
  assert(#turns < 100000, "never cleaned up")
end
local swaps = 0
for i = 2, #turns do
  if turns[i] ~= turns[i - 1] then swaps = swaps + 1 end
end
assert(both == 0 and swaps > 60, "by turns")
for _ = 1, 100000 do
  Memory.update()
end
assert(Memory.spare() and whole == 0)

-- Much more than it can keep up with: at once
for _ = 1, 50 do
  picture(1)
end
for _ = 1, 30 do
  Memory.update()
end
assert(whole == 1 and textures == 3 * MB)

-- On the Vita pixels and sounds that somebody forgot to let go count as well, although they are no textures
local bytes, asked = 50 * MB, 0
package.preload["vita.memory"] = function()
  return function()
    asked = asked + 1
    return bytes, 0
  end
end
local function sound(mb)
  local p = newproxy(true)
  getmetatable(p).__gc = function() bytes = bytes - mb * MB end
  bytes = bytes + mb * MB
end
sound(30)
for _ = 1, 1000 do
  Memory.update()
end
assert(asked == 0 and bytes == 80 * MB, "nobody tells elsewhere")
love._os = "Vita"
for _ = 1, 100000 do
  Memory.update()
end
assert(whole == 1 and bytes == 50 * MB, "a little in each picture")
for _ = 1, 10 do
  sound(1)
end
for _ = 1, 10000 do
  Memory.update()
end
assert(bytes == 60 * MB, "not worth it yet")
sound(110)
for _ = 1, 30 do
  Memory.update()
end
assert(whole == 2 and bytes == 50 * MB, "at once where it gets tight")
bytes = 170 * MB -- needed, all of it
for _ = 1, 10000 do
  Memory.update()
end
assert(whole == 3, "but not again and again")
assert(#ballast == 100000)
print("cleanup ok")

-- Fonts take textures that nobody counts: who makes them tells
for _ = 1, 100000 do
  Memory.update()
end
local lost = picture(0)
getmetatable(lost).__gc = function() lost = "gone" end
local before = whole
lost = nil
Memory.note(5 * 12 * MB)
for _ = 1, 30 do
  Memory.update()
end
assert(whole == before + 1 and lost == "gone", "so many at once: the rest is cleaned up at once")
for _ = 1, 300 do
  Memory.update()
end
assert(whole == before + 1, "and counts no more")
