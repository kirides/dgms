-- Reads a u16 string at offset q until 0xFFFF (or `stop`); returns the text and the offset after it.
-- cs: character code -> text, from the game's charset. Codes from 0xFFE0 up are control codes.
-- cs.unset[text]: words that stand where there is nothing; they become "".
-- insert: for script messages. Called with each control code, its result is inserted; the text then ends at 0xFFFE.
local rest = require("src.slice").rest
return function(r, q, stop, cs, insert)
  rest()
  local out = {}
  while not stop or q < stop do
    local u = r:u16(q)
    q = q + 2
    if u == 0xFFFF or (insert and u == 0xFFFE) then break end
    if insert and u >= 0xFFE0 and u ~= 0xFFFD then
      out[#out + 1] = insert(u) or ""
    elseif u >= 0xFFE0 then
      out[#out + 1] = (u == 0xFFFE or u == 0xFFFD) and "\n" or " "
    else
      out[#out + 1] = cs[u] or ""
    end
  end
  local text = table.concat(out)
  if cs.unset and cs.unset[text:match("^%s*(.-)%s*$")] then text = "" end
  return text, q
end
