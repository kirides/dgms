-- src/core/batch.lua with a love.graphics that only writes down what it is told: the order of what is drawn, what is
-- left out, and that the state is right for what is drawn at once
local calls = {}
local state = { color = { 1, 1, 1, 1 }, canvas = nil }
local function said(name)
  return function(...) calls[#calls + 1] = { name, ... } end
end

local lg = {}
for _, name in ipairs({
  "rectangle",
  "circle",
  "ellipse",
  "arc",
  "polygon",
  "line",
  "draw",
  "print",
  "printf",
  "setFont",
  "setLineWidth",
  "setLineStyle",
  "setLineJoin",
  "setBlendMode",
  "setScissor",
  "setShader",
  "translate",
  "scale",
  "rotate",
  "shear",
  "origin",
  "push",
  "pop",
  "reset",
  "clear",
  "setDefaultFilter",
}) do -- stylua: ignore
  lg[name] = said(name)
end
function lg.setColor(...) state.color = { ... } end
function lg.setCanvas(c) state.canvas = c end
function lg.getCanvas() return state.canvas end
function lg.getColor() return 1, 1, 1, 1 end
function lg.getLineWidth() return 1 end
function lg.getLineStyle() return "smooth" end
function lg.getLineJoin() return "miter" end
function lg.getBlendMode() return "alpha", "alphamultiply" end
function lg.getDefaultFilter() return "nearest", "nearest" end
function lg.getShader() end
function lg.getScissor() end
local font = { getWidth = function(_, t) return 6 * #t end, getHeight = function() return 12 end }
function font.getLineHeight() return 1 end
function lg.getFont() return font end

love = { graphics = lg, math = {} }
local Batch = require("src.core.batch")
Batch.install()

local function picture(name, w, h)
  return {
    name = name,
    type = function() return "Image" end,
    getTextureType = function() return "2d" end,
    getDimensions = function() return w, h end,
    getFilter = function() return "nearest", "nearest" end,
    setFilter = function() end,
  }
end

-- What was drawn, as words: "rectangle@x,y", "draw:name@x,y", "print:text"
local function drawn(paint)
  calls = {}
  Batch.begin()
  paint()
  Batch.finish()
  local out = {}
  for _, c in ipairs(calls) do
    if c[1] == "rectangle" then
      out[#out + 1] = ("box@%g,%g"):format(c[3], c[4])
    elseif c[1] == "draw" then
      out[#out + 1] = c[2].name
    elseif c[1] == "print" then
      out[#out + 1] = c[2]
    end
  end
  return table.concat(out, " ")
end

local function is(got, want, what)
  if got ~= want then error(("%s:\n  got  %s\n  want %s"):format(what, got, want), 2) end
end

local Icon = picture("icon", 16, 16)
local function row(i)
  local y = 40 * i
  lg.setColor(1, 1, 1, 0.5)
  lg.rectangle("fill", 0, y, 200, 30)
  lg.draw(Icon, 4, y + 4)
  lg.print("row" .. i, 40, y + 4)
end

drawn(function()
  row(0)
  lg.push("all")
  lg.setCanvas("other")
  assert(state.canvas == "other")
  lg.setCanvas()
  assert(state.canvas == nil, "a canvas that is done can be read at once")
  lg.setCanvas("other")
  lg.pop()
  assert(state.canvas == nil, "also after pop")
end)

is(
  drawn(function()
    for i = 0, 2 do
      row(i)
    end
  end),
  "box@0,0 box@0,40 box@0,80 icon icon icon row0 row1 row2",
  "rows are grouped by texture"
)

is(
  drawn(function()
    row(0)
    lg.rectangle("fill", 30, 0, 50, 20) -- over the letters, half transparent
    lg.rectangle("fill", 300, 0, 50, 20) -- over nothing
  end),
  "box@0,0 icon row0 box@30,0 box@300,0",
  "what lies over something stays over it"
)

is(
  drawn(function()
    row(0)
    row(1)
    lg.setColor(1, 1, 1, 1)
    lg.rectangle("fill", 0, 0, 200, 35)
  end),
  "box@0,40 icon row1 box@0,0",
  "what is hidden under an opaque box is left out"
)

-- The ground is cut around it: no part lies under the box, and all the rest is there
calls = {}
Batch.begin()
lg.setColor(0, 0, 1)
lg.rectangle("fill", 0, 0, 400, 300)
lg.draw(Icon, 390, 290)
lg.setColor(1, 0, 0)
lg.rectangle("fill", 100, 100, 200, 100)
Batch.finish()
local area = 0
for i, c in ipairs(calls) do
  if c[1] == "rectangle" then
    local x, y, w, h = c[3], c[4], c[5], c[6]
    area = area + w * h
    local last = x == 100 and y == 100 and w == 200 and h == 100
    assert(last or x + w <= 100 or x >= 300 or y + h <= 100 or y >= 200, "part " .. i .. " is under the box")
  end
end
is(area, 400 * 300, "the ground around a box")

-- What is drawn to another canvas, or with a shader, happens at once and after what came before
is(
  drawn(function()
    row(0)
    lg.push("all")
    lg.setCanvas("other")
    assert(state.canvas == "other")
    lg.rectangle("fill", 7, 7, 1, 1)
    lg.pop()
    row(1)
  end),
  "box@0,0 icon row0 box@7,7 box@0,40 icon row1",
  "another canvas"
)
assert(state.canvas == nil, "the canvas of the picture is back")
assert(state.color[4] == 0.5, "LÖVE knows the last colour afterwards")

-- push and pop, and the points of the transformation
calls = {}
Batch.begin()
lg.scale(2)
lg.push()
lg.translate(10, 5)
local x, y = lg.transformPoint(1, 1)
is(x .. "," .. y, "22,12", "transformPoint")
x, y = lg.inverseTransformPoint(22, 12)
is(x .. "," .. y, "1,1", "inverseTransformPoint")
lg.pop()
is(lg.transformPoint(1, 1), 2, "pop")
lg.push()
lg.shear(-0.25, 0) -- 2 * (x - y / 4), 2 * y
x, y = lg.transformPoint(3, 4)
is(x .. "," .. y, "4,8", "shear")
lg.pop()
Batch.finish()

-- An error in the middle: nothing of the picture is drawn, and LÖVE is used directly again
calls = {}
Batch.begin()
row(0)
Batch.drop()
is(#calls, 0, "dropped")
lg.rectangle("fill", 1, 2, 3, 4)
is(calls[1][1], "rectangle", "directly after it")
print("batch ok")
