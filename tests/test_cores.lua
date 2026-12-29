-- The thread of the game stays on the faster cores of a phone while a game is played:  luajit tests/test_cores.lua
package.path = "./?.lua;" .. package.path
local woken, asked = 0, {}
package.loaded["src.native"] = { wake = function() woken = woken + 1 end }
package.loaded["src.log"] = { info = function() end }
local Compiler = { playing = false }
package.loaded["src.compiler"] = Compiler
love = { _os = "Android" }
local C = require("src.cores")

local function faster(...)
  local speeds = { ... }
  local mask = C.faster(function(i) return speeds[i + 1] end)
  return mask and { mask:byte(1, #mask) }
end
local four = faster(300, 300, 300, 300, 1024, 1024, 1024, 1024)
assert(#four == 8 and four[1] == 0xF0 and four[2] == 0, "four slow, four fast")
assert(faster(250, 250, 700, 700, 700, 700, 1024)[1] == 0x7C, "all but the slowest kind")
assert(faster(1024, 1024, 300, 300)[1] == 3, "the fast ones come first")
local ten = faster(1, 1, 1, 1, 1, 1, 1, 1, 2, 2)
assert(ten[1] == 0 and ten[2] == 3, "more than eight")
assert(not faster(5, 5, 5, 5) and not faster(), "all alike, or nobody knows")
assert(not faster(1, 1, 1, 2), "one alone would have to do everything")

local FAST, ALL = "\240\0\0\0\0\0\0\0", ("\255"):rep(8)
C.use(function(which)
  asked[#asked + 1] = which
  return true
end, FAST)
C.update(0)
assert(#asked == 0, "the launcher stays where it is")
Compiler.playing = true
C.update(0)
assert(#asked == 1 and asked[1] == FAST and woken == 1, "a game begins; the other threads began before")
for _ = 1, C.EVERY do
  C.update(60)
end
assert(#asked == 1)
C.update(60)
assert(#asked == 2 and asked[2] == FAST and woken == 1, "again from time to time: Android forgets it")
C.update(30)
assert(#asked == 3 and asked[3] == ALL, "30 pictures per second: any core will do")
C.update(30)
assert(#asked == 3)
C.update(0)
Compiler.playing = false
C.update(0)
assert(#asked == 5 and asked[4] == FAST and asked[5] == ALL, "back in the launcher")
C.use(function() error("nothing to set") end, false)
Compiler.playing = true
C.update(0)
C.on = false
C.use(function() error("only on Android") end, FAST)
C.update(0)
print("ok")
