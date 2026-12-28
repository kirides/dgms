-- How wide a text is, where its lines break, and how high a font is: LÖVE goes through all letters each time it is
-- asked, and screens ask for the same words in every picture. Each answer is kept; font:getWidth(text), font:getHeight()
-- and font:getWrap(text, w) are used as always. The lines of getWrap are the same table each time: never change it.
--   Measure.install(font)   once, with any font: all fonts share their functions
--   Measure.wrap(font, text, w)   once installed: getWrap that keeps nothing, for long texts that are laid out once
local M = { MOST = 4000, WRAPS = 300 } -- texts that are kept, of all fonts
local widths, heights = setmetatable({}, { __mode = "k" }), setmetatable({}, { __mode = "k" })
local wraps = setmetatable({}, { __mode = "k" }) -- [font][w][text] = { width, lines }
local count, wrapped = 0, 0

function M.install(font)
  local kind = getmetatable(font)
  local all = type(kind) == "table" and kind.__index
  if type(all) ~= "table" or M.width then return end
  local width, height, wrap, fallbacks = all.getWidth, all.getHeight, all.getWrap, all.setFallbacks
  M.width, M.wrap = width, wrap

  function all.getWidth(font, text)
    local of = widths[font]
    local w = of and of[text]
    if w then return w end
    w = width(font, text) -- an error for what is no font or no text is that of LÖVE
    if count >= M.MOST then
      widths, count = setmetatable({}, { __mode = "k" }), 0
      of = nil
    end
    if not of then
      of = {}
      widths[font] = of
    end
    of[text], count = w, count + 1
    return w
  end

  function all.getHeight(font)
    local h = heights[font]
    if not h then
      h = height(font)
      heights[font] = h
    end
    return h
  end

  function all.getWrap(font, text, w)
    if type(text) ~= "string" then return wrap(font, text, w) end -- a list of colours and words may change
    local of = wraps[font]
    local at = of and of[w]
    local had = at and at[text]
    if had then return had[1], had[2] end
    local most, lines = wrap(font, text, w)
    if wrapped >= M.WRAPS then
      wraps, wrapped = setmetatable({}, { __mode = "k" }), 0
      of, at = nil, nil
    end
    if not of then
      of = {}
      wraps[font] = of
    end
    if not at then
      at = {}
      of[w] = at
    end
    at[text], wrapped = { most, lines }, wrapped + 1
    return most, lines
  end

  function all.setFallbacks(font, ...)
    widths[font], heights[font], wraps[font] = nil, nil, nil
    return fallbacks(font, ...)
  end
end

return M
