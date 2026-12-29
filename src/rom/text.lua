-- Reads a u16 string at offset q until 0xFFFF (or `stop`); returns the text and the offset after it.
-- cs: character code -> text, from the game's charset. Codes from 0xFFE0 up are control codes.
-- cs.unset[text]: words that stand where there is nothing; they become "".
-- insert: for script messages. Called with each control code, its result is inserted; the text then ends at 0xFFFE.
local rest = require("src.slice").rest
local signs = setmetatable({}, { __mode = "k" }) -- by charset: the two bytes of a code -> its text

local function signsOf(cs)
  local t = setmetatable({}, {
    __index = function(known, two)
      local a, b = two:byte(1, 2)
      local u = a + b * 256
      local text = u >= 0xFFE0 and ((u == 0xFFFE or u == 0xFFFD) and "\n" or " ") or cs[u] or ""
      known[two] = text
      return text
    end,
  })
  signs[cs] = t
  return t
end

-- Without `insert`, which most texts of a ROM are read without when a game starts: many codes with one call. One by one
-- they took a PS Vita a second.
local function plain(r, q, stop, cs)
  local known, text, n = signs[cs] or signsOf(cs), "", 64
  while true do
    if stop and q >= stop then return text, q end
    if stop then n = math.min(n, stop - q + (stop - q) % 2) end
    local s = r:str(q, n)
    local at = s:find("\255\255", 1, true)
    while at and at % 2 == 0 do
      at = s:find("\255\255", at + 1, true)
    end
    local whole = at and at - 1 or #s - #s % 2
    text = text .. s:sub(1, whole):gsub("..", known)
    q = q + whole
    if at then return text, q + 2 end
    if #s < n then r:u16(q) end -- the file is over: an error, as everywhere else
    n = 256
  end
end

return function(r, q, stop, cs, insert)
  rest()
  if not insert then
    local text, after = plain(r, q, stop, cs)
    if cs.unset and cs.unset[text:match("^%s*(.-)%s*$")] then text = "" end
    return text, after
  end
  local out = {}
  while not stop or q < stop do
    local u = r:u16(q)
    q = q + 2
    if u >= 0xFFFE then break end
    if u == 0xFFFD then
      out[#out + 1] = "\n"
    elseif u >= 0xFFE0 then
      out[#out + 1] = insert(u) or ""
    else
      out[#out + 1] = cs[u] or ""
    end
  end
  local text = table.concat(out)
  if cs.unset and cs.unset[text:match("^%s*(.-)%s*$")] then text = "" end
  return text, q
end
