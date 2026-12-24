-- Run: luajit tests/test_menuparts.lua   Parts of the menus: cutting them out, changing colours, other sizes. With
-- invented pictures.
package.path = "./?.lua;" .. package.path
local M = require("src.rom.menuparts")
local COLOUR =
  { ["."] = "\0\0\0\0", a = "\1\0\0\255", b = "\2\0\0\255", c = "\3\0\0\255", X = "\4\0\0\255", n = "\51\102\153\255" }
local function picture(text)
  local w, h, out = text:find("/") and text:find("/") - 1 or #text, 0, {}
  for line in (text .. "/"):gmatch("(.-)/") do
    h = h + 1
    out[#out + 1] = line:gsub(".", COLOUR)
  end
  return { w = w, h = h, count = 1, rgba = table.concat(out) }
end
local NAME = {}
for k, v in pairs(COLOUR) do
  NAME[v] = k
end

local function show(p)
  local out = {}
  for y = 0, p.h - 1 do
    for x = 0, p.w - 1 do
      local i = (y * p.w + x) * 4
      out[#out + 1] = NAME[p.rgba:sub(i + 1, i + 4)] or "?"
    end
    out[#out + 1] = "/"
  end
  return table.concat(out):sub(1, -2)
end

local panel = picture("....../.aabb./.aXXb./.aabb.")
local two = picture("ab/cc")
two.count, two.rgba = 2, two.rgba .. picture("aX/Xc").rgba
local parts = {
  whole = { panel = "p", box = { 1, 1, 4, 3 } },
  wiped = { panel = "p", box = { 1, 1, 4, 3 }, steps = { { "wipe", 1, 1, 2, 1, 0 } } },
  less = { panel = "p", box = { 1, 1, 4, 3 }, steps = { { "columns", 1, 2 }, { "rows", 1, 1 } } },
  drop = { panel = "p", box = { 1, 1, 4, 3 }, steps = { { "drop", "040000", "020000" } } },
  new = { panel = "p", box = { 1, 1, 4, 3 }, fills = { ["040000"] = "fill", ["010000"] = "unknown" } },
  first = { sprite = 7 },
  icon = { sprite = 7, frame = 1, without = "first" },
  far = { sprite = 7, frame = 2 },
  none = { panel = "q" },
  edge = { panel = "p", box = { 4, 2, 4, 1 } },
}
local get = M.new(
  parts,
  function(n) return n == "p" and panel or nil end,
  function(n) return n == 7 and two or nil end,
  { fill = { 0.2, 0.4, 0.6 } }
)
local function is(name, text)
  local p = get(name)
  assert(p and show(p) == text, name .. ": " .. (p and show(p) or "nil"))
end
is("whole", "aabb/aXXb/aabb")
is("wiped", "aabb/aaab/aabb")
is("less", "ab/ab")
is("drop", "aa../a.../aa..")
is("new", "aabb/annb/aabb")
is("first", "ab/cc")
is("icon", ".X/X.")
is("edge", "b...")
assert(not get("far") and not get("none") and not get("unheard of"))

-- Another size: corners stay, the middle is repeated; every pixel is covered once.
local function sized(p, w, h)
  local at = {}
  for _, c in ipairs(M.compose(p, w, h)) do
    for y = 0, c[6] - 1 do
      for x = 0, c[5] - 1 do
        local k = (c[4] + y) * w + c[3] + x
        assert(not at[k] and c[3] + x < w and c[4] + y < h and c[1] + x < p.w and c[2] + y < p.h)
        local i = ((c[2] + y) * p.w + c[1] + x) * 4
        at[k] = NAME[p.rgba:sub(i + 1, i + 4)]
      end
    end
  end
  local out = {}
  for y = 0, h - 1 do
    for x = 0, w - 1 do
      out[#out + 1] = at[y * w + x] or "?"
    end
    out[#out + 1] = "/"
  end
  return table.concat(out):sub(1, -2)
end
local p = picture("aXcb/XccX/aXcb")
p.l, p.t, p.r, p.b = 1, 1, 1, 1
assert(sized(p, 4, 3) == "aXcb/XccX/aXcb")
assert(sized(p, 7, 5) == "aXcXcXb/XcccccX/XcccccX/XcccccX/aXcXcXb")
assert(sized(p, 2, 2) == "ab/ab")
for w = 1, 9 do
  for h = 1, 9 do
    assert(not sized(p, w, h):find("?", 1, true), w .. " x " .. h)
  end
end
print("menu parts ok")
