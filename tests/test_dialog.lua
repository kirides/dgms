-- Run: luajit tests/test_dialog.lua   Texts longer than the talk box go on on the next page.
package.path = "./?.lua;" .. package.path
require("tests.utf8stub")
local App = require("src.app")
local D = require("src.ui.dialog")
local before = App.fonts
local font = {
  getHeight = function() return 19 end,
  getWidth = function(_, s) return #s * 8 end,
  getWrap = function(_, s)
    local l = {}
    for line in (s .. "\n"):gmatch("(.-)\n") do
      l[#l + 1] = line
    end
    return 0, l
  end,
}
App.fonts = { talk = font }

local function show(d)
  for _ = 1, 2000 do
    if not d:typing() then return end
    d:tick()
  end
  error("types for ever")
end

local d = D.say("one\ntwo\nthree\nfour\nfive\nsix", "Somebody")
assert(d:part() == "one\ntwo\nthree\nfour" and d.length == 18)
assert(not d:pressed("primary") and not d:typing(), "the first press shows the page")
assert(not d:pressed("primary") and d:part() == "five\nsix" and d:typing(), "the next one turns it")
show(d)
assert(d:pressed("primary") == true, "and after the last page the talk goes on")
local c = D.choice({ "Yes", "No" }, d)
assert(c:part() == "five\nsix", "the question stays above a choice")

assert(D.say("one\ntwo\nthree\nfour\nfive"):part() == "one\ntwo\nthree", "the last page has two lines, not one")
d = D.say("one\ntwo\nthree\nfour")
show(d)
assert(d:pointer(1, 1) == true, "four lines are one page")
assert(D.say(""):part() == "")
App.fonts = nil
d = D.say("a\nb\nc\nd\ne")
show(d)
assert(d:pressed("primary") == true, "without letters it is one page")
App.fonts = before

-- what a line has too much goes to the next one, but not over the end of a sentence
do
  local f = {
    getWrap = function(_, s, w)
      local l, line = {}, nil
      for word in s:gmatch("%S+") do
        if line and #line + 1 + #word > w then
          l[#l + 1], line = line, nil
        end
        line = line and line .. " " .. word or word
      end
      l[#l + 1] = line or ""
      return 0, l
    end,
  }
  local function flow(s) return table.concat(D.flow(f, s, 10), "|") end
  assert(flow("ab cd\nef gh") == "ab cd|ef gh", "lines that fit stay")
  assert(flow("one two three\nfour") == "one two|three four")
  assert(flow("one two three.\nfour") == "one two|three.|four")
  assert(flow("one two three\n\nfour") == "one two|three||four")
  assert(flow("one two dark-\nblue") == "one two|dark-blue")
  assert(flow("one two three") == "one two|three")
end

-- in a balloon the letters are as large with one line as with many
do
  local function tall(h)
    return { getHeight = function() return h end }
  end
  App.fonts = { big = tall(21), talk = tall(16) }
  assert(D.letters(63) == App.fonts.big and D.letters(62) == App.fonts.talk and D.letters(10) == App.fonts.talk)
  App.fonts = before
end

-- the balloon of the game: beside the speaker, on the screen whatever its size
local B = require("src.ui.balloon")
for _, s in ipairs({ { 256, 192 }, { 320, 180 }, { 240, 240 }, { 432, 180 } }) do
  for x = 0, s[1], 20 do
    for y = 0, s[2], 20 do
      local X, Y, tail, up = B.place(x, y, 16, 32, s[1], s[2])
      assert(X >= 0 and X + 176 <= s[1] and Y >= 8 and Y + 56 <= s[2], "on the screen")
      assert(tail >= X + 8 and tail <= X + 176 and up == (y + 16 < Y))
    end
  end
  for k = 0, 5 do
    local X, Y = B.fixed(k, s[1], s[2])
    assert(X >= 0 and X + 176 <= s[1] and Y >= 0 and Y + 56 <= s[2])
  end
end
local x0, y0 = B.fixed(5, 256, 192)
assert(x0 == 72 and y0 == 128, "as in the table of the game")
print("dialog ok")
