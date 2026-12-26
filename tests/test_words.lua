-- Outlined words as one object of LÖVE (src/core/words.lua) with a love.graphics that only writes down where letters are
-- drawn: an object has them at the same px as single letters, and is only made for what stays the same
--   luajit tests/test_words.lua
package.path = "./?.lua;" .. package.path
local floor = math.floor
local scale, ox, oy, turned, stack = 1, 0, 0, false, {}
local letters, objects, asked = {}, 0, 0
local lg = {}
for _, name in ipairs({ "setColor", "setFont", "setCanvas", "present", "draw", "printf", "reset", "rectangle" }) do
  lg[name] = function() end
end
local function letter(x, y) letters[#letters + 1] = ("%d,%d"):format(floor(x + 0.5), floor(y + 0.5)) end
local function realPoint(x, y)
  if turned then return -y * scale + ox, x * scale + oy end
  return x * scale + ox, y * scale + oy
end
function lg.transformPoint(x, y)
  asked = asked + 1
  return realPoint(x, y)
end
function lg.inverseTransformPoint(x, y)
  if turned then return (y - oy) / scale, -(x - ox) / scale end
  return (x - ox) / scale, (y - oy) / scale
end
function lg.scale(k) scale = scale * k end
function lg.translate(x, y)
  ox, oy = ox + x * scale, oy + y * scale
end
function lg.rotate() turned = true end
function lg.origin()
  scale, ox, oy, turned = 1, 0, 0, false
end
function lg.push() stack[#stack + 1] = { scale, ox, oy, turned } end
function lg.pop()
  local s = table.remove(stack)
  scale, ox, oy, turned = s[1], s[2], s[3], s[4]
end
function lg.print(_, x, y) letter(realPoint(x, y)) end
local draws = 0
function lg.draw(it, x, y)
  draws = draws + 1
  for _, at in ipairs(it.at) do
    letter(realPoint(x + at[1], y + at[2]))
  end
end
function lg.newText()
  objects = objects + 1
  return {
    at = {},
    add = function(self, _, x, y) self.at[#self.at + 1] = { x, y } end,
    release = function(self)
      assert(self.at, "freed once")
      objects, self.at = objects - 1, nil
    end,
  }
end
love = { graphics = lg, math = {} }
local Batch = require("src.core.batch")
local Words = require("src.core.words")
Batch.grouped = false
Batch.install()

local font, RING = {}, { -1.2, 0, 0, -1.2, 1.2, 0, 0, 1.2, -0.85, -0.85, 0.85, 0.85, -0.85, 0.85, 0.85, -0.85 }
local EDGE, WHITE = { 0, 0, 0, 0.8 }, { 1, 1, 1 }
local function word(text, x, y, strong) Batch.outlined(text, x, y, RING, 1.2, EDGE, 1, font, WHITE, strong) end
-- Where the letters of a picture are
local function picture(paint)
  letters = {}
  lg.origin()
  Batch.begin()
  paint()
  Batch.finish()
  lg.present()
  return table.concat(letters, " ")
end

-- The same px as letter by letter, at whole and uneven scales, also where the scale changes between two words
for _, k in ipairs({ 1, 1.25, 1.5, 2, 2.3, 3 }) do
  local function paint()
    lg.scale(k)
    word("one", 10, 20)
    word("one", 10.3, 20.6)
    lg.push()
    lg.scale(2)
    word("one", 10, 20)
    lg.pop()
    lg.translate(3, 4)
    word("one", 10, 20)
  end
  local first, had = picture(paint), objects
  local second = picture(paint)
  assert(objects > had, "made in the second picture")
  assert(picture(paint) == second and picture(paint) == second, "and later")
  assert(#letters == 4 * 9 and first == second, ("scale %g:\n%s\n%s"):format(k, first, second))
  Words.clear()
  assert(objects == 0 and Words.count == 0 and Words.bytes == 0, "all freed")
end

-- One question about the scale is enough for many words
local function many()
  for i = 1, 20 do
    word("word" .. i, 10, 20 * i)
  end
end
picture(many)
picture(many)
picture(many)
asked, draws = 0, 0
local all = picture(many)
assert(asked == 3 + 20 and draws == 1, "one question for each word, one draw call for all of them")
picture(function()
  many()
  lg.rectangle("fill", 0, 0, 1, 1)
  word("word1", 10, 20)
end)
assert(#letters == 21 * 9 and table.concat(letters, " ", 1, 20 * 9) == all)
for _ = 1, 2 * Words.LONG + 2 do
  draws = 0
  picture(many)
end
assert(objects == 1 and draws == 1, "those that are not drawn alone any more go: " .. objects)
picture(function() word("word3", 10, 60) end)
assert(objects == 2 and #letters == 9, "and come back")

-- What fades, slides or counts gets none, and is still drawn; nor does what is turned
Words.clear()
for i = 1, 50 do
  picture(function()
    word("fades", 10, 20, i / 50)
    word("count " .. i, 10, 40)
    lg.scale(1 + i / 100)
    word("grows", 10, 60)
    lg.origin()
    lg.rotate(1)
    word("turned", 10, 60)
  end)
  assert(objects == 0 and #letters == 4 * 9)
end

-- Never more than the limit, and what stays on the screen keeps its object
local limit = Words.LIMIT
Words.LIMIT = 200 * 9 * 100 -- a hundred letters
for i = 1, 400 do
  picture(function()
    word("stays here", 10, 20)
    word(("page %d"):format(floor(i / 4)), 10, 40)
  end)
  assert(Words.bytes <= Words.LIMIT and #letters == 2 * 9)
  if i > 2 then assert(objects >= 1 and objects <= 20) end
end
Words.LIMIT = limit
for _ = 1, 2 * Words.LONG + 1 do
  picture(function() end)
end
assert(objects == 0, "what is not seen any more goes")

-- Without such objects (the browser) all is as before
Words.there = false
picture(many)
picture(many)
assert(objects == 0 and #letters == 20 * 9)
print("words ok")
