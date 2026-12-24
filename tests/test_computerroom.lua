-- The commands of the opening of World DS on an invented script, and how colours go dark:
-- luajit tests/test_computerroom.lua
package.path = "./?.lua;" .. package.path
require("tests.utf8stub")
love = love or { graphics = {}, math = { random = math.random }, filesystem = {}, timer = {} }
local Bytes = require("src.rom.bytes")
local Script = require("src.rom.mapscript")
local ops = {
  [0x03] = 0,
  [0x05] = 1,
  [0x18] = 0,
  [0x93] = 3,
  [0x94] = 1,
  [0xB7] = 6,
  [0xBB] = 0,
  [0xBD] = 1,
  [0x11A] = 1,
  [0x11C] = 1,
  [0x11E] = 1,
  [0x152] = 6,
  [0x153] = 6,
}
local code, size = {}, 0
local function add(...)
  for _, v in ipairs({ ... }) do
    code[#code + 1] = string.char(v % 256, math.floor(v / 256))
    size = size + 2
  end
end
local NONE = 0xFFFF
add(0xBD, 3, 0x18) -- a side script plays another animation of the sprite the main one has shown
local start = size
add(0x11E, 174, 0x11A, 0)
add(0xB7, 1081, 128, 96, 0, NONE, NONE)
add(0x93, 0, 0, 0, 0x94, 0)
add(0xBB, 0xBD, 1) -- without a sprite it does nothing
add(0x153, 0, 256, 0, 2, 1, NONE)
add(0x153, 0x900, 256, 0, 2, 1, 0)
add(0x152, 0xA00, 768, 0, 1, 1, 0)
add(0x11C, 0, 0x03)

local got = {}
local function note(name, ...)
  local line = { name }
  for _, v in ipairs({ ... }) do
    line[#line + 1] = type(v) == "table" and "it" or tostring(v)
  end
  got[#got + 1] = table.concat(line, " ")
end
local host = setmetatable({}, {
  __index = function(_, name)
    return function(_, ...) note(name, ...) end
  end,
})
local env = { code = Bytes.new(table.concat(code)), ops = ops, start = start, host = host, flags = {}, vars = {} }
local run = Script.new(env)
local waits = {}
for _ = 1, 20 do
  local q = run:resume()
  if q.type == "wait" then waits[#waits + 1] = q.ticks end
  if q.type == "stop" then break end
end
assert(table.concat(got, "\n") == table.concat({
  "panel 174",
  "top effect it 1081 128 96 false",
  "top effectAnim it 3",
  "top effectGone it",
  "blacken back 1 2",
  "top blacken people 1 1",
  "top fade true",
}, "\n"), table.concat(got, "\n"))
assert(table.concat(waits, " ") == "65 33", "only the last of several fades is waited for")

-- 32 steps to black, and it stays so
local Events = require("src.events")
local e = setmetatable({}, { __index = Events })
assert(e:shaded("back") == 0)
e:blacken("back", 1, 2)
local s = e.shades.back
s.at = 1
assert(e:shaded("back") == 0)
s.at = 32
assert(math.abs(e:shaded("back") - 16 / 31) < 1e-9 and e:shaded("people") == 0)
s.at = 500
assert(e:shaded("back") == 1)
print("computer room ok")
