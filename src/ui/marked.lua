-- Words in another colour. The scripts of the games put a code before and after them (0x02052B10 of Dawn); the readers
-- turn each code into one of the bytes 1 to 3 (src/rom/words.lua), and here they leave the text again. Breaking lines
-- and showing them letter by letter then works as ever: what belongs to a colour is counted in letters without blanks,
-- which stay the same.
local M = {}

-- "a \1b c\1" -> "a b c", { 0, 1, 1 }: the colour of each letter that is no blank; nil when there is none
function M.split(text)
  if not text or not text:find("[\1-\3]") then return text, nil end
  local out, marks, on, any = {}, {}, 0, false
  for ch in text:gmatch("[%z\1-\127\194-\244][\128-\191]*") do
    local b = ch:byte()
    if b >= 1 and b <= 3 then
      on = on == b and 0 or b
    else
      out[#out + 1] = ch
      if not ch:find("^%s$") then
        marks[#marks + 1] = on
        any = any or on > 0
      end
    end
  end
  return table.concat(out), any and marks or nil
end

-- Letters without blanks; the bytes that go on with a letter do not count
function M.letters(text)
  local n = 0
  for ch in text:gmatch("[%z\1-\127\194-\244][\128-\191]*") do
    if not ch:find("^%s$") then n = n + 1 end
  end
  return n
end

-- A piece of the text as { { colour, piece }, ... }; before: how many letters come before it
function M.runs(text, marks, before)
  local out, on, from, n, at = {}, nil, 1, before or 0, 1
  for ch in text:gmatch("[%z\1-\127\194-\244][\128-\191]*") do
    if not ch:find("^%s$") then
      n = n + 1
      local m = marks and marks[n] or 0
      if on and m ~= on then
        out[#out + 1] = { on, text:sub(from, at - 1) }
        from = at
      end
      on = m
    end
    at = at + #ch
  end
  if text ~= "" then out[#out + 1] = { on or 0, text:sub(from) } end
  return out
end

-- The same as love.graphics.print() takes it: plain, colours[1..3]: { r, g, b }
function M.print(text, marks, before, plain, colours)
  if not marks then return text end
  local out = {}
  for _, r in ipairs(M.runs(text, marks, before)) do
    out[#out + 1] = colours[r[1]] or plain
    out[#out + 1] = r[2]
  end
  return out
end

return M
