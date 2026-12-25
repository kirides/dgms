-- The fonts a language brings along, in lang/<code>/: font (the usual one), font-bold (headings of some themes),
-- font-pixel (the setting for pixels); .ttf or .otf, all of them optional. See lang/README.md.
--   F.get() -> { main, bold, pixel = { name, whole } or nil, letters = { ... } }
-- whole: it has Latin letters and digits too. Only then it comes before ours, else it helps out behind it: LÖVE 12 writes
-- letters twice that stand between two pieces of a fallback font.
local Lang = require("src.lang")
local Log = require("src.log")
local M = {}
local ASCENT, DESCENT = 942, 228 -- of our font, in 1000 of its size: screens are laid out for lines of this height

local function u16(s, at) return s:byte(at + 1) * 256 + s:byte(at + 2) end
local function u32(s, at) return u16(s, at) * 65536 + u16(s, at + 2) end
local function put(s, at, v) -- 16 bits
  v = v % 65536
  return s:sub(1, at) .. string.char(math.floor(v / 256), v % 256) .. s:sub(at + 3)
end

-- The font with lines as high as those of ours. s: bytes of a .ttf or .otf
function M.level(s)
  local tables = {}
  for i = 0, #s >= 12 and u16(s, 4) - 1 or -1 do
    local at = 12 + 16 * i
    if at + 16 > #s then break end
    tables[s:sub(at + 1, at + 4)] = u32(s, at + 8)
  end
  local head, hhea, os2 = tables.head, tables.hhea, tables["OS/2"]
  if not head or not hhea or math.max(head + 20, hhea + 10) > #s then error("not a font", 0) end
  local em = u16(s, head + 18)
  local up, down = math.floor(ASCENT * em / 1000 + 0.5), -math.floor(DESCENT * em / 1000 + 0.5)
  for _, at in ipairs({ hhea + 4, os2 and os2 + 74 <= #s and os2 + 68 or nil }) do
    s = put(put(put(s, at, up), at + 2, down), at + 4, 0)
  end
  return s
end

local datas, now, turn = {}, nil, nil

local function find(code, stem)
  local fs = love.filesystem
  for _, ending in ipairs({ ".ttf", ".otf" }) do
    local name = "lang/" .. code .. "/" .. stem .. ending
    if fs.getInfo(name, "file") then
      local ok, whole = pcall(function()
        datas[name] = fs.newFileData(M.level(assert(fs.read(name))), name)
        return love.graphics.newFont(datas[name], 12):hasGlyphs("AZaz09 .,")
      end)
      if ok then return { name = name, whole = whole } end
      datas[name] = nil
      Log.warn("fonts", "%s cannot be used: %s", name, tostring(whole))
    end
  end
end

function M.get()
  if turn ~= Lang.turn then
    datas = {}
    now = { letters = Lang.letters() }
    for key, stem in pairs({ main = "font", bold = "font-bold", pixel = "font-pixel" }) do
      now[key] = find(Lang.code, stem)
    end
    turn = Lang.turn
  end
  return now
end

function M.data(name) return datas[name] end

-- Does a font lack so many letters of the language that another one should write it? A few, such as Greek ones in the
-- names of things, do not count.
function M.lacks(font)
  local n = 0
  for _, letter in ipairs(M.get().letters) do
    if not font:hasGlyphs(letter) then n = n + 1 end
    if n > 10 then return true end
  end
  return false
end

return M
