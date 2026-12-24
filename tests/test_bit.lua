-- src/bit.lua gives what the built-in library of LuaJIT gives: luajit tests/test_bit.lua
package.path = "./?.lua;" .. package.path
local J, M = require("bit"), require("src.bit")
local v = { 0, 1, 5, 31, 255, 256, 65535, 0x7fffffff, 0x80000000, 0xffffffff, -1, -77, 123456789, 0xdeadbeef }
for _, f in ipairs({ "band", "bor", "bxor", "lshift", "rshift", "arshift", "rol", "ror" }) do
  for _, a in ipairs(v) do
    for _, b in ipairs(v) do
      local x, y = J[f](a, b), M[f](a, b)
      assert(x == y, ("%s(%s, %s): %s, not %s"):format(f, a, b, tostring(y), tostring(x)))
    end
  end
end
for _, a in ipairs(v) do
  assert(J.bnot(a) == M.bnot(a) and J.tobit(a) == M.tobit(a) and J.band(a) == M.band(a))
end
assert(
  J.band(255, 15, 9) == M.band(255, 15, 9)
    and J.bor(1, 2, 4, 8) == M.bor(1, 2, 4, 8)
    and J.bxor(1, 3, 7) == M.bxor(1, 3, 7)
)
print("bit ok")
