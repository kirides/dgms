-- The farm at the top right of the field: luajit tests/test_farmview.lua
package.path = "./?.lua;" .. package.path
require("tests.utf8stub")
local file
love = {
  graphics = {},
  math = { random = function(a, b) return b or a and 1 or 0.5 end },
  window = { getFullscreen = function() return false end },
  filesystem = { write = function(_, s) file = s end },
  keyboard = {},
  timer = {},
}
package.loaded["src.ui.layers"] = { prepare = function(m) return m end }
local App, U = require("src.app"), require("data.ui.field").farm
local m, other = { name = "Agumon", id = 1, farm = 1 }, { name = "Gabumon", id = 1, farm = 1 }
App.content = {
  species = { {} },
  game = { farm = {} },
  maps = { picture = function() return { w = 256, h = 192, layers = {} } end },
  farm = {
    types = { { picture = { 7 } } },
    goods = { [3] = { name = "Weights" } },
    maps = { [7] = { digimon = { { 40, 60 }, { 90, 60 } }, goods = { { 200, 120 } } } },
  },
}
App.state = { farms = {}, farm = { m, other }, goods = { { kind = 3, level = 1, farm = 1, place = 1 } } }
local V, Settings = require("src.ui.farmview"), require("src.settings")
local v = V.new()
local function run(n, quiet)
  for _ = 1, n do
    v:step(quiet)
  end
end

run(10)
assert(v.alpha == 0 and v:toggle() == false, "no farm")
App.state.farms[1] = { type = 1, picture = 1 }
run(10)
assert(v.alpha == 0, "off at first")

v:notify({ m = m, good = 3, outcome = 3, changes = { { what = "atk", from = 10, to = 12 } } })
run(5, true)
assert(v.alpha == 0, "not while a scene plays")
run(U.fade)
assert(v.alpha > 0.99 and v.deed.lines[1] == "Agumon: Weights" and v.deed.lines[2] == "ATK 10 > 12")
-- The sign goes at once, then the lines, only then something moves
assert(not v.sign and not v.done, "no sign while something happens")
while not v.done do
  assert(v.light == 0 or v.at == 0 or not v.at, "nothing begins before the lines are gone")
  run(1)
end
assert(v.actors[m].x > 190 and v.actors[other].x < 120, "went to the weights, the other one stayed near its place")
run(U.stay + U.fade + 5)
assert(v.alpha == 0 and not v.deed, "gone again")

assert(v:toggle() and Settings.farm and file:find("farm = true"))
run(U.fade + 40)
assert(v.alpha > 0.99)
assert(v.light == 1 and v.sign, "lines and sign are back")
do -- while a deed is shown or waits the clock of the farm stands; news without goods do not count
  local v = V.new()
  assert(not v:telling())
  v.queue = { { m = {}, lines = {} } }
  assert(not v:telling())
  v.queue[2] = { m = {}, good = 3 }
  assert(v:telling())
  v.actors = {}
  v.queue, v.deed = {}, { m = {}, good = 3 }
  assert(v:telling())
  v:put(true) -- the script needs the upper screen
  assert(v.away and not v:telling() and not v.deed)
  v:put(false)
  assert(not v.away)
  v.holds = 2 -- the scene of the original would still go on
  assert(v:telling())
  v:step(true)
  assert(v:telling())
  v:step(true)
  assert(not v:telling())
end

do -- another place shows another farm (Farm.visit); fading out the view keeps the one it has
  App.state.farms[2], App.state.shown = { type = 1, picture = 1 }, 2
  run(1)
  assert(v.i == 2, "follows the Digivice")
  run(U.patience, true)
  assert(v.alpha == 1, "a door is no scene")
  App.state.shown = 1
  run(3, true)
  assert(v.i == 2 and v.alpha < 1, "not while it goes")
  run(U.fade + 40)
  assert(v.i == 1 and v.alpha > 0.99)
  App.state.farms[2], App.state.shown = nil, nil
end
do -- the sign calls until the report of the day has been read
  App.farmReport = { unread = true }
  run(1)
  assert(v.what == 1 and v.sign == 0)
  run(3)
  assert(v.sign == 3)
  App.farmReport.unread = nil
  run(1)
  assert(v.what == 0 and v.sign == 0)
  App.farmReport = nil
