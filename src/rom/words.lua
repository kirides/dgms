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
function M.messages(open, decode)
  local texts = {}
  local function get(file)
    if not texts[file] then
      local b, name = open(file)
      texts[file] = { b, "msg/" .. name .. "/" }
    end
    return texts[file][1], texts[file][2]
  end
  local function raw(file, i, insert)
    local b, id = get(file)
    return decode(b, b:u32(4 * i), insert), id .. i
  end
  local function say(file, i, insert)
    local b, id = get(file)
    return Lang.say(id .. i, function() return decode(b, b:u32(4 * i), insert) end, insert)
  end
  return raw, say
end

return M
