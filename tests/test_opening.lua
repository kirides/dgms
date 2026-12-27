-- The course of the start of a battle: luajit tests/test_opening.lua
package.path = "./?.lua;" .. package.path
love = { math = { random = math.random }, filesystem = { getInfo = function() end }, graphics = {} }
local Opening = require("src.ui.battle.opening")
local U = require("data.ui.battle").opening
local a, b = { place = 4 }, { place = 2 }
for _, both in ipairs({ false, true }) do
  local got = {}
  local o = Opening.new({ a, b }, function(m)
    got[#got + 1] = m
    return 7
  end, both)
  assert(o:onMap() and o:whiteness() == 0 and not o:now() and not o:look(a))
  local seen, white, over, heard = {}, 0, false, {}
  for _ = 1, 2000 do
    local map = o:onMap()
    over = o:update(0.01, function(name) heard[name] = (heard[name] or 0) + 1 end)
    if map and not o:onMap() then white = o:whiteness() end
    local m = o:now()
    if m and seen[#seen] ~= m then seen[#seen + 1] = m end
    if m == b then assert(not o:look(a), "the second one is not there yet") end
    if over then break end
  end
  assert(over and white > 0.99, "the place changes behind the white")
  assert(#seen == 2 and seen[1] == b and seen[2] == a, "from left to right, one after the other")
  assert(
    heard.flash == 1
      and heard.frame == 1
      and heard.open == 1
      and heard.scan == 2
      and heard.found == 2
      and heard.close == 1,
    "sounds"
  )
  assert(#got == 2 and got[1] == b and got[2] == a, "the scan data of each are asked for once")
  local there, left = o:look(a)
  assert(there and left == 0 and o:whiteness() == 0, "all is there at the end")
  assert(
    o.at.frame >= o.at.land and (both or o.at.leave + U.leave <= o.at.scan),
    "the words are gone before the scan needs the screen"
  )
end

-- Times measured in the original, in sixtieths of a second from the frame on: World DS, and Dawn without numbers of its own
do
  local app = require("src.app")
  local game = { scanning = require("data.games.dwds.game").scanning }
  for _, c in ipairs({ { game, { 65, 126, 258, 319, 457 } }, { {}, { 51, 72, 189, 210, 333 } } }) do
    app.content = { game = c[1] }
    local o, got = Opening.new({ b, a }, function() return 1 end, true, false, { 0 }), {}
    for _, cue in ipairs(o.cues) do
      if cue[2] == "scan" or cue[2] == "found" or cue[2] == "card" then
        got[#got + 1] = math.floor((cue[1] - o.at.frame) * 60 + 0.5)
      end
    end
    assert(table.concat(got, " ") == table.concat(c[2], " "), table.concat(got, " "))
    o.t = o.at.scan + 0.9 * o.at.each
    assert(not o:now() and o:aim() == a and o:look(b) and not o:look(a), "between two of them")
  end
  app.content = nil
end

-- The tune of the place fades out, that of the battle begins when the white is gone
local o = Opening.new({ a }, function() end, false)
assert(o:hush() == 1)
o:update(U.hush[1] + U.hush[2] + 0.001)
assert(o:hush() == 0)
o:update(o.at.tune - o.t + 0.001)
assert(not o:hush() and o:whiteness() == 0)
local asked = 0
o = Opening.new({ a, b }, function(m)
  asked = asked + 1
  return m == a and 5 or nil
end, false)
o:skip()
assert(asked == 2 and o.found[a] == 5 and o.found[b] == false, "skipping gives the scan data, too")
o:skip()
assert(asked == 2)
local last
assert(
  not o:onMap() and o:update(0, function(name) last = (last or "") .. name end) and o:look(a) and last == "over",
  "it can be skipped, and is silent then"
)
-- Keys that do nothing are silent
local Battle = require("src.scenes.battle")
local function quiet(t, a, isRepeat) return Battle.quiet(t, a, isRepeat) end
assert(
  quiet({ opening = o, phase = "intro" }, "left")
    and quiet({ phase = "enemy" }, "primary")
    and quiet({ phase = "cast" }, "up")
)
assert(
  not quiet({ phase = "command" }, "left")
    and quiet({ phase = "command" }, "left", true)
    and not quiet({ phase = "bag" }, "down", true)
)
-- Who gives scan data: wild ones, also when one runs away afterwards; not those of the story and of the arena
local App = require("src.app")
App.state = { scan = { 40 }, reserve = {}, rank = 0 }
App.content = { species = { {}, { boss = true } }, game = {} }
local E = require("src.evolve")
local gain, add = E.scanGain, E.addScan
E.scanGain, E.addScan =
  function(_, _, _, bonus) return 10 + bonus end, function(s, _, id, n)
    s.scan[id] = (s.scan[id] or 0) + n
    return s.scan[id]
  end
local wild = { rules = {}, law = {}, party = { { gear = { scan = 5 } } } }
assert(Battle.scan(wild, { id = 1 }) == 55 and App.state.scan[1] == 55 and not Battle.scan(wild, { id = 2 }))
assert(
  not Battle.scan({ rules = {}, fixed = true, party = {} }, { id = 1 })
    and not Battle.scan({ rules = { noReward = true }, party = {} }, { id = 1 })
)
E.scanGain, E.addScan = gain, add
-- One page for all of them (Digimon Story: Lost Evolution)
do
  local Page = require("src.ui.battle.scanpage")
  local page = require("data.games.lostevo.classic").scan.page
  for _, both in ipairs({ false, true }) do
    local asked, heard = {}, {}
    local o = Page.new({ a, b }, function(m)
      asked[#asked + 1] = m
      return 7
    end, both, false, page)
    local there = o:look(b)
    assert(there and o:onMap() and o:whiteness() == 0 and #asked == 0)
    local white, over = 0, false
    for _ = 1, 2000 do
      local map = o:onMap()
      over = o:update(0.01, function(name) heard[name] = (heard[name] or 0) + 1 end)
      if map and not o:onMap() then white = o:whiteness() end
      if o.t < o.at.frame - 0.02 then assert(#asked == 0, "no scan data before the page") end
      if over then break end
    end
    assert(over and white > 0.99 and #asked == 2, "white in between, each asked for once")
    for _, name in ipairs({ "flash", "words", "scan", "open", "found", "close" }) do
      assert(heard[name] == 1, name)
    end
    assert(o:whiteness() == 0 and o.t > 4 and o.t < 5.5, "as long as in the recording")
  end
end
print("opening tests passed")
