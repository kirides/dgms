-- A ROM that stays in its file: the same methods as src/rom/bytes.lua, but only what is asked for is read. What the
-- program looks at all the time (its own tables, the list of files) is kept in memory, of the rest the last few pages.
--   R.new(read, size, close): read(offset, n) gives bytes, fewer at the end of the file
--   R.file(f): from an open file, of LÖVE or of Lua
local bytes = require("src.rom.bytes")
local rest = require("src.slice").rest
local R = {}
R.__index = R
R.times, R.reading = 0, 0 -- how often the file was read, and the seconds that took
for _, name in ipairs({ "u16", "u32", "s8", "s16" }) do
  R[name] = bytes[name]
end
local PAGE, KEEP = 0x4000, 32
local EXTRA = 0x400 -- pages overlap by this much, so that short pieces never lie across two

function R.new(read, size, close)
  local self = setmetatable(
    { read = read, n = size, close = close, kept = {}, pages = {}, count = 0, clock = 0, s = "", from = 0, to = 0 },
    R
  )
  local head = read(0, 0x200)
  assert(#head == 0x200, "This is no ROM: the file is too small.")
  local h = bytes.new(head)
  local function keep(at, n)
    if n > 0 and at + n <= size then self.kept[#self.kept + 1] = { s = read(at, n), from = at, to = at + n } end
  end
  keep(0, 0x200)
  keep(h:u32(0x20), h:u32(0x2C)) -- the main program with its tables
  keep(h:u32(0x40), h:u32(0x44))
  keep(h:u32(0x48), h:u32(0x4C)) -- names and places of the files
  return self
end

function R.file(f)
  local lua = io.type(f)
  local size = lua and f:seek("end") or f:getSize()
  local clock = love and love.timer and love.timer.getTime or os.clock
  return R.new(function(at, n)
    local start = clock()
    if lua then
      f:seek("set", at)
    else
      f:seek(at)
    end
    local s = n > 0 and f:read(n) or ""
    R.times, R.reading = R.times + 1, R.reading + clock() - start
    rest()
    return s
  end, size, function() f:close() end)
end

-- Makes s, from, to the piece that holds n bytes at o; n is at most EXTRA.
local function find(self, o, n)
  local p
  for _, k in ipairs(self.kept) do
    if o >= k.from and o + n <= k.to then
      p = k
      break
    end
  end
  if not p then
    local i = math.floor(o / PAGE)
    p = self.pages[i]
    if not p then
      if self.count >= KEEP then
        local old
        for k, q in pairs(self.pages) do
          if not old or q.used < self.pages[old].used then old = k end
        end
        self.pages[old], self.count = nil, self.count - 1
      end
      local s = o >= 0 and self.read(i * PAGE, PAGE + EXTRA) or ""
      p = { s = s, from = i * PAGE, to = i * PAGE + #s }
      self.pages[i], self.count = p, self.count + 1
    end
    self.clock = self.clock + 1
    p.used = self.clock
  end
  self.s, self.from, self.to = p.s, p.from, p.to
end

function R:u8(o)
  if o < self.from or o >= self.to then find(self, o, 1) end
  return (self.s:byte(o - self.from + 1))
end

function R:u16(o)
  if o < self.from or o + 2 > self.to then find(self, o, 2) end
  local a, b = self.s:byte(o - self.from + 1, o - self.from + 2)
  return a + b * 256
end

function R:u32(o)
  if o < self.from or o + 4 > self.to then find(self, o, 4) end
  local a, b, c, d = self.s:byte(o - self.from + 1, o - self.from + 4)
  return a + b * 256 + c * 65536 + d * 16777216
end

function R:str(o, n)
  if n <= 0 then return "" end
  if o < self.from or o + n > self.to then
    if n > EXTRA then
      for _, k in ipairs(self.kept) do
        if o >= k.from and o + n <= k.to then return k.s:sub(o - k.from + 1, o - k.from + n) end
      end
      return self.read(o, n)
    end
    find(self, o, n)
  end
  return self.s:sub(o - self.from + 1, o - self.from + n)
end

function R:slice(a, e) return self:str(a, e - a) end

-- The bytes [a, e) as a reader of its own that counts from 0, for a file with files in it
local View = {}
View.__index = View
for _, name in ipairs({ "u8", "u16", "u32", "s8", "s16" }) do
  View[name] = function(self, o) return self.r[name](self.r, o + self.at) end
end

function View:str(o, n) return self.r:str(o + self.at, math.min(n, self.n - o)) end
function View:slice(a, e) return self:str(a, e - a) end
function R:view(a, e) return setmetatable({ r = self, at = a, n = e - a }, View) end

return R
