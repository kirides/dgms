-- The page of an evolution tree of Lost Evolution (src/rom/letrees.lua, src/ui/treeview.lua, src/scenes/trees.lua) with
-- made-up tables and trees
package.path = "./?.lua;" .. package.path
love = love or { graphics = {} }
local Bytes = require("src.rom.bytes")
local letrees = require("src.rom.letrees")
local Tree = require("src.ui.treeview")

-- the tables
do
  local function s8(...)
    local s = ""
    for _, v in ipairs({ ... }) do
      s = s .. string.char(v % 256)
    end
    return s
  end
  local row = ""
  for y = 0, 5 do
    row = row .. s8(0, 1, 12, 10, 13, 14, 15, 16, 2, y, 14, y, 26, y, 38, y, 50, y)
  end
  local ways = s8(1, 1, 2, 0, 3, 0, 4, 0, 5, 0, 6, 0)
  local lines = s8(1, 0, 1, 1, 1, 7, 8, 0, 2, 1, 2, 0, -3, 9)
  local all = row .. ways .. lines .. s8(1, 2, 3, 4, 5, 6, 7, 8)
  local cfg = { rows = 0, ways = 108, lines = 120, lineCount = 2, cuts = 134 }
  local page = letrees.page(Bytes.new(all), cfg)
  assert(page.rows[5][1][3] == 12 and page.rows[5][2][4] == 16 and page.rows[5].at[4][1] == 50)
  assert(page.rows[3].at[0][2] == 3 and page.ways[0] == 257 and page.ways[5] == 6)
  local l = page.lines["0/2/1/2"]
  assert(l.cut == 0 and l.x == -3 and page.cuts[0][1] == 1 and page.cuts[page.lines["1/0/1/1"].cut][4] == 8)
end

-- lines and frames. Tree 0: 10 -- thing 5 -- 11 in a row, below 10 stands 12, right of 11 a way to tree 1, where 13 is
local DOWN, UP, LEFT, RIGHT = 2 ^ 5, 2 ^ 0, 2 ^ 10, 2 ^ 11
local function tree(...)
  local t = { places = { ... } }
  for _, p in ipairs(t.places) do
    t.places[p.x .. "/" .. p.y] = p
  end
  return t
