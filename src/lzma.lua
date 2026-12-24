-- Unpacks LZMA and LZMA2, the methods of .7z, in plain Lua: LÖVE has no function for them. What was written is kept as
-- strings of BLOCK bytes, since a table of every byte would take many times the memory.
--   L.new(step) returns a decoder: d.lzma(s, at, properties, size), d.lzma2(s, at), which return true when the data is
--     damaged, and d.result(); step(n) is called now and then, n = bytes
--   written so far.
local L = {}
local floor, char, unpack = math.floor, string.char, unpack or table.unpack
local BLOCK, HALF, TOP, PIECE = 4096, 1024, 2 ^ 24, 4096 * 32

local function fill(t, n)
  for i = 0, n - 1 do
    t[i] = HALF
  end
  return t
end

function L.new(step)
  local s, at, range, code = "", 1, 0, 0 -- what is read
  local blocks, count, cur, n, total, base = {}, 0, {}, 0, 0, 0 -- what is written; base: where the dictionary begins
  local lc, lp, pb = 0, 0, 0
  local literal, isMatch, isRep, isG0, isG1, isG2, isLong, slots, special, align =
    {}, {}, {}, {}, {}, {}, {}, {}, {}, {}
  local lengths, repLengths = {}, {}
  local state, rep0, rep1, rep2, rep3 = 0, 0, 0, 0, 0

  local function put(b)
    n = n + 1
    cur[n] = b
    total = total + 1
    if n == BLOCK then
      count = count + 1
      blocks[count], n = char(unpack(cur, 1, BLOCK)), 0
      if step and total % PIECE == 0 then step(total) end
    end
  end
  -- The byte d places back, d from 1
  local function back(d)
    local p = total - d
    local k = floor(p / BLOCK)
    if k == count then return cur[p - k * BLOCK + 1] end
    return (blocks[k + 1]:byte(p - k * BLOCK + 1))
  end

  local function bit(t, i)
    if range < TOP then
      range = range * 256
      code = code * 256 + (s:byte(at) or 0)
      at = at + 1
    end
    local p = t[i]
    local bound = floor(range / 2048) * p
    if code < bound then
      range = bound
      t[i] = p + floor((2048 - p) / 32)
      return 0
    end
    range, code = range - bound, code - bound
    t[i] = p - floor(p / 32)
    return 1
  end
  local function tree(t, from, bits)
    local m = 1
    for _ = 1, bits do
      m = m * 2 + bit(t, from + m)
    end
    return m - 2 ^ bits
  end
  local function reverse(t, from, bits)
    local m, v, k = 1, 0, 1
    for _ = 1, bits do
      local b = bit(t, from + m)
      m = m * 2 + b
      v = v + b * k
      k = k * 2
    end
    return v
  end
  local function direct(bits)
    local v = 0
    for _ = 1, bits do
      if range < TOP then
        range = range * 256
        code = code * 256 + (s:byte(at) or 0)
        at = at + 1
      end
      range = floor(range / 2)
      if code >= range then
        code = code - range
        v = v * 2 + 1
      else
        v = v * 2
      end
    end
    return v
  end
  -- Tables of a length: 0 and 1 the choices, from 2 on 16 short trees of 8, 16 middle ones, a long one of 256
  local function length(t, ps)
    if bit(t, 0) == 0 then return 2 + tree(t, 2 + ps * 8, 3) end
    if bit(t, 1) == 0 then return 10 + tree(t, 130 + ps * 8, 3) end
    return 18 + tree(t, 258, 8)
  end

  local function reset()
    fill(literal, 0x300 * 2 ^ (lc + lp))
    fill(isMatch, 192)
    fill(isRep, 12)
    fill(isG0, 12)
    fill(isG1, 12)
    fill(isG2, 12)
    fill(isLong, 192)
    fill(slots, 256)
    fill(special, 128)
    fill(align, 16)
    fill(lengths, 514)
    fill(repLengths, 514)
    state, rep0, rep1, rep2, rep3 = 0, 0, 0, 0, 0
  end
  local function properties(b)
    lc = b % 9
    b = floor(b / 9)
    lp = b % 5
    pb = floor(b / 5)
  end
  local function start()
    code = 0
    for i = 1, 4 do
      code = code * 256 + (s:byte(at + i) or 0)
    end -- the first byte is always 0
    at, range = at + 5, 2 ^ 32 - 1
  end

  -- Writes until there are `stop` bytes.
  local function run(stop)
    local posMask, lpMask, lcTop, lcMul = 2 ^ pb, 2 ^ lp, 2 ^ (8 - lc), 2 ^ lc
    while total < stop do
      local here = total - base
      local ps = here % posMask
      if bit(isMatch, state * 16 + ps) == 0 then
        local from = 0
        if here > 0 then from = 0x300 * (here % lpMask * lcMul + floor(back(1) / lcTop)) end
        local m = 1
        if state >= 7 then
          local match = back(rep0 + 1)
          repeat
            local mb = match >= 128 and 1 or 0
            match = match * 2 % 256
            local b = bit(literal, from + (1 + mb) * 256 + m)
            m = m * 2 + b
          until mb ~= b or m >= 256
        end
        while m < 256 do
          m = m * 2 + bit(literal, from + m)
        end
        put(m - 256)
        state = state < 4 and 0 or state < 10 and state - 3 or state - 6
      else
        local len
        if bit(isRep, state) == 0 then
          rep3, rep2, rep1 = rep2, rep1, rep0
          len = length(lengths, ps)
          state = state < 7 and 7 or 10
          local slot = tree(slots, (len < 6 and len - 2 or 3) * 64, 6)
          if slot < 4 then
            rep0 = slot
          else
            local bits = floor(slot / 2) - 1
            local v = (2 + slot % 2) * 2 ^ bits
            if slot < 14 then
              rep0 = v + reverse(special, v - slot, bits)
            else
              rep0 = v + direct(bits - 4) * 16
              rep0 = rep0 + reverse(align, 0, 4)
            end
          end
          if rep0 == 2 ^ 32 - 1 then return end -- the mark at the end
        elseif bit(isG0, state) == 0 then
          if bit(isLong, state * 16 + ps) == 0 then
            state = state < 7 and 9 or 11
            len = 1
          end
        else
          local d
          if bit(isG1, state) == 0 then
            d = rep1
          else
            if bit(isG2, state) == 0 then
              d = rep2
            else
              d = rep3
              rep3 = rep2
            end
            rep2 = rep1
          end
          rep1, rep0 = rep0, d
        end
        if not len then
          len = length(repLengths, ps)
          state = state < 7 and 8 or 11
        end
        if rep0 >= here then return end
        local d = rep0 + 1
        if len > stop - total then len = stop - total end
        for _ = 1, len do
          put(back(d))
        end
      end
    end
  end

  local D = {}
  function D.lzma(from, place, props, size)
    s, at = from, place
    if props >= 225 then return true end
    properties(props)
    reset()
    start()
    run(size)
    return total ~= size
  end
  function D.lzma2(from, place)
    s, at = from, place
    while true do
      local c = s:byte(at)
      if not c then return true end
      if c == 0 then return false end
      if c == 1 or c >= 0xE0 then base = total end
      local a, b = s:byte(at + 1, at + 2)
      if not b then return true end
      if c < 0x80 then
        if c > 2 or at + 3 + a * 256 + b > #s then return true end
        at = at + 3
        for i = at, at + a * 256 + b do
          put(s:byte(i))
        end
        at = at + a * 256 + b + 1
      else
        local size, x, y = c % 32 * 65536 + a * 256 + b + 1, s:byte(at + 3, at + 4)
        if not y then return true end
        local kind, packed = floor(c / 32) % 4, x * 256 + y + 1
        at = at + 5
        if kind >= 2 then
          if (s:byte(at) or 255) >= 225 then return true end
          properties(s:byte(at))
          at = at + 1
        end
        if kind >= 1 then reset() end
        local after = at + packed
        local stop = total + size
        start()
        run(stop)
        if total ~= stop then return true end
        at = after
      end
    end
  end
  function D.result()
    local last = {}
    for i = 1, n do
      last[i] = char(cur[i])
    end
    blocks[count + 1] = table.concat(last)
    return table.concat(blocks, "", 1, count + 1)
  end
  return D
end

return L
