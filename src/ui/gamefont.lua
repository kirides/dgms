-- A font of the game (src/rom/font.lua) as a font of LÖVE, for "classic" letters. Letters stand on the same line and
-- lines are as high as in the font it takes the place of, so that no screen has to know which one it draws with.
local M = {}
local CLEAR, INK, EDGE = string.char(0, 0, 0, 0), string.char(255, 255, 255, 255), string.char(255, 0, 255, 255)

local function utf8(c)
  if c < 0x80 then return string.char(c) end
  if c < 0x800 then return string.char(0xC0 + math.floor(c / 64), 0x80 + c % 64) end
  return string.char(0xE0 + math.floor(c / 4096), 0x80 + math.floor(c / 64) % 64, 0x80 + c % 64)
end

-- What the screens may want besides ASCII: Latin letters with marks, Cyrillic ones and the signs of our own sentences.
M.wanted = {}
for c = 0x20, 0x7E do
  M.wanted[#M.wanted + 1] = utf8(c)
end
for c = 0xA1, 0x17F do
  M.wanted[#M.wanted + 1] = utf8(c)
end
for c = 0x3B1, 0x3B5 do
  M.wanted[#M.wanted + 1] = utf8(c)
end -- alpha to epsilon
for _, range in ipairs({ { 0x401, 0x45F }, { 0x490, 0x491 }, { 0x1EA0, 0x1EF9 } }) do -- Cyrillic, Vietnamese
  for c = range[1], range[2] do
    M.wanted[#M.wanted + 1] = utf8(c)
  end
end
for _, c in ipairs({
  0x221E,
  0x2665,
  0x2013,
  0x2014,
  0x2018,
  0x2019,
  0x201C,
  0x201D,
  0x201E,
  0x2022,
  0x2026,
  0x2190,
  0x2191,
  0x2192,
  0x2193,
  0x25B2,
  0x25B6,
  0x25BC,
  0x25C0,
  0x2605,
  0x266A,
}) do
  M.wanted[#M.wanted + 1] = utf8(c)
end

for _, sign in pairs(require("src.core.pads").signs) do
  M.wanted[#M.wanted + 1] = sign
end

-- The letters of the font with their pixels: { [text] = { w, ink(x, y) } }, and the row below the feet of a capital.
function M.letters(font)
  local px, out = font.rgba({ [1] = { 1, 1, 1 } }), {}
  local function ink(code, x, y)
    if x >= font.w or y < 0 or y >= font.h then return false end
    local X, Y = code % 32 * font.w + x, math.floor(code / 32) * font.h + y
    return px:byte((Y * font.width + X) * 4 + 4) == 255
  end
  for text, code in pairs(font.code) do
    if font.advance[code] and font.advance[code] > 0 then
      out[text] = { w = font.advance[code], ink = function(x, y) return ink(code, x, y) end }
    end
  end
  local foot = font.h
  if font.code.H then
    foot = 0
    for y = 0, font.h - 1 do
      for x = 0, font.w - 1 do
        if ink(font.code.H, x, y) then foot = y + 1 end
      end
    end
  end
  return out, foot
end

-- One row of letters with a line of colour between them, as love.graphics.newImageFont wants it: w, pixels, the letters
-- in their order. other(text): a letter { w, ink(x, y) } with y counted from the top of a line, for those the font does
-- not have.
function M.sheet(font, height, baseline, other, extra)
  local letters, foot = M.letters(font)
  local cells, names, w = {}, {}, 1
  local wanted, more, seen = {}, {}, {}
  for i, ch in ipairs(M.wanted) do
    wanted[i], seen[ch] = ch, true
  end
  for ch in pairs(letters) do -- and what else the game writes with, such as kana; not "bit", which is one sign there
    if not seen[ch] and ch:find("^[\194-\244][\128-\191]*$") then more[#more + 1] = ch end
  end
  for _, ch in ipairs(extra or {}) do -- those of the language
    if not seen[ch] and not letters[ch] then more[#more + 1] = ch end
  end
  table.sort(more)
  for _, ch in ipairs(more) do
    wanted[#wanted + 1] = ch
  end
  for _, ch in ipairs(wanted) do
    local l, up = letters[ch], foot - baseline
    if not l then
      l, up = other(ch), 0
    end
    if l and l.w > 0 then
      cells[#cells + 1], names[#names + 1], w = { l = l, up = up }, ch, w + l.w + 1
    end
  end
  local out = {}
  for y = 0, height - 1 do
    out[#out + 1] = EDGE
    for _, c in ipairs(cells) do
      for x = 0, c.l.w - 1 do
        out[#out + 1] = c.l.ink(x, y + c.up) and INK or CLEAR
      end
      out[#out + 1] = EDGE
    end
  end
  return w, table.concat(out), table.concat(names)
end

-- like: the font of LÖVE it stands in for; size: that of the letters it has to borrow. file: a font to borrow them from
-- before ours, or nil; extra: { letters } that are wanted, too
function M.new(font, like, size, file, extra)
  local Fonts = require("src.fonts")
  local rasters = {}
  for _, name in ipairs({ file or Fonts.FILE, Fonts.FILE, Fonts.BUTTONS }) do
    rasters[#rasters + 1] = love.font.newTrueTypeRasterizer(Fonts.file(name), size, "mono")
  end
  local base = math.floor(like:getBaseline() + 0.5)
  local function other(ch)
    local raster
    for _, r in ipairs(rasters) do
      raster = raster or r:hasGlyphs(ch) and r
    end
    if not raster then return end
    local g = raster:getGlyphData(ch)
    local w, h, s = g:getWidth(), g:getHeight(), g:getString()
    local left, top = g:getBearing()
    local per = w * h > 0 and #s / (w * h) or 1
    return {
      w = g:getAdvance(),
      ink = function(x, y)
        local X, Y = x - math.max(0, left), y - (base - top)
        return X >= 0 and Y >= 0 and X < w and Y < h and s:byte((Y * w + X) * per + per) > 127
      end,
    }
  end
  local height = math.floor(like:getHeight() + 0.5)
  local w, pixels, names = M.sheet(font, height, base, other, extra)
  return love.graphics.newImageFont(love.image.newImageData(w, height, "rgba8", pixels), names)
end

return M
