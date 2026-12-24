-- Fonts of the games, dat/font/<name>.ntt: {u32 bytes that follow the size, u16 width, u16 height}, then per character
-- code (the game's charset) {u16 advance, tiles of 8 x 8 pixels with 4 bits each, left to right, then down}. The values
-- of the pixels are places in a palette; the letters use one value for themselves and one or more for their edge.
local Bytes = require("src.rom.bytes")
local bit = require("bit")
local M = { cols = 32 }

-- The fonts have a block in place of letters that English does not need. Those with a mark are made from their own
-- letter, "ß" from the measures of "B". Points of a mark: x from the left or, below 0, from the right end of the
-- letter; y above its top.
local DOTS, ACUTE, GRAVE, HAT =
  { { 0, 2 }, { -1, 2 } }, { { 1, 2 }, { 2, 3 } }, { { 2, 2 }, { 1, 3 } }, { { 0, 2 }, { 1, 3 }, { 2, 2 } }
local MARKED = {}
for own, m in pairs({
  ["AÄOÖUÜaäoöuüeëEË"] = DOTS,
  ["AÁEÉOÓUÚaáeéoóuú"] = ACUTE,
  ["AÀEÈOÒUÙaàeèoòuù"] = GRAVE,
  ["AÂEÊOÔUÛaâeêoôuû"] = HAT,
}) do
  for base, letter in own:gmatch("(%a)([\194-\244][\128-\191]*)") do
    MARKED[letter] = { base, m }
  end
end

-- value(code, x, y) of a letter there is; free(code): is it only a block? Returns { [code] = { [y * w + x] = value } }
-- of the letters made, and removes the others from f.code.
local function complete(f, value, free)
  local made, w, h = {}, f.w, f.h
  local function edge(v) return v == 0 or v == f.edge end
  -- What is one of the two values: the edge is beside every line, so find the places beside a pixel that are never
  -- clear
  local round, count = {}, {}
  local function each(code, fn)
    for y = 0, h - 1 do
      for x = 0, w - 1 do
        local v = value(code, x, y)
        if v ~= 0 then fn(x, y, v) end
      end
    end
  end
  if f.code.I and f.code.H then
    for _, l in ipairs({ "H", "I", "T", "L" }) do
      if f.code[l] then
        each(f.code[l], function(x, y, v)
          for _, d in ipairs({ { 0, 1 }, { 0, -1 }, { 1, 0 }, { -1, 0 }, { 1, 1 } }) do
            local X, Y = x + d[1], y + d[2]
            local clear = X >= 0 and Y >= 0 and X < w and Y < h and value(f.code[l], X, Y) == 0
            count[v] = count[v] or { 0, 0 }
            count[v][1] = count[v][1] + (clear and 1 or 0)
            count[v][2] = count[v][2] + 1
          end
        end)
      end
    end
    local values, most = 0, -1
    for v, n in pairs(count) do
      values = values + 1
      if n[1] / n[2] > most then
        most, f.edge = n[1] / n[2], v
      end
    end
    if values < 2 then f.edge = nil end
    if f.edge then
      for dy = -1, 1 do
        for dx = -1, 1 do
          local always = dx ~= 0 or dy ~= 0
          for _, l in ipairs({ "H", "I", "T", "L" }) do
            if f.code[l] then
              each(f.code[l], function(x, y, v)
                local X, Y = x + dx, y + dy
                if v ~= f.edge and X >= 0 and Y >= 0 and X < w and Y < h and value(f.code[l], X, Y) == 0 then
                  always = false
                end
              end)
            end
          end
          if always then round[#round + 1] = { dx, dy } end
        end
      end
    end
  end
  local function put(p, x, y, v)
    if x < 0 or y < 0 or x >= w or y >= h then return end
    p[y * w + x] = v
    for _, d in ipairs(round) do
      local X, Y = x + d[1], y + d[2]
      if X >= 0 and Y >= 0 and X < w and Y < h and (p[Y * w + X] or 0) == 0 then p[Y * w + X] = f.edge end
    end
  end
  -- Left, right, top and bottom of a letter without its edge, and the value it begins a row with
  local function size(code)
    local s = { l = w, r = -1, row = {} }
    each(code, function(x, y, v)
      if edge(v) then return end
      s.t, s.b, s.row[y] = s.t or y, y, s.row[y] or v
    end)
    each(code, function(x, y, v)
      if not edge(v) and y < s.b then
        s.l, s.r = math.min(s.l, x), math.max(s.r, x)
      end
    end)
    return s
  end
  local todo = {}
  for text, code in pairs(f.code) do
    if free(code) then todo[#todo + 1] = { text, code } end
  end
  for _, t in ipairs(todo) do
    local text, code = t[1], t[2]
    local m = MARKED[text] or text == "\195\159" and { "B" }
    local base = m and f.code[m[1]]
    if not base or free(base) then
      f.code[text] = nil
    else
      local p, s = {}, size(base)
      if m[2] then
        each(base, function(x, y, v) p[y * w + x] = v end)
        for _, d in ipairs(m[2]) do
          put(p, d[1] < 0 and s.r + 1 + d[1] or s.l + d[1], s.t - d[2], s.row[s.t])
        end
      else
        local mid = s.t + math.floor((s.b - s.t) / 2)
        for y = s.t, s.b do
          local v = s.row[y] or s.row[s.t]
          if y > s.t then put(p, s.l, y, v) end
          if y == s.t then
            for x = s.l + 1, s.r - 1 do
              put(p, x, y, v)
            end
          elseif y == mid or y == s.b then
            put(p, s.r - 1, y, v)
          else
            put(p, s.r, y, v)
          end
        end
      end
      made[code], f.advance[code] = p, f.advance[base]
    end
  end
  return made
end

-- Returns { w, h (of a cell), count, advance = { [code] = pixels }, code = { [text] = code }, rgba(colours) -> pixels,
-- width, height }. colours: value -> { r, g, b }, 0 to 1; values without one stay clear. The picture has 32 cells in a
-- row.
function M.load(s, charset)
  local r = Bytes.new(s)
  local w, h = r:u16(4), r:u16(6)
  local size = 2 + w * h / 2
  local f = { w = w, h = h, count = math.floor((r.n - 8) / size), advance = {}, code = {} }
  for i = 0, f.count - 1 do
    f.advance[i] = r:u16(8 + i * size)
  end
  for code, text in pairs(charset or {}) do
    if code < f.count and (not f.code[text] or code < f.code[text]) then f.code[text] = code end
  end
  f.width, f.height = M.cols * w, math.ceil(f.count / M.cols) * h
  local made = {}
  local function value(i, x, y)
    if made[i] then return made[i][y * w + x] or 0 end
    local b = r:u8(
      8 + i * size + 2 + (math.floor(y / 8) * (w / 8) + math.floor(x / 8)) * 32 + (y % 8) * 4 + math.floor(x % 8 / 2)
    )
    return x % 2 == 1 and bit.rshift(b, 4) or bit.band(b, 15)
  end
  -- A picture that stands in four places or more is the block for "no such letter"
  local function look(i) return r:str(8 + i * size + 2, size - 2) end
  local times = {}
  for i = 0, f.count - 1 do
    local s = look(i)
    times[s] = (times[s] or 0) + 1
  end
  made = complete(f, value, function(i)
    local s = look(i)
    return times[s] >= 4 and s:find("[^%z]") ~= nil
  end)
  function f.rgba(colours)
    local clear, c, out = string.char(0, 0, 0, 0), {}, {}
    for v, p in pairs(colours) do
      c[v] = string.char(math.floor(p[1] * 255 + 0.5), math.floor(p[2] * 255 + 0.5), math.floor(p[3] * 255 + 0.5), 255)
    end
    for y = 0, f.height - 1 do
      for x = 0, f.width - 1 do
        local i, X, Y = math.floor(y / h) * M.cols + math.floor(x / w), x % w, y % h
        out[#out + 1] = i < f.count and c[value(i, X, Y)] or clear
      end
    end
    return table.concat(out)
  end
  return f
end

-- Colours, dat/font/<name>.ntp: u32 size, then 16 colours. Returns them by pixel value, without 0.
function M.palette(s)
  local r, out = Bytes.new(s), {}
  for v = 1, 15 do
    local c = r:u16(4 + 2 * v)
    out[v] = { bit.band(c, 31) / 31, bit.band(bit.rshift(c, 5), 31) / 31, bit.band(bit.rshift(c, 10), 31) / 31 }
  end
  return out
end

return M
