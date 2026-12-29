-- Pauses in the log (src/slow.lua):  luajit tests/test_slow.lua
package.path = "./?.lua;" .. package.path
local now, said = 0, {}
love = { timer = { getTime = function() return now end } }
package.loaded["src.log"] = { info = function(_, text, ...) said[#said + 1] = text:format(...) end }
package.loaded["src.diskcache"] = { reading = 0, writing = 0 }
package.loaded["src.rom.romfile"] = { reading = 0 }
local Slow = require("src.slow")
local t = {}
function t.paint(n)
  now = now + 0.1
  if n > 1 then t.paint(n - 1) end
  return n, nil, "end"
end
Slow.watch(t, "paint", "painted")
Slow.watch(t, "missing")

Slow.begin()
Slow.lap("rules")
local a, b, c = t.paint(2)
assert(a == 2 and b == nil and c == "end", "all it returns comes back")
Slow.lap("drawing")
now = now + 0.05
package.loaded["src.diskcache"].reading = 0.03
Slow.begin()
assert(#said == 1 and said[1]:find("^250 ms: rules 0, drawing 200, rest 50%. painted 1x 200; .*read 30, "), said[1])
now = now + 0.1
Slow.begin()
assert(#said == 1, "not long enough")
now = now + 9
Slow.skip()
Slow.begin()
assert(#said == 1, "the game was out of sight")
function t.fail() error("no") end
Slow.watch(t, "fail")
assert(not pcall(t.fail))
now = now + 1
Slow.begin()
Slow.begin()
t.fail = nil
assert(#said == 2 and not said[2]:find("read 30"))

-- An import, long picture after long picture, leaves the lines of the game alone; and there is an end to those as well
local function pauses(n)
  for _ = 1, n do
    now = now + 1
    Slow.begin()
  end
end
pauses(500)
assert(#said == Slow.TITLE, #said)
require("src.app").content = {}
pauses(500)
assert(#said == Slow.TITLE + Slow.MOST + 1 and said[#said]:find("not written down"), #said)
print("ok")
