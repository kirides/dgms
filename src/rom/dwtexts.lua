-- Texts of an edition of Dawn and Dusk whose dat/MSG.PAK is divided in another way, under the numbers they have in the
-- USA versions. layout: see data/games/dawn/japan.lua. Without one everything stays as it is.
--   T.new(layout, read): read(file) -> the bytes of a file there
--     .count(there) -> how many files; .open(file) -> the bytes of a file here, put together from those there
--     .ours(id) -> the number here of a text that a script names; .step(n) -> the same for the step of a quest
local Bytes = require("src.rom.bytes")
local M = {}

local function u32(v)
  local out = {}
  for i = 1, 4 do
    out[i] = v % 256
    v = math.floor(v / 256)
  end
  return string.char(out[1], out[2], out[3], out[4])
end

-- The texts with these bytes as one file
function M.join(texts, count)
  local head, at = {}, 4 * count
  for i = 1, count do
    head[i], at = u32(at), at + #texts[i]
  end
  return table.concat(head) .. table.concat(texts)
end

function M.new(layout, read)
  if not layout then
    local function same(id) return id end
    return { open = read, ours = same, step = same, count = same }
  end
  local out, had = {}, {}
  -- Text i of a file there; an empty one when there is none
  local function text(file, i)
    local f = had[file]
    if not f then
      f = Bytes.new(read(file))
      had[file] = f
    end
    local count = f.n >= 4 and f:u32(0) / 4 or 0
    if i >= count then return "\255\255" end
    local from, to = f:u32(4 * i), i + 1 < count and f:u32(4 * i + 4) or f.n
    return f:str(from, math.max(0, math.min(to, f.n) - from)) .. "\255\255"
  end

  function out.open(file)
    if file < layout.first then return read(layout.files[file] or file) end
    local texts, first = {}, (file - layout.first) * layout.per
    for k = 1, layout.per do
      local id = first + k - 1
      texts[k] = "\255\255"
      for _, r in ipairs(layout.rows) do
        local i = id - r[1]
        if i >= 0 and i < r[2] then
          i = i + r[4]
          texts[k] = text(r[3] + math.floor(i / r[5]), i % r[5])
        end
      end
    end
    had = {}
    return M.join(texts, layout.per)
  end

  function out.ours(id)
    for _, r in ipairs(layout.rows) do
      if r.script and id >= r[4] and id < r[4] + r[2] then return id - r[4] + r[1] end
    end
    return id
  end
  function out.count() return layout.count end
  function out.step(n)
    for _, r in ipairs(layout.rows) do
      if r.steps then return r[1] + n end
    end
    return n
  end
  return out
end

return M
