-- Rank, tamer points and what scripts ask about the player, with invented numbers: luajit tests/test_progress.lua
package.path = "./?.lua;" .. package.path
local Bytes = require("src.rom.bytes")
local Script = require("src.rom.mapscript")
local St, Items = require("src.state"), require("src.items")
local function w(...)
  local o = {}
  for _, v in ipairs({ ... }) do
    v = v % 65536
    o[#o + 1] = string.char(v % 256, math.floor(v / 256))
  end
  return table.concat(o)
end

local content = {
  count = 2,
  species = {},
  game = {
    id = "x",
    starters = {},
    quests = { count = 0, flags = {}, progress = {}, stages = { { 1, 5 }, { 9, 2 } } },
    progress = { tiers = { [0] = 0, 50, 200 }, rankFlags = { 7, 8, 9 } },
  },
}
for i = 0, 1 do
  content.species[i] = { id = i, name = "s" .. i, evolutions = {} }
end
local s = {
  party = { { id = 0 }, { id = 1 } },
  reserve = {},
  farm = { { id = 0 } },
  scan = { [1] = 40 },
  flags = {},
  vars = {},
  items = {},
}
local function count(what, of) return St.count(s, content, what, of) end
assert(
  count("tier") == 0
    and count("points") == 0
    and count("all") == 3
    and count("farm") == 1
    and count("scan", 1) == 40
    and count("scan", 0) == 0
)
Items.points(s, 49)
assert(count("tier") == 0)
Items.points(s, 1)
assert(count("tier") == 1)
Items.points(s, 9999999)
assert(s.points == 999999 and count("tier") == 2)
Items.points(s, -9999999)
assert(s.points == 0)
assert(count("stage", 3) == 2 and count("stage", 5) == 2 and count("stage", 2) == 1, "stage 5 counts as 3")

-- 0x162 has three words only when it asks for scan data
local ops = {
  [0x162] = 3,
  [0x10A] = 1,
  [0x10B] = 0,
  [0x156] = 2,
  [0x157] = 3,
  [0x160] = 1,
  [0x167] = 1,
  [0x107] = 2,
  [0x09] = 1,
  [0x18] = 0,
  [0xF2] = 3,
}
local code = w(0x10A, 60)
  .. w(0x162, 1, 0)
  .. w(0x162, 3, 1, 1)
  .. w(0x162, 0, 2)
  .. w(0x10B)
  .. w(0x107, 4, 1)
  .. w(0x09, 20)
  .. w(0x156, 1, 60)
  .. w(0x162, 3, 3, 1)
  .. w(0x157, 5, 5, 3)
  .. w(0x09, 21)
  .. w(0x160, 5)
  .. w(0x167, 3)
  .. w(0x09, 22)
  .. w(0xF2, 0, 4, 5)
  .. w(0x18)
local given
local host = {
  points = function(_, n) Items.points(s, n) end,
  promote = function()
    s.rank = (s.rank or 0) + 1
    return s.rank
  end,
  scan = function(_, id, n) s.scan[id] = s.scan[id] + n end,
  goods = function(_, kind, level)
    given = kind .. "/" .. level
    return "Pot"
  end,
  count = function(_, what, of) return what == "goodsRoom" and 0 or count(what, of) end,
  at = function() return 12.5, 30 end,
}
local vm = Script.new({
  code = Bytes.new(code),
  ops = ops,
  start = 0,
  mapOf = function() end,
  flags = s.flags,
  vars = s.vars,
  items = s.items,
  rank = 0,
  host = host,
})
assert(vm:resume().type == "stop")
assert(
  s.points == 60
    and vm.locals[0] == 1
    and vm.locals[1] == 40
    and vm.locals[2] == 1
    and vm.locals[3] == 100
    and s.rank == 1
)
assert(s.flags[20], "the new rank counts at once")
assert(not s.flags[21], "only two of that stage")
assert(not s.flags[22], "no room for goods")
assert(given == "1/3" and vm.inserts[0] == "Pot" and vm.locals[4] == 12 and vm.locals[5] == 30)

-- a save from before the scripts could raise the rank
love = {
  filesystem = {
    getInfo = function() return true end,
    load = function()
      return (loadstring or load)(
        "return { party = { { id = 0, level = 5, exp = 0, hp = 1 } }, scan = {}, flags = { [7] = true, [8] = true }, rank = 0 }"
      )
    end,
  },
}
assert(St.load(content).rank == 2)

-- the Farm Gate: the script waits until the player comes back
vm = Script.new({
  code = Bytes.new(w(0xE2) .. w(0x09, 23) .. w(0x18)),
  ops = { [0xE2] = 0, [0x09] = 1, [0x18] = 0 },
  start = 0,
  mapOf = function() end,
  flags = s.flags,
  vars = {},
  items = {},
  host = {},
})
local q = vm:resume()
assert(q.type == "mode" and q.farm and not s.flags[23])
vm:resume()
assert(s.flags[23])
print("progress tests passed")