end
local content = {
  species = {},
  items = {},
  plates = { [10] = { 1 }, [11] = { 2, 3 }, [13] = { 4 } },
  trees = {
    [0] = tree(
      { x = 0, y = 0, kind = 0, id = 10, lines = RIGHT + DOWN },
      { x = 1, y = 0, kind = 1, id = 5, lines = LEFT + RIGHT },
      { x = 2, y = 0, kind = 0, id = 11, lines = LEFT + RIGHT },
      { x = 3, y = 0, kind = 3, id = -1, tree = 1, to = 256, lines = LEFT },
      { x = 0, y = 1, kind = 0, id = 12, lines = UP }
    ),
    [1] = tree(
      { x = 0, y = 1, kind = 3, id = 6, tree = 0, to = 3, lines = RIGHT },
      { x = 1, y = 1, kind = 0, id = 13, lines = LEFT }
    ),
  },
  treepage = {
    ways = { [0] = 70, [5] = 75 },
    lines = {
      ["0/0/1/0"] = "a",
      ["1/0/2/0"] = "b",
      ["2/0/3/0"] = "c",
      ["0/0/0/1"] = "d",
      ["0/1/1/1"] = "e",
    },
  },
}
local t, u = content.trees[0], content.trees[1]
local function shine(tr, ...)
  local state = { items = {}, vars = {} }
  for _, id in ipairs({ ... }) do
    state.items[id] = 1
  end
  local lines, bright = Tree.lines(state, content, tr)
  local out = {}
  for _, l in ipairs(lines) do
    if l[2] then out[#out + 1] = l[1] end
  end
  table.sort(out)
  return table.concat(out), bright, #lines
end
local on, bright, count = shine(t)
assert(on == "" and next(bright) == nil and count == 4, "each line once, all dark")
on, bright = shine(t, 1)
assert(on == "d" and bright[t.places["0/0"]] and bright[t.places["0/1"]] and not bright[t.places["1/0"]])
assert(shine(t, 1, 5) == "d", "the Digimon behind the thing is missing")
assert(shine(t, 1, 5, 2) == "d", "one of its two plates is not enough")
assert(shine(t, 1, 5, 2, 3) == "abd")
assert(shine(t, 1, 2, 3) == "d", "the thing itself is missing")
-- a way shines when the Digimon at its other end is there, and what that end asks for
assert(shine(t, 2, 3, 4) == "" and shine(t, 2, 3, 4, 6) == "c" and shine(t, 2, 3, 6) == "")
assert(shine(u, 2, 3, 4, 6) == "e" and shine(u, 4, 6) == "")

-- pictures
local function pose(p, ...)
  local state = { items = {}, vars = {} }
  for _, id in ipairs({ ... }) do
    state.items[id] = 1
  end
  return Tree.pose(state, content, p)
end
local two = t.places["2/0"]
assert(pose(two) == 0 and pose(two, 2) == 1 and pose(two, 3) == 2 and pose(two, 2, 3) == 3)
assert(pose(t.places["0/1"]) == 3 and pose(t.places["1/0"]) == 0 and pose(t.places["1/0"], 5) == 3)
content.items[5], content.species[10] = { medal = 80 }, { medal = 90 }
assert(Tree.picture(content, t.places["1/0"]) == 80 and Tree.picture(content, t.places["0/0"]) == 90)
assert(Tree.picture(content, t.places["3/0"]) == 70 and Tree.picture(content, { kind = 2, id = -1, y = 1 }) == 75)

-- walking: 5 x 6 places 96 x 80 px apart, the first in the middle of 64 x 64 px
do
  local rows = {}
  for y = 0, 5 do
    rows[y] = { at = {}, { 0, 0, 8, 8 } }
    for x = 0, 4 do
      rows[y].at[x] = { 12 * x, 10 * y }
    end
  end
  content.treepage.rows = rows
  content.restoration = { warp = "a way", unknown = "???" }
  for _, id in ipairs({ 10, 11, 12, 13 }) do
    content.species[id] = { name = "D" .. id }
  end
  content.items[6] = { name = "opens" }
  t.sign = 11
  local App, Walk = require("src.app"), require("src.scenes.treewalk")
  App.content, App.state = content, { items = {}, vars = { set = {} } }
  local g = require("src.ui.treeground").new(t)
  assert(g.column == 2 and g.row == 0 and g:still(), "begins at the species that stands for the tree")
  local w = setmetatable({ tree = t, ground = g }, Walk)
  local p = g:at()
  p.asks, t.places["0/1"].asks = 1, 0
  assert(w:name(p) == "???" and w:choice() == nil, "without its plates neither a name nor the gallery")
  App.state.vars.set[2] = true
  assert(w:name(p) == "D11" and w:choice() == nil, "the name asks for one, the gallery for both")
  App.state.vars.set[3] = true
  assert(w:choice() == "look")
  assert(g:step(1, 0) and w:choice() == "warp" and w:name(g:at()) == "a way", "one can go where nothing opens it yet")
  assert(w:name(u.places["0/1"]) == "opens")
  assert(g:step(0, 1) and g:at() == nil and w:choice() == nil, "empty places can be chosen")
  g:choose(4, 5)
  assert(not g:step(1, 0) and not g:step(0, 1), "it ends there")
  g:choose(0, 0)
  assert(not g:follow(2, -2) and not g.loose, "a stylus that trembles")
  assert(g:follow(60, 0) and g.toX == 92 and g.loose and w:choice() == nil)
  assert(not g:lift(200, 96) and g.loose and g.toX == 92, "it stays where the stylus left it")
  assert(g:step(1, 0) and g.column == 1, "after that the first button goes to the nearest place only")
  assert(g:lift(128 + 96, 96 + 80) and g.column == 2 and g.row == 1, "a tap chooses what lies there")
  assert(not g:lift(128, 96))
  -- the frames lie a px further where the view begins before the ground, and each screen has the ground of the other
  local G, was, lg, draw = require("src.gfx"), require("src.gfx").picture, love and love.graphics, Tree.draw
  local first, off
  local image = { setFilter = function() end, getDimensions = function() return 256, 64 end }
  love = love or {}
  love.graphics = setmetatable({
    draw = function(_, _, y) first = first or y end,
  }, {
    __index = function()
      return function() end
    end,
  })
  G.picture = function() return image end
  Tree.draw = function(_, _, _, _, _, x, y) off = x .. "/" .. y end
  content.treepage.ground = function() end
  local function seen(x, y, upper)
    first, g.x, g.y = nil, x, y
    g:draw(upper)
    return off, first
  end
  local lower, ground = seen(256, 248)
  assert(lower == "0/0" and ground == -((248 - 96 - 192) / 2 % 64), "the lower screen")
  lower, ground = seen(256, 248, true)
  assert(lower == "0/1" and ground == -((248 - 96) / 2 % 64), "the upper one")
  assert(seen(100, 64) == "1/1" and seen(128, 96) == "0/0")
  G.picture, love.graphics, Tree.draw = was, lg, draw
  local Page = require("src.ui.page")
  assert(Page.broad("J1 z") == "\239\188\170\239\188\145 \239\189\154" and Page.broad("\195\1641") == "\195\1641")
end

-- a picture of 256 colours whose file has two palettes takes the one its cell asks for
do
  local function n16(...)
    local s = ""
    for _, v in ipairs({ ... }) do
      s = s .. string.char(v % 256, math.floor(v / 256))
    end
    return s
  end
  local function n32(...)
    local s = ""
    for _, v in ipairs({ ... }) do
      s = s .. n16(v % 65536, math.floor(v / 65536))
    end
    return s
  end
  local function file(tag, name, body)
    return tag .. n16(0xFEFF, 1) .. n32(24 + #body) .. n16(16, 1) .. name .. n32(8 + #body) .. body
  end
  local nitro = require("src.rom.nitro")
  local colours = n16(0, 31) .. ("\0"):rep(508) .. n16(0, 31 * 1024) .. ("\0"):rep(508)
  local pl = file("RLCN", "TTLP", n32(4, 0, #colours, 16) .. colours)
  local cg = file("RGCN", "RAHC", n16(1, 1) .. n32(4, 0, 0, 64, 24) .. ("\1"):rep(64))
  local an = file("RNAN", "KNBA", n16(0, 0) .. n32(24, 24, 24, 0, 0))
  local function first(bank)
    local ce = file("RECN", "KBEC", n16(1, 0) .. n32(24, 0, 0, 0, 0) .. n16(1, 0) .. n32(0) .. n16(0, 0, bank * 4096))
    return nitro.animated(cg, pl, ce, an).rgba:sub(1, 4)
  end
  assert(first(0) == "\255\0\0\255" and first(1) == "\0\0\255\255", "the second palette")
  assert(first(5) == "\255\0\0\255", "one that is not there: the first")
end

print("evolution tree tests passed")
