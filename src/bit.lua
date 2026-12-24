-- The bit library of LuaJIT in plain Lua, for LÖVE without LuaJIT: the browser. main.lua takes it where `bit` is not
-- built in.
local M, floor = {}, math.floor
local AND, XOR = {}, {}
for a = 0, 255 do
  for b = 0, 255 do
    local r, x, p, i, j = 0, 0, 1, a, b
    while i > 0 or j > 0 do
      local m, n = i % 2, j % 2
      if m + n == 2 then
        r = r + p
      elseif m + n == 1 then
        x = x + p
      end
      i, j, p = (i - m) / 2, (j - n) / 2, p * 2
    end
    AND[a * 256 + b], XOR[a * 256 + b] = r, x
  end
end

local function s(x) return x >= 2147483648 and x - 4294967296 or x end
local function op(T)
  local function f(a, b, ...)
    a = a % 4294967296
    if not b then return s(floor(a)) end
    b = b % 4294967296
    local r
    if a < 256 and b < 256 then
      r = T[a * 256 + b]
    else
      local a0, b0 = a % 256, b % 256
      a, b = (a - a0) / 256, (b - b0) / 256
      local a1, b1 = a % 256, b % 256
      a, b = (a - a1) / 256, (b - b1) / 256
      local a2, b2 = a % 256, b % 256
      a, b = (a - a2) / 256, (b - b2) / 256
      r = s(T[a0 * 256 + b0] + T[a1 * 256 + b1] * 256 + T[a2 * 256 + b2] * 65536 + T[a * 256 + b] * 16777216)
    end
    if ... then return f(r, ...) end
    return r
  end
  return f
end
M.band, M.bxor = op(AND), op(XOR)
function M.tobit(x) return s(floor(x) % 4294967296) end
function M.bnot(x) return s(4294967295 - x % 4294967296) end
function M.bor(a, b, ...)
  if not b then return M.tobit(a) end
  local r = M.bnot(M.band(M.bnot(a), M.bnot(b)))
  if ... then return M.bor(r, ...) end
  return r
end

function M.lshift(x, n)
  n = n % 32
  return s((x % 2 ^ (32 - n)) * 2 ^ n)
end

function M.rshift(x, n)
  n = n % 32
  return s(floor(x % 4294967296 / 2 ^ n))
end

function M.arshift(x, n) return floor(s(x % 4294967296) / 2 ^ (n % 32)) end
function M.rol(x, n)
  n = n % 32
  return M.bor(M.lshift(x, n), n == 0 and 0 or M.rshift(x, 32 - n))
end

function M.ror(x, n) return M.rol(x, -n) end
return M
