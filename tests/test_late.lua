-- Colours, fonts and blend modes that LÖVE is told late (src/core/late.lua): whatever is called in which order, each
-- thing is drawn with the same state as if LÖVE had been told at once.  luajit tests/test_late.lua
package.path = "./?.lua;" .. package.path

-- A love.graphics with the state of LÖVE that matters here; what is drawn is written down with it
local function graphics()
  local g, now, stack = {}, nil, {}
  local out = { drawn = {}, told = 0 }
  local function fresh()
    now = { 1, 1, 1, 1, font = "f0", mode = "alpha", how = "alphamultiply", shader = "none", cut = "" }
  end
  fresh()
  for _, name in ipairs({ "rectangle", "print", "clear", "present" }) do
    g[name] = function(...)
      -- stylua: ignore
      out.drawn[#out.drawn + 1] = table.concat({
        name, tostring((...)), now[1], now[2], now[3], now[4], now.font, now.mode, now.how, now.shader, now.cut,
      }, " ")
    end
  end
  function g.draw(what, x, ...)
    out.drawn[#out.drawn + 1] = table.concat({
      "draw",
      tostring(what),
      tostring(x),
      now[1],
      now[2],
      now[3],
      now[4],
      now.font,
      now.mode,
      now.how,
    }, " ")
  end
  function g.inverseTransformPoint(x, y) return x, y end
  function g.setColor(r, g, b, a)
    out.told = out.told + 1
    if type(r) == "table" then
      r, g, b, a = r[1], r[2], r[3], r[4]
    end
    now[1], now[2], now[3], now[4] = r, g, b, a or 1
  end
  function g.setFont(f) now.font = f end
  function g.setBlendMode(mode, how)
    now.mode, now.how = mode, how or "alphamultiply"
  end
  function g.setShader(s) now.shader = s or "none" end
  function g.setScissor(s) now.cut = s or "" end
  function g.setCanvas() end
  function g.translate() end
  function g.getColor() return now[1], now[2], now[3], now[4] end
  function g.getFont() return now.font end
  function g.getBlendMode() return now.mode, now.how end
  function g.push(kind)
    local s = { kind = kind }
    for k, v in pairs(now) do
      s[k] = v
    end
    stack[#stack + 1] = s
  end
  function g.pop()
    local s = table.remove(stack)
    if s.kind == "all" then
      now, s.kind = s, nil
    end
  end
  g.reset = fresh
  return g, out
end

local plain, at = graphics()
local late, too = graphics()
love = { graphics = late }
require("src.core.late").install()

local state = 1
local function roll(n)
  state = state * 16807 % 2147483647
  return state % n + 1
end
local open = 0
local function both(name, ...)
  plain[name](...)
  love.graphics[name](...)
end
for i = 1, 20000 do
  local what = roll(14)
  if what <= 3 then
    both("setColor", roll(3) / 4, roll(2), 1, roll(2) == 1 and roll(3) / 4 or nil)
  elseif what == 4 then
    both("setColor", { roll(3), 0, 1 })
  elseif what == 5 then
    both("setFont", "f" .. roll(3))
  elseif what == 6 then
    both("setBlendMode", roll(2) == 1 and "alpha" or "add", roll(2) == 1 and "premultiplied" or nil)
  elseif what == 7 and open < 5 then
    open = open + 1
    both("push", roll(2) == 1 and "all" or nil)
  elseif what == 8 and open > 0 then
    open = open - 1
    both("pop")
  elseif what == 9 then
    both("setShader", roll(2) == 1 and "s" or nil)
  elseif what == 10 and roll(10) == 1 then
    both("reset")
  elseif what == 11 then
    local a, b, c, d = plain.getColor()
    local e, f, g, h = love.graphics.getColor()
    assert(a == e and b == f and c == g and d == h and plain.getFont() == love.graphics.getFont())
    a, b = plain.getBlendMode()
    e, f = love.graphics.getBlendMode()
    assert(a == e and b == f)
  else
    both(roll(2) == 1 and "rectangle" or "print", i)
  end
end
assert(#at.drawn == #too.drawn)
for i = 1, #at.drawn do
  assert(at.drawn[i] == too.drawn[i], at.drawn[i] .. "\n" .. too.drawn[i])
end
assert(too.told < at.told * 0.8, "and it is told less often")
-- Words and labels in between: labels may go before words, but not where the two lie on each other
local Late, Words = require("src.core.late"), require("src.core.words")
local order, boxes, n = {}, {}, 0
Words.joined = function() end
Words.object = function(look) return look.id end
Words.size = function(look) return look.w + Words.AROUND, look.h + Words.AROUND end
late.reset()
too.drawn, at.drawn = {}, {}
local font = { "font" }
for _ = 1, 4000 do
  n = n + 1
  local x, y, w, h = roll(600), roll(400), 20 + roll(60), 10 + roll(10)
  local what = roll(10)
  boxes[n] = { x, y, w, h }
  if what <= 4 then
    Late.word({ id = n, font = font, w = w, h = h }, x, y)
  elseif what <= 8 then
    Late.label("sheet", n, x, y, w, h, 1, 1)
  else
    late.setBlendMode(roll(2) == 1 and "alpha" or "add")
    late.rectangle(n)
  end
end
late.present()
local words, blends = 0, {}
for i, line in ipairs(too.drawn) do
  local name, first, second, blend = line:match("^(%a+) (%S+) (%S+) %S+ %S+ %S+ %S+ %S+ (%a+ %a+)")
  if name == "draw" and first == "sheet" then
    order[tonumber(second)] = i
    assert(blend == "alpha premultiplied")
  elseif name ~= "present" then
    order[tonumber(first)] = i
    words = words + (name == "draw" and 1 or 0)
    blends[blend] = true
  end
end
assert(words > 1000 and not blends["alpha premultiplied"])
for i = 1, n do
  for k = math.max(1, i - 200), i - 1 do
    local a, b = boxes[i], boxes[k]
    if a[1] < b[1] + b[3] and b[1] < a[1] + a[3] and a[2] < b[2] + b[4] and b[2] < a[2] + a[4] then
      assert(order[k] < order[i], "what was drawn later lies above")
    end
  end
end
print("late ok")
