-- Text in a font of the game (src/rom/font.lua). A style gives the colours of the font's pixel values: { [1] = { r, g,
-- b }, [2] = ... }.
local T = {}
local lg = love and love.graphics
local made = setmetatable({}, { __mode = "k" })
local PLAIN = {
  ["ä"] = "a",
  ["ö"] = "o",
  ["ü"] = "u",
  ["ß"] = "ss",
  ["Ä"] = "A",
  ["Ö"] = "O",
  ["Ü"] = "U",
  ["é"] = "e",
  ["è"] = "e",
  ["…"] = "...",
  ["’"] = "'",
  ["×"] = "x",
}

-- Each letter of an UTF-8 string that the font has, others by a plain one.
local function codes(font, text)
  local out = {}
  for ch in tostring(text):gmatch("[%z\1-\127\194-\244][\128-\191]*") do
    if font.code[ch] then
      out[#out + 1] = font.code[ch]
    elseif font.missing and not PLAIN[ch] then
      out[#out + 1] = font.missing
    else
      for c in (PLAIN[ch] or ""):gmatch(".") do
        out[#out + 1] = font.code[c]
      end
    end
  end
  return out
end

function T.width(font, text)
  local w = 0
  for _, c in ipairs(codes(font, text)) do
    w = w + font.advance[c]
  end
  return w
end

local function atlas(font, style)
  local byStyle = made[font] or {}
  made[font] = byStyle
  if not byStyle[style] then
    local data = love.image.newImageData(font.width, font.height, "rgba8", font.rgba(style))
    local image = lg.newImage(data)
    data:release()
    image:setFilter("nearest", "nearest")
    local quads = {}
    for i = 0, font.count - 1 do
      quads[i] = lg.newQuad(i % 32 * font.w, math.floor(i / 32) * font.h, font.w, font.h, font.width, font.height)
    end
    byStyle[style] = { image = image, quads = quads }
  end
  return byStyle[style]
end

-- Makes the letters in these colours now
T.ready = atlas

-- align: "right" or "center" of the width w. Returns the x behind the text.
function T.print(font, text, x, y, style, align, w)
  if align == "right" or align == "center" then
    x = x + math.floor((w - T.width(font, text)) * (align == "right" and 1 or 0.5))
  end
  local a = atlas(font, style)
  lg.setColor(1, 1, 1)
  for _, c in ipairs(codes(font, text)) do
    lg.draw(a.image, a.quads[c], x, y)
    x = x + font.advance[c]
  end
  return x
end

-- Breaks a text into lines of at most w pixels.
function T.wrap(font, text, w)
  local lines, line = {}, ""
  for word in tostring(text):gmatch("%S+") do
    local more = line == "" and word or line .. " " .. word
    if line ~= "" and T.width(font, more) > w then
      lines[#lines + 1], line = line, word
    else
      line = more
    end
  end
  if line ~= "" then lines[#lines + 1] = line end
  return lines
end

return T
