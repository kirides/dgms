-- Little-endian reader over a Lua string, 0-based offsets.
-- Plain string.byte only (no FFI), so it also runs on PUC Lua builds such as the web port.
local rest = require("src.slice").rest
local Bytes = {}
Bytes.__index = Bytes

function Bytes.new(s)
  rest()
  return setmetatable({ s = s, n = #s }, Bytes)
end

function Bytes:u8(o) return (self.s:byte(o + 1)) end
function Bytes:u16(o)
  local a, b = self.s:byte(o + 1, o + 2)
  return a + b * 256
end

function Bytes:u32(o)
  local a, b, c, d = self.s:byte(o + 1, o + 4)
  return a + b * 256 + c * 65536 + d * 16777216
end

function Bytes:s8(o)
  local v = self:u8(o)
  return v >= 128 and v - 256 or v
end

function Bytes:s16(o)
  local v = self:u16(o)
  return v >= 32768 and v - 65536 or v
end

-- bytes [a, e) as a string
function Bytes:slice(a, e) return self.s:sub(a + 1, e) end
function Bytes:str(o, n) return self.s:sub(o + 1, o + n) end
return Bytes
