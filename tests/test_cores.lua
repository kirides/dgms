-- The thread of the game stays on the faster cores of a phone while a game is played:  luajit tests/test_cores.lua
package.path = "./?.lua;" .. package.path
local woken, asked = 0, {}
package.loaded["src.native"] = { wake = function() woken = woken + 1 end }
package.loaded["src.log"] = { info = function() end }
local Compiler, Settings, Speed = { playing = false }, { saving = false }, { now = 1 }
package.loaded["src.compiler"], package.loaded["src.settings"], package.loaded["src.speed"] = Compiler, Settings, Speed
love = { _os = "Android" }
local C = require("src.cores")

local function faster(...)
  local speeds = { ... }
  local mask, others = C.faster(function(i) return speeds[i + 1] end)
  return mask and { mask:byte(1, #mask) }, others and { others:byte(1, #others) }
end
local four, slow = faster(300, 300, 300, 300, 1024, 1024, 1024, 1024)
assert(#four == 8 and four[1] == 0xF0 and four[2] == 0, "four slow, four fast")
assert(#slow == 8 and slow[1] == 0x0F and slow[2] == 0)
assert(faster(250, 250, 700, 700, 700, 700, 1024)[1] == 0x7C, "all but the slowest kind")
assert(faster(1024, 1024, 300, 300)[1] == 3, "the fast ones come first")
local ten = faster(1, 1, 1, 1, 1, 1, 1, 1, 2, 2)
assert(ten[1] == 0 and ten[2] == 3, "more than eight")
assert(not faster(5, 5, 5, 5) and not faster(), "all alike, or nobody knows")
assert(not faster(1, 1, 1, 2), "one alone would have to do everything")

local FAST, SLOW, ALL = "\240\0\0\0\0\0\0\0", "\15\0\0\0\0\0\0\0", ("\255"):rep(8)
C.use(function(which)
  asked[#asked + 1] = which
  return true
end, FAST)
C.update(0, 1 / 60)
assert(#asked == 0, "the launcher stays where it is")
Compiler.playing = true
C.update(0, 1 / 60)
assert(#asked == 1 and asked[1] == FAST and woken == 1, "a game begins; the other threads began before")
for _ = 1, C.EVERY do
  C.update(60, 1 / 60)
end
assert(#asked == 1)
C.update(60, 1 / 60)
assert(#asked == 2 and asked[2] == FAST and woken == 1, "again from time to time: Android forgets it")
C.update(30, 1 / 60)
assert(#asked == 3 and asked[3] == ALL, "30 pictures per second: any core will do")
C.update(30, 1 / 60)
assert(#asked == 3)
C.update(0, 1 / 60)
Compiler.playing = false
C.update(0, 1 / 60)
assert(#asked == 5 and asked[4] == FAST and asked[5] == ALL, "back in the launcher")

-- The battery saver: the slow ones, unless pictures keep coming late
Settings.saving, Compiler.playing, asked = true, true, {}
C.use(function(which)
  asked[#asked + 1] = which
  return true
end, FAST, SLOW)
local GOOD, BAD = 1 / 60, 1 / 30
local function pass(n, dt)
  for _ = 1, n do
    C.update(0, dt)
  end
  return asked[#asked]
end
assert(pass(1, GOOD) == SLOW)
assert(pass(1, 0.5) == SLOW, "one pause is no reason")
for _ = 1, 100 do
  assert(pass(1, BAD) == SLOW and pass(5, GOOD) == SLOW, "nor is one now and then")
end
assert(pass(C.MANY + 1, BAD) == FAST, "many are")
assert(pass(60 * (C.HELP - 1), GOOD) == FAST and pass(120, GOOD) == SLOW, "for a while")
assert(pass(C.MANY + 1, BAD) == FAST)
assert(pass(60 * (2 * C.HELP - 1), GOOD) == FAST and pass(120, GOOD) == SLOW, "longer when it comes again")
Speed.now = 3
assert(pass(1, GOOD) == FAST, "fast forward")
Speed.now = 1
assert(pass(1, GOOD) == SLOW)
C.update(30, GOOD)
assert(asked[#asked] == SLOW, "with a limit as well")
Compiler.playing = false
assert(pass(1, GOOD) == ALL)
Settings.saving = false

C.use(function() error("nothing to set") end, false)
Compiler.playing = true
C.update(0, 1 / 60)
C.on = false
C.use(function() error("only on Android") end, FAST)
C.update(0, 1 / 60)
print("ok")
