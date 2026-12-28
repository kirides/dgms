-- Keeps what was made of late, so that it need not be made again, but not all of it for ever: without a limit the
-- pictures of every Digimon ever seen would stay in memory. What was used a moment ago always stays, also above the
-- limit: a screen that shows more than that must not make its pictures anew for each frame.
--   local c = Cache.new(40)   c:get(key) -> value or nil   c:put(key, value) -> value   c:clear()
-- Whoever still holds a value that has gone from here can go on using it.
--   Cache.images(160, function() return bytes end)
-- is one for images, which is also limited by their size on the graphics card. Those that go are freed before the next
-- frame, so that nobody may hold one for longer than the frame he got it in.
--   Cache.sized(40, 16 * 2 ^ 20, function(value) return bytes end, free)
-- is one that is also limited by the size of its values; free(value), if there is one, is called for each that goes.
local C = {}
C.__index = C
local RECENT = 120 -- frames
local BYTES = { rgb5a1 = 2, DXT1 = 0.5 } -- for a px, 4 otherwise
local now, gone = 0, {}
local ofImages = setmetatable({}, { __mode = "k" })

-- Once for each frame, by main.lua. Where nobody calls it nothing goes away.
function C.tick()
  now = now + 1
  for i = #gone, 1, -1 do
    gone[i]:release()
    gone[i] = nil
  end
end

-- For who goes through many things at once and needs none of them again: nothing counts as used a moment ago
function C.age() now = now + RECENT + 1 end

function C.new(most) return setmetatable({ most = most, count = 0, bytes = 0, recent = RECENT, held = {} }, C) end

function C.images(most, limit)
  local c = C.new(most)
  c.limit, c.recent = limit, 10 -- what is on the screen is asked for in each frame
  ofImages[c] = true
  return c
end

function C.sized(most, limit, size, free)
  local c = C.new(most)
  c.limit, c.size, c.free = function() return limit end, size, free
  return c
end

-- Bytes on the graphics card and number of all images that are kept in this way
function C.total()
  local bytes, count = 0, 0
  for c in pairs(ofImages) do
    bytes = bytes + c.bytes
    for _, h in pairs(c.held) do
      if h.value then count = count + 1 end
    end
  end
  return bytes, count
end

function C:get(key)
  local h = self.held[key]
  if not h then return nil end
  h.at = now
  return h.value
end

function C:put(key, value)
  local h = self.held[key]
  if h then
    if h.value == value then
      h.at = now
      return value
    end
    self:drop(key)
  end
  local size = self.size and value and self.size(value)
    or not self.size and self.limit and value and value:getWidth() * value:getHeight() * (BYTES[value:getFormat()] or 4)
    or 0
  self.bytes = self.bytes + size
  if self.count >= self.most or self.limit and self.bytes > self.limit() then self:thin() end
  self.held[key], self.count = { value = value, at = now, size = size }, self.count + 1
  return value
end

-- Down to three quarters, the oldest first, so that this is not done for each new one
function C:thin()
  local old, most, bytes = {}, math.floor(self.most * 3 / 4), self.limit and self.limit() * 3 / 4
  for key, h in pairs(self.held) do
    if now - h.at > self.recent then old[#old + 1] = { key, h.at } end
  end
  table.sort(old, function(a, b) return a[2] < b[2] end)
  for _, o in ipairs(old) do
    if self.count <= most and (not bytes or self.bytes <= bytes) then return end
    self:drop(o[1])
  end
end

function C:drop(key)
  local h = self.held[key]
  self.held[key], self.count, self.bytes = nil, self.count - 1, self.bytes - h.size
  if ofImages[self] and h.value then gone[#gone + 1] = h.value end
  if self.free and h.value then self.free(h.value) end
end

function C:clear()
  for key in pairs(self.held) do
    self:drop(key)
  end
end

return C
