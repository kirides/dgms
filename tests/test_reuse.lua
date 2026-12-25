-- Lists whose entries are used again (src/reuse.lua) and what else makes no garbage. Run: luajit tests/test_reuse.lua
package.path = "./?.lua;" .. package.path
local R = require("src.reuse")

local list = R.clear(nil)
local a, b = R.add(list), R.add(list)
a.x, b.x = 2, 1
table.sort(list, function(p, q) return p.x < q.x end)
assert(#list == 2 and list[1] == b and list[2] == a)
assert(R.clear(list) == list and #list == 0 and next(list) == "spare")
local c = R.box(list, 1, 2, 3, 4)
assert(#list == 1 and (c == a or c == b) and c[1] == 1 and c[4] == 4)
assert(R.add(list) ~= c, "no entry stands in the list twice")
local plain = { { 1 }, { 2 } } -- one that somebody else made
assert(#R.clear(plain) == 0 and R.add(plain)[1])

-- LZ77 and RLE with files larger than the table they go through, against a simple version
local Lz = require("src.rom.lz")
local function header(kind, n) return string.char(kind, n % 256, math.floor(n / 256) % 256, math.floor(n / 65536)) end
math.randomseed(1)
for _, size in ipairs({ 1, 300, 4096, 16383, 16384, 16385, 50000 }) do
  local want, packed, o = {}, {}, 0
  while o < size do
    local flags, body = 0, {}
    for i = 7, 0, -1 do
      if o > 0 and math.random() < 0.5 then
        local back, n = math.random(1, math.min(o, 4096)), math.random(3, 18)
        flags = flags + 2 ^ i
        body[#body + 1] = string.char((n - 3) * 16 + math.floor((back - 1) / 256), (back - 1) % 256)
        for _ = 1, n do
          o = o + 1
          want[o] = want[o - back]
        end
      else
        o = o + 1
        want[o] = string.char(math.random(0, 255))
        body[#body + 1] = want[o]
      end
    end
    packed[#packed + 1] = string.char(flags) .. table.concat(body)
  end
  assert(Lz.decomp(header(0x10, size) .. table.concat(packed)) == table.concat(want, "", 1, size), size)
  local runs = {}
  for i = 1, math.ceil(size / 130) do
    runs[i] = string.char(255, i % 256)
  end
  local all = Lz.decomp(header(0x30, size) .. table.concat(runs))
  assert(#all == size and all:byte(size) == math.ceil(size / 130) % 256)
end

-- Texts: values of one text must not stay for the next
local fill = require("src.lang").fill
assert(fill("{1} {2:+d} {1|day|days}", 1, 5) == "1 +5 day")
assert(fill("{1} {2}", 7) == "7 nil" and fill("as it is") == "as it is")
print("reuse ok")
