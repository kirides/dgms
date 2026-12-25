-- Editing a line of text: luajit tests/test_textedit.lua
package.path = "./?.lua;" .. package.path
local clip = ""
love = { system = { getClipboardText = function() return clip end, setClipboardText = function(s) clip = s end } }
local Edit = require("src.textedit")
local function is(e, text, cursor, chosen)
  local got = ("%s %d %s"):format(e.text, e.cursor, e:selected())
  local want = ("%s %d %s"):format(text, cursor, chosen or "")
  if got ~= want then error(got .. ", expected " .. want, 2) end
end
local function keys(e, ...)
  for _, k in ipairs({ ... }) do
    local key = k:match("[^+]+$")
    assert(e:key(key, k:find("ctrl", 1, true) ~= nil, k:find("shift", 1, true) ~= nil), k)
  end
end

-- Moving; a letter of several bytes is one step
local e = Edit.new("aäb")
is(e, "aäb", 4)
keys(e, "left", "left")
is(e, "aäb", 1)
keys(e, "backspace", "delete")
is(e, "b", 0)
keys(e, "left", "backspace", "end", "right", "delete")
is(e, "b", 1)
assert(not e:key("up") and not e:key("a", false) and not e:key("q", true))

-- Words
e = Edit.new("https://my.server/game")
keys(e, "ctrl+left")
is(e, "https://my.server/game", 18)
keys(e, "ctrl+shift+left")
is(e, "https://my.server/game", 11, "server/")
keys(e, "right")
is(e, "https://my.server/game", 18)
keys(e, "ctrl+backspace", "home", "ctrl+delete")
is(e, "://my.game", 0)

-- Selection and clipboard: what is typed or pasted takes its place, and a pasted line ends without a break
keys(e, "ctrl+a", "ctrl+c")
assert(clip == "://my.game")
clip = " C:\\x\r\n"
keys(e, "ctrl+v")
is(e, "C:\\x", 4)
keys(e, "shift+home", "ctrl+x")
is(e, "", 0)
assert(clip == "C:\\x")
keys(e, "shift+insert", "ctrl+z")
is(e, "", 0)
keys(e, "ctrl+z")
is(e, "C:\\x", 0, "C:\\x")
keys(e, "ctrl+z")
is(e, "://my.game", 10, "://my.game")
keys(e, "ctrl+y", "ctrl+shift+z")
is(e, "", 0)

-- Typing is undone in one go, up to where the cursor was moved
for c in ("one"):gmatch(".") do
  e:insert(c)
end
keys(e, "left")
e:insert("X")
e:insert("\n")
is(e, "onXe", 3)
keys(e, "ctrl+z")
is(e, "one", 2)
keys(e, "ctrl+z")
is(e, "", 0)
clip = "abc"
assert(not e:copy(true) and clip == "abc", "nothing to copy")

-- Mouse; every byte is 10 px wide
local function wide(s) return #s * 10 end
e = Edit.new("one two")
e:press(14, wide, 1)
is(e, "one two", 1)
e:drag(52, wide)
is(e, "one two", 5, "ne t")
e:press(52, wide, 3)
e:press(52, wide, 3.1)
is(e, "one two", 7, "two")
e:press(52, wide, 3.2)
is(e, "one two", 7, "one two")
e:press(900, wide, 9)
e:press(20, wide, 12, true)
is(e, "one two", 2, "e two")
e:press(-5, wide, 20)
is(e, "one two", 0)

-- The cursor stays in sight
assert(e:scroll(30, wide) == 0)
keys(e, "end")
assert(e:scroll(30, wide) == 40)
keys(e, "left")
assert(e:scroll(30, wide) == 40)
keys(e, "home")
assert(e:scroll(30, wide) == 0)
print("textedit ok")
