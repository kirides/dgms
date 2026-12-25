-- Words of the ROM and their ids, for the readers. What is read when the game starts is stored with put(), so another
-- language replaces it at once; what is read when it is needed goes through src/lang.lua's say(). Readers of texts
-- return the text of the ROM and its id.
local Lang = require("src.lang")
local M = {}

-- t[key] = the text; id: where it belongs, nil when it has no place of its own
function M.put(t, key, text, id) return M.shaped(nil, t, key, text, id) end

-- The same for a part of a text or one without its line breaks: shape(text) is what gets stored, in every language.
function M.shaped(shape, t, key, text, id)
  if text ~= nil and shape then text = shape(text) end
  t[key] = text
  if id then Lang.bind(t, key, id, shape) end
  return t
end

-- Codes that begin and end words in another colour, and the bytes that stand for them in the texts of speech
-- (src/ui/marked.lua). Dawn 0x02052B10.
M.marks = { [0xFFEE] = "\1", [0xFFEA] = "\2", [0xFFE9] = "\3" }

function M.flat(s) return (s:gsub("\n", " ")) end
function M.trim(s) return (s:gsub("^%s+", ""):gsub("%s+$", "")) end
function M.line(n)
  return function(s)
    local i = 0
    for l in s:gmatch("[^\n]+") do
      i = i + 1
      if i == n then return l end
    end
    return ""
  end
end

-- Message files. open(file) -> Bytes with offsets of the texts at its beginning, and its name in the ids; decode(bytes,
-- at, insert) -> text. raw(file, i, insert) -> the text of the ROM and its id; say(file, i, insert) -> the text in the
-- language of the player.
-- here(file, i) -> the number of a text that the ROM names.
-- moved: for a ROM of another region, { [name] = { { first, by }, ... } }: from the text `first` on they stand `by`
-- further on in its file. The numbers here stay those of the USA version, which the languages are made for.
function M.messages(open, decode, moved)
  local texts = {}
  local function get(file)
    if not texts[file] then
      local b, name = open(file)
      texts[file] = { b, "msg/" .. name .. "/" }
    end
    return texts[file][1], texts[file][2]
  end
  local function read(b, id, i, insert)
    local steps = moved and moved[id:match("^msg/(.*)/$")]
    if steps then
      i = M.there(steps, i)
      if i >= b:u32(0) / 4 then return "" end
    end
    return decode(b, b:u32(4 * i), insert)
  end
  local function raw(file, i, insert)
    local b, id = get(file)
    return read(b, id, i, insert), id .. i
  end
  local function say(file, i, insert)
    local b, id = get(file)
    return Lang.say(id .. i, function() return read(b, id, i, insert) end, insert)
  end
  local function here(file, i)
    local _, id = get(file)
    local steps = moved and moved[id:match("^msg/(.*)/$")]
    return steps and M.here(steps, i) or i
  end
  return raw, say, here
end

-- The number in the file of a text by its number here, and the other way round (only for steps that count up)
function M.there(steps, i)
  local by = 0
  for _, s in ipairs(steps) do
    if i >= s[1] then by = s[2] end
  end
  return i + by
end
function M.here(steps, i)
  local by = 0
  for _, s in ipairs(steps) do
    if i >= s[1] + s[2] then by = s[2] end
  end
  return i - by
end

return M
