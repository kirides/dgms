-- The Gate Disk of Dawn and Dusk, without a ROM: luajit tests/test_gatedisk.lua
package.path = "./?.lua;" .. package.path
require("tests.utf8stub")
love = love
  or {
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
local Scenes = require("src.core.scenes")
local Bag = require("src.ui.bag").Bag

local function field(picture, busy)
  local f = setmetatable({ map = { info = { picture = picture } } }, Field)
  f.script = {
    stack = { 5 },
    pc = 1,
    resume = function(s)
      f.from = s.pc
      return { type = "wait", ticks = 1 }
    end,
  }
  f.events = setmetatable({ field = f, script = f.script, busy = busy or false }, Events)
  return f
end
App.content = {
  game = { gate = { at = 0xA96, towns = 0x35 } },
  items = { [7] = { name = "Gate Disk", category = "use", effect = "gate" } },
}
App.state = { items = { [7] = 2 }, party = {}, reserve = {} }

-- outside: one is used and the script goes on where it leads home
local f = field(0x35)
assert(f:canGate() and f:gate(7))
assert(App.state.items[7] == 1 and f.from == 0xA96 and #f.script.stack == 0 and f.events.busy)
assert(not f:canGate() and not f:gate(7) and App.state.items[7] == 1, "not while something plays")
-- in a town, during a scene, or without one nothing happens
for _, g in ipairs({ field(0x34), field(0x40, true) }) do
  assert(not g:canGate() and not g:gate(7) and App.state.items[7] == 1 and not g.from)
end
assert(not field(0x40):gate(8))

-- from the bag: asks first, back keeps it, in a town it says why
local function bag(at)
  local b = setmetatable(
    { who = 1, field = at, list = { current = function() return { id = 7, label = "Gate Disk" } end } },
    Bag
  )
  Scenes.stack = { at, {} }
  return b
end
f = field(0x40)
local b = bag(f)
b:pressed("primary")
assert(b.aiming and not f.from)
b:pressed("secondary")
assert(not b.aiming and App.state.items[7] == 1)
b:pressed("primary")
b:pressed("primary")
assert(f.from == 0xA96 and Scenes.top() == f and (App.state.items[7] or 0) == 0)
App.state.items[7] = 1
b = bag(field(0x10))
b:pressed("primary")
assert(not b.aiming and b.note and App.state.items[7] == 1)
-- World DS has no rule for its own: it does nothing
App.content.game.gate = nil
b = bag(field(0x40))
b:pressed("primary")
assert(not b.aiming and b.note)
print("ok")
