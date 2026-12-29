-- What is made before the player gets there (src/ahead.lua, src/places.lua):  luajit tests/test_ahead.lua
package.path = "./?.lua;" .. package.path
local now = 0
love = { timer = { getTime = function()
  now = now + 0.0015
  return now
end } }
local alive = 0
local function image(w, h)
  alive = alive + 1
  local i = {}
  function i.getDimensions() return w, h end
  function i.release()
    assert(not i.gone, "freed twice")
    i.gone, alive = true, alive - 1
  end
  return i
end
local settings, disk = { places = 3 }, true
package.loaded["src.settings"] = settings
package.loaded["src.log"] = { info = function(_, _, why) error("a task failed: " .. why) end }
package.loaded["src.diskcache"] = { on = function() return disk end }
local App = { state = { flags = {} } }
package.loaded["src.app"] = App
-- An engine whose jobs are ready when they are asked for the second time
local open = 0
local function start()
  open = open + 1
  local n, job = 0, {}
  function job.done()
    n = n + 1
    return n > 2
  end
  function job.finish()
    open = open - 1
    return "px", nil, 3
  end
  function job.close() open = open - 1 end
  return job
end
local engine = { version = 1, start = start, run = function() end, wait = function() end }
package.loaded["src.cpp"] = { find = function() return engine end }
local Native = require("src.native")
package.loaded["src.ui.water"] = { prepare = function(map) return map end }
package.loaded["src.ui.layers"] = {
  prepare = function(map) -- two of 1/2 MB
    for _, l in ipairs(map.layers) do
      Native.pause()
      l.image = image(256, 512)
    end
  end,
}
local early = 0
package.loaded["src.ui.battle.early"] = {
  begin = function() end,
  tasks = function()
    return { function()
      Native.pause()
      early = early + 1
    end }
  end,
}
local menus = 0
package.loaded["src.scenes.menu"] = {
  prepare = function()
    Native.pause()
    menus = menus + 1
  end,
  prepareRest = function() end,
}
local Places, Ahead = require("src.places"), require("src.ahead")
local read, filled, made = {}, {}, {}
local maps, content = {}, { game = {}, species = {}, groups = {} }
content.maps, App.content = maps, content
local infos = {}
for i = 1, 9 do
  infos[i] = { index = i, picture = i, triggers = {}, exits = {}, background = i }
  content.species[i] = {}
end
local function exit(from, k, to, x)
  infos[from].exits[k] = { map = to, trigger = 0 }
  infos[from].triggers[k] = { x1 = x, y1 = 0, x2 = x, y2 = 0 }
end
exit(1, 0, 3, 50)
exit(1, 1, 2, 10)
exit(1, 2, 4, 90)
exit(1, 3, 5, 99)
exit(1, 4, 2, 70) -- twice the same
function maps.info(i) return infos[i] end
function maps.picture(n)
  local a, b, c = Native.call("cells")
  assert(not Native.apart() or a == "px" and b == nil and c == 3, "all it gives")
  read[#read + 1] = n
  return setmetatable({ layers = { {}, {} } }, {
    __newindex = function(t, k, v)
      if k == "fill" then filled[#filled + 1] = n end
      rawset(t, k, v)
    end,
  })
end
function maps.load(i)
  local map = maps.picture(infos[i].picture)
  map.info = infos[i]
  return map
end
function maps.groups(i) return { i } end
for i = 1, 9 do
  content.groups[i] = { slots = { { rate = 1, members = { i, 1 } } } }
end
function content.battlefield(n) made[#made + 1] = "behind " .. n end
function content.sprite(id) made[#made + 1] = "fighter " .. id end

local function come(i)
  local map = Places.load(content, i)
  Ahead.place({ map = map, groups = maps.groups(i), p = { x = 0, y = 0 } })
  return map
end
local function walk(frames)
  for _ = 1, frames do
    Ahead.step()
  end
end

come(1)
assert(#read == 1 and Ahead.left() > 0)
walk(10)
assert(#read == 1 and #made == 0, "nothing at once")
walk(500)
assert(Ahead.left() == 0 and open == 0)
assert(table.concat(read, " ") == "1 2 3 4 5", table.concat(read, " ")) -- the nearest first; 5 has no room
assert(table.concat(filled, " ") == "5" and alive == 8)
assert(made[1] == "behind 1" and made[2] == "fighter 1" and #made == 10, table.concat(made, ", "))

-- What was made is used, and what is made next takes the room of those that are far away
come(2)
assert(#read == 5 and Places.ready == 1)
walk(500)
assert(#read == 5 and alive == 8, "2 leads nowhere")

-- An arrival in the middle of it: nothing is left over, and nothing is freed twice
Places.clear()
assert(alive == 0)
for frames = 21, 60 do
  come(1)
  walk(frames)
  Places.load(content, 3)
  Ahead.stop()
  assert(open == 0 and Ahead.left() == 0)
  Places.clear()
  assert(alive == 0, "after " .. frames .. " frames")
end

-- Without room only the disk gets it, and without that nobody
settings.places, read, filled = 0, {}, {}
come(1)
walk(500)
assert(table.concat(filled, " ") == "2 3 4 5" and alive == 2)
disk, filled = false, {}
come(1)
walk(500)
assert(#filled == 0)
assert(early == 1, "for the first battle only")
assert(menus == 1, "for the first menu only")

-- The menu also shows those who wait
made, App.state.reserve = {}, { { id = 8 } }
come(1)
walk(500)
assert(table.concat(made, ","):find("fighter 8", 1, true), table.concat(made, ", "))
App.state.reserve = nil

-- In World DS a script says who lives in a place, after the arrival; the picture behind battles belongs to the group
made, infos[1].background, content.groups[1].background = {}, nil, 7
Ahead.place({ map = Places.load(content, 1), index = 1, groups = {}, p = { x = 0, y = 0 } })
walk(500)
assert(made[1] == "behind 7" and made[2] == "fighter 1", table.concat(made, ", "))
print("ok")
