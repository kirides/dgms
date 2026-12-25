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
print("late ok")
