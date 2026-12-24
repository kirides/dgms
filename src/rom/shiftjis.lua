-- Shift-JIS to UTF-8, for the texts of Digimon Story: Lost Evolution. The English translation uses the same files with
-- plain ASCII in them.
local M = {}
local tables = {}

-- The letters that begin with one byte, by their second byte
local function letters(lead)
  local t = tables[lead]
  if not t then
    t = {}
    local second = 0x40
    for ch in (require("data.shiftjis")[lead] or ""):gmatch("[%z\1-\127\194-\244][\128-\191]*") do
      t[second] = ch
      second = second == 0x7E and 0x80 or second + 1
    end
    tables[lead] = t
  end
  return t
end

function M.decode(s)
  if not s:find("[\128-\255]") then return s end
  local out, i, n = {}, 1, #s
  while i <= n do
    local b = s:byte(i)
    if b < 0x80 then
      local stop = s:find("[\128-\255]", i) or n + 1
      out[#out + 1] = s:sub(i, stop - 1)
      i = stop
    elseif b >= 0xA1 and b <= 0xDF then -- half as wide: U+FF61 on
      local c = 0xFF61 + b - 0xA1
      out[#out + 1] = string.char(0xEF, 0x80 + math.floor(c / 64) % 64, 0x80 + c % 64)
      i = i + 1
    else
      out[#out + 1] = letters(b)[s:byte(i + 1) or 0] or "?"
      i = i + 2
    end
  end
  return table.concat(out)
end

return M
