-- Saving the battery of the Vita: luajit tests/test_power.lua
package.path = "./?.lua;" .. package.path
local dark, full, sets = nil, nil, 0
love = { _os = "Vita", window = { setDisplaySleepEnabled = function(on) dark = on end } }
local Settings, Speed, Compiler = { sleep = true, saving = false, fps = 0 }, { now = 1 }, { playing = true }
package.loaded["src.settings"], package.loaded["src.speed"], package.loaded["src.compiler"] = Settings, Speed, Compiler
package.loaded["vita.power"] = {
  clocks = function(on)
    full, sets = on, sets + 1
  end,
  battery = function() return 80, 1500, false, 444, 222 end,
}
local P = require("src.power")
local function pass(seconds, held, scene, dt)
  for _ = 1, seconds / (dt or 0.02) do
    P.update(dt or 0.02, held, scene)
  end
end

-- The screen
pass(50)
assert(dark == nil, "awake while someone plays")
pass(15)
assert(dark == true)
P.used()
pass(1)
assert(dark == false, "a button keeps it awake again")
pass(100, true)
assert(dark == false, "a held stick counts")
pass(300, false, true)
assert(dark == false, "a scene may be watched")
pass(400, false, true)
assert(dark == true, "but not for ever")
Compiler.playing = false
pass(1)
assert(dark == false, "the launcher works by itself")
pass(100)
assert(dark == false)
Compiler.playing, Settings.sleep = true, false
pass(100)
assert(dark == false, "not with the setting off")

-- The clocks
assert(full == true and P.limit(0) == 0 and P.limit(120) == 120)
Settings.saving = true
assert(P.limit(0) == 30 and P.limit(60) == 30 and P.limit(20) == 20)
pass(1, false, false, 1 / 30)
assert(full == false)
local before = sets
pass(3, false, false, 1 / 30)
assert(sets - before <= 1, "not at each picture")
P.update(0.06)
assert(full == true, "a late picture brings full clocks")
pass(2, false, false, 1 / 30)
assert(full == true)
pass(2, false, false, 1 / 30)
assert(full == false)
P.update(0.06)
pass(5, false, false, 1 / 30)
assert(full == true, "longer when that was not enough")
pass(20, false, false, 1 / 30)
assert(full == false)
Speed.now = 3
P.update(1 / 30)
assert(full == true, "fast forward needs them")
Speed.now, Compiler.playing = 1, false
P.update(1 / 30)
assert(full == true and P.limit(60) == 60, "so does the launcher")
assert(P.battery() == 80)

-- Fewer pictures in fast forward, on any system
for _, on in ipairs({ true, false }) do
  P.on, Settings.saving, Settings.fastPictures = on, false, true
  Speed.now = 1
  assert(P.limit(0) == 0 and P.limit(60) == 60, "not at normal speed")
  Speed.now = 20
  assert(P.limit(0) == 30 and P.limit(60) == 30 and P.limit(20) == 20)
  Settings.fastPictures = false
  assert(P.limit(0) == 0 and P.limit(60) == 60, "off, nothing changes")
end
Settings.saving, Speed.now = true, 1

-- Engines without it, and other systems
P.on = false
assert(P.limit(60) == 60 and P.battery() == nil)
print("power tests passed")
