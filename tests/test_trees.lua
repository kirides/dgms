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

-- walking
local S = setmetatable({ tree = t, place = t.places["0/1"] }, require("src.scenes.trees"))
assert(S:towards("up") == t.places["0/0"] and S:towards("down") == nil and S:towards("left") == nil)
S.place = t.places["2/0"]
assert(S:towards("right") == t.places["3/0"] and S:towards("left") == t.places["1/0"])
assert(S:towards("down") == t.places["0/1"], "nothing right below: the nearest of that row")
S.place = t.places["3/0"]
require("src.app").content = content
local to, place = S:way()
assert(to == u and place == u.places["0/1"])
S.place = t.places["0/0"]
assert(S:way() == nil)

-- slanted lines: the one in the middle is reached though others stand straight ahead
local M = { x = 2, y = 2, kind = 0, id = 1, lines = 2 ^ 1 + 2 ^ 6 }
S.tree = tree({ x = 1, y = 1, kind = 0, id = 1, lines = 2 ^ 7 }, M, { x = 1, y = 3, kind = 0, id = 1, lines = 2 ^ 2 })
S.place = S.tree.places[1]
assert(S:towards("down") == M)
S.place = M
assert(S:towards("down") == S.tree.places[3] and S:towards("up") == S.tree.places[1])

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
