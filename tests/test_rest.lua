-- Going on after the phone has ended the game, on a file system in memory: luajit tests/test_rest.lua
package.path = "./?.lua;" .. package.path
require("src.lang") -- reads its words before there is an invented file system
local files = {}
love = {
  _os = "Android",
  filesystem = {
    getInfo = function(f) return files[f] and { type = "file" } or nil end,
    read = function(f) return files[f] end,
    write = function(f, s)
      files[f] = s
      return true
    end,
    remove = function(f)
      files[f] = nil
      return true
    end,
    load = function(f) return assert(loadstring(files[f])) end,
  },
}
local App = require("src.app")
local Scenes = require("src.core.scenes")
local Rest = require("src.rest")

local field = { map = {}, events = { busy = false }, x = 1 }
function field:remember()
  App.state.map, App.state.pos = 7, { self.x, 2 }
end
App.content = { game = { id = "dwds" }, slot = 3 }
App.state = { money = 5, party = {}, flags = { [2] = true } }
Scenes.stack = { field }

Rest.hide()
local r = Rest.take()
assert(r.game == "dwds" and r.slot == 3 and r.state.money == 5 and r.state.flags[2] and r.state.pos[1] == 1)
assert(next(files) == nil and Rest.take() == nil, "only once, and the slots stay as they are")

-- in the middle of a scene: the moment before it
field.x = 20
Rest.mark(field)
field.events.busy, field.x, App.state.money = true, 30, 99
Rest.hide()
r = Rest.take()
assert(r.state.money == 5 and r.state.pos[1] == 20 and not r.state.begin)

-- in a battle, too; and an arrival is done again, with what plays there
field.events.busy, App.state.money = false, 6
Rest.mark(field, { map = 9, trigger = 4 })
App.state.money, Scenes.stack[2] = 99, { enemies = {} }
Rest.hide()
r = Rest.take()
assert(r.state.money == 6 and r.state.begin.map == 9 and r.state.begin.trigger == 4)

-- a menu over the field is no hindrance; back in time or out to the launcher it is gone
Scenes.stack[2] = {}
Rest.hide()
assert(files["rest.lua"]:find("99"))
Rest.show()
assert(next(files) == nil)
Rest.hide()
Rest.drop()
assert(next(files) == nil)

files["rest.lua"] = "return {" -- cut off
assert(Rest.take() == nil and next(files) == nil)
App.content.demo = true
Rest.hide()
assert(next(files) == nil, "not for the demo")
print("ok")
