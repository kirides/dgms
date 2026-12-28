-- The question after a day on the farms and the sign "CALL!" on the farm view, with nobody living there, without a ROM:
-- luajit tests/test_farmcall.lua
package.path = "./?.lua;" .. package.path
require("tests.utf8stub")
love = {
  graphics = {},
  math = { random = math.random },
  filesystem = {},
  timer = {},
  audio = {},
  keyboard = {},
  joystick = {},
  image = {},
}
local App = require("src.app")
local Events = require("src.events")
local Field = require("src.scenes.field")
local FarmView = require("src.ui.farmview")
local Scenes = require("src.core.scenes")
local Settings = require("src.settings")
package.loaded["src.ui.dialog"].say = function() return {} end
package.loaded["src.ui.dialog"].choice = function(options) return { options = options } end
package.loaded["src.ui.farmpicture"].load = function() return nil end

App.content = {
  species = {},
  maps = { picture = function() end },
  game = { farm = { call = "report.call", day = 100, hungry = 1, rest = 0 } },
  farm = { goods = {}, types = { { food = 0, picture = { 7 } } }, needs = {}, foodByStage = {} },
}
App.state =
  { farms = { { type = 1, picture = 1 } }, farm = {}, party = {}, reserve = {}, goods = {}, flags = {}, items = {} }
package.loaded["src.farm"].day = function() return { digimon = {}, goods = {} } end
Settings.farm = true

local f = setmetatable({ farm = FarmView.new() }, Field)
f.events = setmetatable({ field = f, busy = false }, Events)
Scenes.stack = { f }
local function sign()
  for _ = 1, 2 do
    f.farm:step(false)
  end
  return f.farm.what
end
local function answer(i)
  f.events:asked() -- the words are read
  f.events:asked(i)
end

assert(not f:call() and sign() == 0, "no day has passed")
f:day()
assert(sign() == 1, "calls until there is an answer")
assert(f:call() and f.events.busy)
answer(1)
assert(sign() == 0 and not f:call() and #Scenes.stack == 1, "not today: it is quiet and does not ask again")
assert(App.farmReport, "it can still be read on the farm")

f:day()
assert(sign() == 1 and f:call())
answer(0)
assert(#Scenes.stack == 2 and sign() == 0, "read")
Scenes.stack = { f }
assert(not f:call())

f:day() -- a lost battle begins the field anew before the question
f = setmetatable({ farm = FarmView.new() }, Field)
f.events = setmetatable({ field = f, busy = false }, Events)
assert(sign() == 1 and f:call(), "still asks")
answer(1)

App.content.game.farm.call = nil -- Dawn and Dusk do not ask
f:day()
assert(not f:call())
print("ok")
