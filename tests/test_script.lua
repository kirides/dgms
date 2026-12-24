-- Map script interpreter on an invented script: luajit tests/test_script.lua
package.path = "./?.lua;" .. package.path
require("tests.utf8stub")
local Bytes = require("src.rom.bytes")
local Script = require("src.rom.mapscript")
local function w(...)
  local o = {}
  for _, v in ipairs({ ... }) do
    v = v % 65536
    o[#o + 1] = string.char(v % 256, math.floor(v / 256))
  end
  return table.concat(o)
end
local ops = {
  [0x00] = 0,
  [0x02] = 2,
  [0x03] = 0,
  [0x05] = 1,
  [0x06] = 2,
  [0x07] = 1,
  [0x09] = 1,
  [0x25] = 7,
  [0x27] = 0,
  [0x32] = 3,
  [0x39] = 3,
  [0x45] = 5,
  [0x47] = 1,
  [0xA9] = 2,
  [0xAB] = 0,
  [0xAD] = 3,
  [0xC1] = 4,
  [0xC3] = 1,
  [0xC9] = 0,
  [0xE4] = 1,
  [0xE5] = 1,
  [0xE6] = 1,
  [0xE9] = 5,
}

-- Builds the script piece by piece; `at` gives the current offset in bytes.
local parts, size = {}, 0
local function add(...)
  local s = w(...)
  parts[#parts + 1] = s
  size = size + #s
end
add(0x25, 9, 40, 50, 0, 0x100, 0, 4) -- place sprite 9 in slot 4
add(0x27)
local loop = size
add(0x32, 44, 2, 104) -- spoken to slot 4?
add(0xA9, 3, 4, 0xAD, 7, 1000, 0xFFFF, 0xAB)
add(0xC1, 3, 8, 9, 3)
add(0x32, 7, 10, 0, 0x09, 5, 0xC3, 2) -- first answer: set flag 5, get item 2
add(0xE9, 0xFFFF, 11, 0xFFFF, 12, 0xFFFF, 0xE6, 0x18, 0xC9)
add(0xE5, 3, 0x09, 6) -- lost: set flag 6
add(0x06, 6, 0x8006) -- flag 6 set (bit 15): go to the other place
add(0x39, 0, 0, 3)
add(0x00, 0)
parts[#parts] = w(0x00, (size - 2 - loop) / 2) -- back to the start of the loop
local code = table.concat(parts)

local function start(flags)
  local log = {}
  local env
  env = {
    code = Bytes.new(code),
    ops = ops,
    start = 0,
    mapOf = function(p) return p == 0 and 7 or nil end,
    flags = flags,
    vars = {},
    items = {},
    names = function(i) return "P" .. i end,
    itemName = function(i) return "I" .. i end,
    text = function(f, i) return f .. ":" .. i end,
    host = {
      place = function(_, slot, o) log[#log + 1] = slot .. "/" .. o.sprite end,
      item = function(_, id, name)
        env.items[id] = (env.items[id] or 0) + 1
        log[#log + 1] = name
      end,
    },
  }
  return Script.new(env), env, log
end

-- answers waits until the script wants something else
local function go(s, a)
  local q = s:resume(a)
  while q.type == "wait" do
    q = s:resume()
  end
  return q
end

local s, env, log = start({})
assert(go(s).type == "idle" and log[1] == "4/9", "set up")
assert(go(s, 3).type == "idle", "an event nobody handles")
local q = go(s, 104)
assert(q.type == "say" and q.text == "3:7" and q.name == "P1000" and q.slot == 4, "talk")
q = go(s, true)
assert(q.type == "choice" and q.options[2] == "3:9", "choice")
q = go(s, 0)
assert(env.flags[5] and env.items[2] == 1 and log[2] == "I2", "first answer")
assert(
  q.type == "battle" and #q.members == 2 and q.members[2] == 12 and q.places[2] == 4,
  "fixed battle keeps its gaps"
)
assert(q.noReserve and q.noItems and not q.noReward, "rules of the arena")
assert(go(s, "win").type == "idle" and not env.flags[6], "won")
go(s, 104)
go(s, true)
q = go(s, 1)
q = go(s, "lose")
assert(env.flags[6] and q.type == "map" and q.map == 7 and q.trigger == 3, "lost, then sent away")

-- Local variables: 0x15 sets number 5, 0x8006 reads it (0x8001 is number 0)
do
  local got
  local e2 = {
    code = Bytes.new(w(0x15, 5, 52, 0x15, 6, 1, 0xC3, 0x8006, 0x27, 0x00, 0)),
    ops = setmetatable({ [0x15] = 2 }, { __index = ops }),
    start = 0,
    mapOf = function() end,
    flags = {},
    vars = {},
    items = {},
    names = function() end,
    itemName = function(i) return "I" .. i end,
    text = function() return "" end,
    host = { item = function(_, id) got = id end },
  }
  Script.new(e2):resume()
  assert(got == 52, "0x8006 is local 5")
end

-- Side scripts, routes and the bubbles over heads
do
  local ops2 = setmetatable({
    [0x18] = 0,
    [0x93] = 3,
    [0x94] = 1,
    [0xCF] = 2,
    [0x4D] = 3,
    [0x51] = 0,
    [0x53] = 4,
    [0x59] = 1,
    [0x5B] = 1,
    [0x57] = 0,
    [0x8B] = 2,
    [0x87] = 3,
    [0x110] = 0,
    [0x15] = 2,
    [0x16] = 3,
  }, { __index = ops })
  -- 0: start the side script at 24 as number 1, wait 2 ticks, wait for it, set flag 1, stop. 24: wait 3, talk, set flag
  -- 2, end.
  local main = w(0x93, 24, 0, 1, 0x05, 2, 0x94, 1, 0x09, 1, 0x18, 0)
  local side = w(0x05, 3, 0xA9, 3, 4, 0xAD, 7, 0xFFFF, 0, 0x09, 2, 0x00, 0)
  local function run(code, parallel, host)
    local e = {
      code = Bytes.new(code),
      ops = ops2,
      start = 0,
      mapOf = function() end,
      flags = {},
      vars = {},
      items = {},
      names = function() end,
      text = function(f, i) return f .. ":" .. i end,
      host = host or {},
    }
    local r = Script.new(e)
    r.parallel = parallel
    return r, e
  end
  local r, e = run(main .. side, true)
  local request, said, ticks = r:resume(), 0, 0
  while request.type ~= "stop" do
    ticks = ticks + 1
    assert(ticks < 30, "does not end")
    r:tick(function() return true end)
    if request.type == "say" then
      said = said + 1
      assert(request.text == "3:7" and not e.flags[2])
      request = r:resume(true)
    elseif request.ticks > 1 then
      request.ticks = request.ticks - 1
    else
      request = r:resume()
    end
  end
  assert(said == 1 and e.flags[1] and e.flags[2], "the side script talks through the one that waits for it")
  r, e = run(main .. side, false)
  local kinds = {}
  repeat
    request = r:resume(true)
    kinds[#kinds + 1] = request.type
  until request.type == "stop"
  assert(
    table.concat(kinds, " ") == "wait wait say stop" and e.flags[1] and e.flags[2],
    "without a ticking host it runs in place"
  )

  local route, emote
  r = run(w(0x4D, 5, -1, 0, 0x5B, 12, 0x53, 1, 256, 272, 1, 0x57, 0x59, 30, 0x51, 0xCF, 2, 5, 0x18), true, {
    route = function(_, slot, forever, steps) route = { slot, forever, steps } end,
    emote = function(_, slot, n) emote = slot .. "/" .. n end,
  })
  request = r:resume()
  assert(route[1] == 5 and route[2] and #route[3] == 3, "route")
  assert(
    route[3][1].dir == 12 and route[3][2].x == 256 and route[3][2].straight and route[3][3].ticks == 30,
    "steps of the route"
  )
  assert(emote == "5/2" and request.type == "wait" and request.ticks == 70, "bubble")
  -- Depth of a person and the colour behind the map
  local seen
  run(w(0x8B, 3, 60, 0x87, 17, 31, 26, 0x18), true, {
    depth = function(_, slot, n) seen = slot .. ":" .. n end,
    backdrop = function(_, red, green, blue)
      seen = seen .. " " .. (red > 0 and green > red and blue > 0 and "colour" or "")
    end,
  }):resume()
  assert(seen == "3:1 colour", "depth and backdrop")

  -- The travel gate lists the open areas; the last one needs one flag more
  local function gate(flags, answer)
    r, e = run(w(0x110, 0x18), true)
    e.flags, e.gates =
      flags,
      { flags = 100, seen = 200, count = 3, last = { 50 }, names = { [0] = "A", "B", "C" }, new = "*", back = "Back" }
    request = r:resume()
    local rows = table.concat(request.options, " ")
    r:resume(answer)
    return rows, e.vars[0x1A]
  end
  local flags = { [101] = true, [102] = true }
  local rows, area = gate(flags, 0)
  assert(rows == "B* Back" and area == 2 and flags[201], "one area")
  flags[50] = true
  rows, area = gate(flags, 2)
  assert(rows == "B C* Back" and area == 9999 and not flags[202], "going back")
  local a = request.areas
  assert(
    #a == 2 and a[1].k == 1 and a[1].name == "B" and not a[1].new and a[2].k == 2 and a[2].new,
    "pictures of the areas"
  )

  -- From place to place the local variables stay: a side entrance (local 7 = 1) starts another scene than the front
  -- door.
  do
    local App, Events = require("src.app"), require("src.events")
    local old, env = App.content, nil
    local code = { w(0x15, 7, 1, 0x39, 0, 0, 5), w(0x16, 5, 7, 1, 0x09, 0x24C, 0x18) }
    App.content = {
      game = {},
      maps = {
        script = function(i)
          local vm
          vm, env = run(code[i], true)
          env.mapOf = function() return 2 end
          return vm
        end,
      },
    }
    local went
    local first = Events.new({ arrive = function(_, _, trigger) went = trigger end }, 1)
    first:go()
    assert(went == 5, "goes to the next place")
    Events.new({}, 2, first):go()
    assert(env.flags[0x24C], "the scene of the side entrance")
    Events.new({}, 2):go()
    assert(not env.flags[0x24C], "a fresh start knows nothing")

    -- A scene may go dark right before its battle; afterwards it is seen again though the script does not say so (the
    -- end of World DS).
    local Scenes, name = require("src.core.scenes"), "src.scenes.battle"
    local push, before, over = Scenes.push, package.loaded[name], nil
    package.loaded[name] = {
      new = function(_, done)
        over = done
        return {}
      end,
    }
    Scenes.push = function() end
    local e = Events.new({ fought = function() end, battlefield = function() end }, 2)
    e:fade(true)
    e:battle({ members = {}, places = {} })
    assert(e.darkTo == 1)
    over(true)
    assert(e.darkTo == 0 and e.result == "win")
    Scenes.push, package.loaded[name] = push, before
    App.content = old
  end
end
print("script tests passed")
