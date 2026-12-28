-- Where things go on the screen: helpers without any drawing, for pages and themes. A box is { x, y, w, h } in px of
-- the view, the form in which every screen also keeps the places that can be tapped.
local View = require("src.core.view")
local Num = require("src.num")
local L = {}
local LAST = "[%z\1-\127\194-\244][\128-\191]*$" -- the last letter of a text in UTF-8

-- Numbers -------------------------------------------------------------------------------------------------------------------

L.clamp, L.share = Num.clamp, Num.share

-- Boxes --------------------------------------------------------------------------------------------------------------------

-- Is x, y in the box, its edges included? more: px beside it that still count
function L.holds(box, x, y, more)
  more = more or 0
  return x >= box[1] - more and x <= box[1] + box[3] + more and y >= box[2] - more and y <= box[2] + box[4] + more
end

-- The first of the boxes that holds x, y: its number and the box itself, or nil
function L.find(boxes, x, y, more)
  for i, box in ipairs(boxes or {}) do
    if L.holds(box, x, y, more) then return i, box end
  end
end

-- The same box, smaller by dx at both sides and by dy above and below
function L.inset(box, dx, dy)
  dy = dy or dx
  return { box[1] + dx, box[2] + dy, box[3] - 2 * dx, box[4] - 2 * dy }
end

-- n boxes of w x h beside each other from x, y on, with `gap` px between them
function L.row(n, x, y, w, h, gap)
  local out = {}
  for i = 1, n do
    out[i] = { x + (i - 1) * (w + gap), y, w, h }
  end
  return out
end

-- n boxes of w x h below each other
function L.column(n, x, y, w, h, gap)
  local out = {}
  for i = 1, n do
    out[i] = { x, y + (i - 1) * (h + gap), w, h }
  end
  return out
end

-- Width of one of n equal parts of w, in whole px, with `gap` px between them
function L.split(w, n, gap) return math.floor((w + gap) / n) - gap end

-- Text --------------------------------------------------------------------------------------------------------------------

-- The y at which a line of text stands in the middle of a box from y, h high; whole px of the screen, so that letters
-- stay sharp
function L.middle(y, h, font)
  local k = View.zoom()
  return math.floor((y + (h - font:getHeight()) / 2) * k + 0.5) / k
end

-- The x at which text stands in the middle of a box from x, w wide
function L.centred(text, font, x, w) return x + (w - font:getWidth(text)) / 2 end

-- text, cut with "..." where it is wider than w; of the fonts the first in which all of it fits. Returns the text and
-- its font.
function L.fit(text, w, ...)
  local f
  for i = 1, select("#", ...) do
    f = select(i, ...)
    if f:getWidth(text) <= w then return text, f end
  end
  while #text > 1 and f:getWidth(text .. "...") > w do
    text = text:sub(1, text:find(LAST) - 1)
  end
  return text .. "...", f
end

-- Two screens of a console, 256 x 192 each, as large as they fit in w x h in whole px of the window: the upper one above
-- or to the left. Returns { { x, y }, { x, y } } and px of the view for one of theirs. density: px of the window for one
-- of the view.
function L.screens(w, h, density)
  local function zoom(cols, rows)
    local k = math.min(w / (256 * cols), h / (192 * rows)) * density + 0.001
    return (k < 1 and k or math.floor(k)) / density -- in a tiny window rather blurred than cut off
  end
  local wide, high = zoom(2, 1), zoom(1, 2)
  if high > wide then
    local x, y = (w - 256 * high) / 2, (h - 384 * high) / 2
    return { { x, y }, { x, y + 192 * high } }, high
  end
  local x, y = (w - 512 * wide) / 2, (h - 192 * wide) / 2
  return { { x, y }, { x + 256 * wide, y } }, wide
end

return L
