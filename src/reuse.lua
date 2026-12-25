-- Lists that are filled anew in each picture without making garbage: their entries, small tables, are used again.
--   local all = Reuse.clear(self.all)   local e = Reuse.add(all)   e.x, e.y = 1, 2   for _, e in ipairs(all) do ...
-- Such a list may be sorted. An entry still has the values of last time, so each of them has to be set, also to nil.
-- Entries hold on to what they name: keep a list where that lives (in its scene), not in a file.
local R = {}

function R.list() return { spare = {} } end

-- Makes the list when there is none yet
function R.clear(list)
  if not list then return R.list() end
  list.spare = list.spare or {}
  local spare = list.spare
  for i = #list, 1, -1 do
    spare[#spare + 1], list[i] = list[i], nil
  end
  return list
end

function R.add(list)
  local spare = list.spare
  local e = spare[#spare] or {}
  spare[#spare], list[#list + 1] = nil, e
  return e
end

-- Adds { x, y, w, h }, the form in which the screens keep what can be tapped (src/ui/layout.lua), and returns it
function R.box(list, x, y, w, h)
  local e = R.add(list)
  e[1], e[2], e[3], e[4] = x, y, w, h
  return e
end

return R