end
v:toggle()
run(U.fade + 1)
assert(v.alpha == 0 and not Settings.farm)
Settings.farmEvents = false
v:notify({ m = m, lines = { "x" } })
run(5)
assert(v.alpha == 0, "events turned off")
do -- the button goes through minimap, farm and neither
  local function press(farm, minimap)
    assert(v:turn())
    assert(Settings.farm == farm and Settings.minimap == minimap, tostring(Settings.farm) .. " " .. Settings.minimap)
  end
  assert(Settings.minimap == "on" and not Settings.farm)
  press(true, "on")
  press(false, "swipe")
  press(false, "on")
  v.deed = { m = m }
  press(false, "on") -- a farm that came by itself only goes
  assert(not v.deed)
  Settings.minimap = "off"
  press(true, "off")
  press(false, "off")
  Settings.minimap = "on"
  local farms = App.state.farms
  App.state.farms = {}
  press(false, "swipe") -- without a farm it is left out
  press(false, "on")
  Settings.minimap = "off"
  assert(v:turn() == false)
  App.state.farms, Settings.minimap = farms, "on"
end
do -- the box with the result comes in from the left within 8 steps, stays and leaves to the right
  local Farmview = require("src.ui.farmview")
  assert(Farmview.slide(0) == -256 and Farmview.slide(4) == -128 and Farmview.slide(8) == 0)
  assert(Farmview.slide(U.stay - 8) == 0 and Farmview.slide(U.stay - 4) == 128 and Farmview.slide(U.stay) == 256)
end
do -- where the C++ is there the view waits until src/ahead.lua has made all of it, and is not made twice
  local Native, Ahead, Picture = require("src.native"), require("src.ahead"), require("src.ui.farmpicture")
  package.loaded["src.memory"].spare = function() return true end
  love.timer.getTime = os.clock
  local loads, freed, load, free = 0, 0, Picture.load, Picture.free
  Picture.load = function(n)
    loads = loads + 1
    Native.pause()
    return load(n)
  end
  Picture.free = function() freed = freed + 1 end
  Native.there, Settings.farm = true, true
  App.content.farm.goods[3].levels = { { sprites = {} } }
  local w = V.new()
  w:step()
  assert(w.alpha == 0 and loads == 0)
  for _ = 1, 40 do
    Ahead.step()
    w:step()
  end
  assert(w.alpha > 0 and loads == 1 and w.map and not w.work, "made once, and seen")
  w = V.new() -- switched off while it is made, and after it
  for steps = 1, 40 do
    for _ = 1, steps do
      Settings.farm = true
      w:step()
      if w.alpha > 0 then break end
      Ahead.step()
    end
    Settings.farm = false
    for _ = 1, 60 do
      w:step()
    end
    assert(w.alpha == 0 and not w.work and not w.map)
  end
  assert(freed > 0)
  Native.there, Picture.load, Picture.free = false, load, free
end
do -- a tap while a scene plays ends it; the view that fades out draws nothing of it, and a second tap begins afresh
  Settings.farmEvents = true
  App.content.game.farm.day = 100
  App.content.farm.goods[3].levels = { { sprites = {} } }
  local script = { resume = function() return { type = "say", text = "Found something!", slot = 100 } end }
  App.content.farm.scene = function() return script, script end
  App.fonts = { small = { getWrap = function(_, text) return 0, { text } end } }
  package.loaded["src.ui.layers"].turn = function() end
  love.graphics.getDPIScale = function() return 1 end
  setmetatable(love.graphics, {
    __index = function()
      return function()
        return { setFilter = function() end }
      end
    end,
  })
  for taps = 1, 2 do
    v:notify({ m = m, good = 3, outcome = 3, changes = {} })
    v:notify({ m = other, good = 3, outcome = 3, changes = {} })
    while not (v.stage and v.stage.text) do
      run(1)
    end
    v:draw()
    assert(v:toggle() and not Settings.farm)
    v:draw()
    assert(not v.stage and not v.done and #v.queue == 0)
    run(3)
    v:draw()
    if taps == 2 then v:toggle() end
    run(U.never + U.stay + 5)
    assert(v.alpha == taps - 1)
    if taps == 2 then v:toggle() end
    run(U.fade + 5)
    assert(v.alpha == 0 and not Settings.farm)
  end
end
print("farm view tests passed")
