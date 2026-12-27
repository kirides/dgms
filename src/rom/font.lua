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
  local given = f.edge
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
    f.edge = given or f.edge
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

-- The font with letters made for the free places, and its picture; value(code, x, y) of what is there
local function drawn(f, value, free)
  local w, h = f.w, f.h
  f.width, f.height = M.cols * w, math.ceil(f.count / M.cols) * h
  local made = complete(f, value, free)
  f.value, f.made = value, made -- as the ROM has them, and those made here
  function f.rgba(colours)
    local clear, c, out = string.char(0, 0, 0, 0), {}, {}
    for v, p in pairs(colours) do
      c[v] = string.char(math.floor(p[1] * 255 + 0.5), math.floor(p[2] * 255 + 0.5), math.floor(p[3] * 255 + 0.5), 255)
    end
    for y = 0, f.height - 1 do
      for x = 0, f.width - 1 do
        local i, X, Y = math.floor(y / h) * M.cols + math.floor(x / w), x % w, y % h
        local there = i < f.count and X < (f.shows and f.shows[i] or w)
        out[#out + 1] = there and c[made[i] and (made[i][Y * w + X] or 0) or value(i, X, Y)] or clear
      end
    end
    return table.concat(out)
  end
  return f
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
  f.given = f.count
  local function value(i, x, y)
    local b = r:u8(
      8 + i * size + 2 + (math.floor(y / 8) * (w / 8) + math.floor(x / 8)) * 32 + (y % 8) * 4 + math.floor(x % 8 / 2)
    )
    return x % 2 == 1 and bit.rshift(b, 4) or bit.band(b, 15)
  end
  -- Fonts with charset.centred have narrow letters in the middle of the cell, but the advance is that of their ink. They
  -- are shown from the left as in the others; f.value stays what the ROM has.
  local left = {}
  for i = 0, charset and charset.centred and f.count - 1 or -1 do
    for x = w - 1, 0, -1 do
      for y = 0, h - 1 do
        if value(i, x, y) ~= 0 then left[i] = x end
      end
    end
  end
  local function shown(i, x, y)
    x = x + (left[i] or 0)
    return x < w and value(i, x, y) or 0
  end
  -- A picture that stands in four places or more is the block for "no such letter"
  local function look(i) return r:str(8 + i * size + 2, size - 2) end
  local times = {}
  for i = 0, f.count - 1 do
    local picture = look(i)
    times[picture] = (times[picture] or 0) + 1
  end
  drawn(f, shown, function(i)
    local picture = look(i)
    return times[picture] >= 4 and picture:find("[^%z]") ~= nil
  end)
  f.value = value
  return f
end

-- A font of Nintendo's own format (NFTR), as Digimon Story: Lost Evolution has them; the same table as load answers. A
-- letter's picture is only as wide as its ink: blocks CGLP (pictures), CWDH (space before, width, advance), CMAP (which
-- code has which picture). decode(bytes of a Shift-JIS letter) -> text. Letters with a mark are made as in load;
-- edge: the value of the edge, where a letter has more than two.
function M.nftr(s, decode, edge)
  local r = Bytes.new(s)
  local cell, widths, map = r:u32(0x20) - 8, r:u32(0x24) - 8, r:u32(0x28)
  local w, h, size, bits = r:u8(cell + 8), r:u8(cell + 9), r:u16(cell + 10), r:u8(cell + 14)
  local count = math.floor((r:u32(cell + 4) - 16) / size)
  if bits == 1 then edge = nil end -- letters without one
  local f = { w = w + 2, h = h, count = count, edge = edge, advance = {}, code = {}, given = count }
  local left = {}
  f.shows = {} -- the console draws no more columns of a letter than this
  while widths > 0 do
    for i = r:u16(widths + 8), math.min(r:u16(widths + 10), count - 1) do
      local at = widths + 16 + 3 * (i - r:u16(widths + 8))
      left[i], f.shows[i], f.advance[i] = r:s8(at), r:s8(at) + r:u8(at + 1), r:u8(at + 2)
    end
    local after = r:u32(widths + 12)
    widths = after > 0 and after - 8 or 0
  end
  for i = 0, count - 1 do
    left[i], f.advance[i] = left[i] or 0, f.advance[i] or w
  end
  local function has(code, i)
    if i >= count then return end
    local bytes = code < 256 and string.char(code) or string.char(math.floor(code / 256), code % 256)
    local ok, text = pcall(decode, bytes)
    if ok and text and text ~= "" and not f.code[text] then f.code[text] = i end
  end
  while map > 0 do
    local at = map - 8
    local first, last, kind = r:u16(at + 8), r:u16(at + 10), r:u16(at + 12)
    if kind == 0 then
      for c = first, last do
        has(c, r:u16(at + 20) + c - first)
      end
    elseif kind == 1 then
      for c = first, last do
        has(c, r:u16(at + 20 + 2 * (c - first)))
      end
    else
      for k = 0, r:u16(at + 20) - 1 do
        has(r:u16(at + 22 + 4 * k), r:u16(at + 24 + 4 * k))
      end
    end
    map = r:u32(at + 16)
  end
  -- the Japanese ones have only the wide forms of our letters and digits, U+FF01 on
  for c = 0x21, 0x7E do
    local o, ch = c - 0x20, string.char(c)
    local wide = "\239" .. string.char(o < 64 and 0xBC or 0xBD, 0x80 + o % 64)
    f.code[ch] = f.code[ch] or f.code[wide]
  end
  f.code[" "] = f.code[" "] or f.code["\227\128\128"]
  -- What stands for a letter that is missing, FINF: in some it is empty and also the space
  local other = r:u16(0x1A)
  local empty = other < count and not r:str(cell + 16 + other * size, size):find("[^%z]")
  if empty and not f.code[" "] then
    f.code[" "], f.missing = other, other
  end
  local function value(i, x, y)
    x = x - left[i]
    if i >= count or x < 0 or x >= w or i == f.code[" "] then return 0 end -- some have a block for the space
    local at = (y * w + x) * bits
    local o, shift = cell + 16 + i * size + math.floor(at / 8), 16 - bits - at % 8 -- a pixel may lie in two bytes
    return bit.band(bit.rshift(r:u8(o) * 256 + (o + 1 < r.n and r:u8(o + 1) or 0), shift), 2 ^ bits - 1)
  end
  local function free(letter)
    if not f.code[letter] then
      f.code[letter], left[f.count], f.advance[f.count] = f.count, 0, w
      f.count = f.count + 1
    end
  end
  free("\195\159")
  for letter in pairs(MARKED) do
    free(letter)
  end
  return drawn(f, value, function(i) return i >= count end)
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
