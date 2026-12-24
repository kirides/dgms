-- Battle places: luajit tests/test_party.lua
package.path = "./?.lua;" .. package.path
local St = require("src.state")
local function order(p)
  local o = {}
  for _, m in ipairs(p) do
    o[#o + 1] = m.n .. m.place
  end
  return table.concat(o, " ")
end

local function is(got, want) assert(got == want, ("got %s, want %s"):format(got, want)) end

local a, b, c = { n = "a" }, { n = "b" }, { n = "c" }
local p = { a, b, c }
St.arrange(p)
is(order(p), "a2 b3 c4")
St.shift(p, a, -1)
is(order(p), "a1 b3 c4") -- into a gap
St.shift(p, a, -1)
is(order(p), "a1 b3 c4") -- not past the edge
St.shift(p, c, -1)
is(order(p), "a1 c3 b4") -- trades places
b.place = 3
St.arrange(p)
is(order(p), "a2 c3 b4") -- two in one place: centred again

-- joining: three fight, three wait, the others go to the farm, 40 in all
local content = { count = 1, game = { starters = {} }, species = { [0] = { id = 0, name = "x" } } }
local s = { party = {}, reserve = {}, farm = {} }
local where = {}
for i = 1, 41 do
  local m, w = St.join(s, content, 0)
  where[i] = w or "none"
  if m then m.n = tostring(i) end
end
assert(
  table.concat(where, " ", 1, 7) == "party party party reserve reserve reserve farm"
    and where[40] == "farm"
    and where[41] == "none"
)
assert(s.party[1].place == 1 and s.party[3].place == 3 and s.party[1].loyalty == 33)
local x, y = s.party[2], s.reserve[1]
assert(St.swap(s, x, y) and s.party[2] == y and y.place == 2 and s.reserve[1] == x and not x.place)
assert(St.swap(s, y, nil, "farm") and #s.party == 2 and s.farm[#s.farm] == y)
assert(not St.swap(s, y, nil, "reserve"), "the reserve is full")
assert(St.swap(s, y, nil, "party") and y.place == 2)
s.party = { x }
assert(not St.swap(s, x, nil, "farm"), "someone has to fight")

-- World DS: on a farm nobody wears anything
do
  local content = { game = { bareFarm = true }, species = { [0] = { id = 0, name = "A" } }, items = {} }
  local function new()
    local m = St.newMon(content, 0, 5)
    m.equip = { ring = 7 }
    return m
  end
  local a, b, c = new(), new(), new()
  local st = { party = { a, b }, reserve = { c }, farm = {} }
  assert(St.swap(st, a, nil, "farm", content) and not a.equip and b.equip.ring == 7)
  assert(St.swap(st, b, a, nil, content) and not b.equip and St.swap(st, a, c, nil, content) and c.equip.ring == 7)
end
print("party tests passed")
