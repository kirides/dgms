-- Texts of a ROM, read many codes at a time, are what one gets code by code:  luajit tests/test_text.lua
package.path = "./?.lua;" .. package.path
local read, Bytes = require("src.rom.text"), require("src.rom.bytes")
local cs = { unset = { none = true } }
for u = 1, 700 do
  cs[u] = u % 7 ~= 0 and string.char(97 + u % 26) or nil
end
for i, c in ipairs({ "n", "o", "e" }) do
  cs[800 + i] = c
end
local function pack(codes)
  local out = {}
  for i, u in ipairs(codes) do
    out[i] = string.char(u % 256, math.floor(u / 256))
  end
  return table.concat(out)
end
local function slowly(r, q, stop)
  local out = {}
  while not stop or q < stop do
    local u = r:u16(q)
    q = q + 2
    if u == 0xFFFF then break end
    out[#out + 1] = u >= 0xFFE0 and (u >= 0xFFFD and "\n" or " ") or cs[u] or ""
  end
  return table.concat(out), q
end
math.randomseed(5)
for _ = 1, 3000 do
  local codes, n = {}, math.random(0, 400)
  for i = 1, n do
    local k = math.random(20)
    -- 0xFF in both halves of neighbours looks like the end when it is not
    codes[i] = k == 1 and math.random(0xFFE0, 0xFFFE) or k == 2 and 0xFF10 or k == 3 and 0x02FF or math.random(0, 720)
  end
  codes[n + 1], codes[n + 2] = 0xFFFF, 5
  for at = 0, 1 do
    local r = Bytes.new(("x"):rep(at) .. pack(codes))
    local stop = math.random(3) == 1 and at + math.random(0, 2 * n + 2) or nil
    local text, after = read(r, at, stop, cs)
    local want, where = slowly(r, at, stop)
    assert(text == want and after == where)
  end
end
assert(read(Bytes.new(pack({ 801, 802, 801, 803, 0xFFFF })), 0, nil, cs) == "")
assert(not pcall(read, Bytes.new(pack({ 1, 2, 3 })), 0, nil, cs), "a text without an end")
local said = read(Bytes.new(pack({ 1, 0xFFE3, 0xFFFD, 2, 0xFFFE, 3 })), 0, nil, cs, function(u) return "<" .. u .. ">" end)
assert(said == "b<65507>\nc")
print("texts: ok")
