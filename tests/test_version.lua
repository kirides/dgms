-- The version history: every entry is well formed and has its notes, in English and German alike, and the pane that
-- shows them only lays out and draws what is seen. luajit tests/test_version.lua
package.path = "./?.lua;" .. package.path
local packed, files = nil, {}
local prints, wraps = 0, 0
local font = {}
function font:getHeight() return 12 end
function font:getWrap(text, w) -- 6 px a letter
  wraps = wraps + 1
  local out, n = {}, math.floor(w / 6)
  for i = 1, #text, n do
    out[#out + 1] = text:sub(i, i + n - 1)
  end
  return w, out
end
local nothing = function() end
love = {
  filesystem = {
    read = function(name)
      if name == "version.txt" then return packed end
      if files[name] then return files[name] end
      local f = io.open(name, "rb")
      local s = f and f:read("*a")
      if f then f:close() end
      return s
    end,
  },
  data = { decompress = function(_, _, s) return (s:gsub("^GZ:", "")) end },
  graphics = setmetatable({
    print = function() prints = prints + 1 end,
  }, { __index = function() return nothing end }),
}
local Lang, Version = require("src.lang"), require("src.version")

local function read(path)
  local f = io.open(path, "rb")
  local s = f and f:read("*a")
  if f then f:close() end
  return s
end

-- The kinds of lines of a text, one letter each: heading, point, paragraph
local function shape(path)
  local out = ""
  for line in assert(read(path), path .. " is missing"):gmatch("[^\r\n]+") do
    local kind = line:find("^## %S") and "h" or line:find("^%- %S") and "p" or "t"
    assert(kind ~= "t" or line:find("^[^#%-%s]"), path .. ": " .. line)
    out = out .. kind
  end
  return out
end

local known, newer = {}, nil
for i, v in ipairs(Version.list) do
  assert(v.id:match("^%d+$") and not known[v.id], "id " .. v.id)
  known[v.id] = v
  if v.version then
    assert(v.version:match("^%d%d%d%d%.%d%d%.%d%d%-%d%d%d%d$"), v.version)
    assert(not newer or v.version < newer, v.version .. ": the newest comes first")
    newer = v.version
  else
    assert(i == 1, "only the first entry has no version")
  end
  -- a new entry may still be without notes
  if v.version or read("lang/en/history/" .. v.id .. ".txt") then
    local en, de = shape("lang/en/history/" .. v.id .. ".txt"), shape("lang/de/history/" .. v.id .. ".txt")
    assert(#en > 0 and en == de, v.id .. ": German and English differ: " .. en .. " " .. de)
  end
end
for _, code in ipairs({ "en", "de" }) do
  local list = io.popen("ls lang/" .. code .. "/history")
  for name in list:lines() do
    assert(known[name:match("^(%d+)%.txt$")], code .. "/" .. name .. ": no such entry")
  end
  list:close()
end

-- plain, packed, and the English ones where a language has none
files["lang/en/history/99.txt"], files["lang/en/history/98.txt.gz"] = "One", "GZ:Two"
files["lang/xx/history/98.txt.gz"] = "GZ:Zwei"
Lang.code = "xx"
assert(Version.notes({ id = "99" }) == "One" and Version.notes({ id = "98" }) == "Zwei")
Lang.code = "en"
assert(Version.notes({ id = "98" }) == "Two" and Version.notes({ id = "97" }) == nil)

assert(Version.now() == nil)
packed = "2026.12.24-1045\n"
assert(Version.now() == "2026.12.24-1045")

-- The pane: 200 points, 10 lines fit
do
  package.loaded["src.core.view"] = { zoom = function() return 1 end, scissor = nothing }
  package.loaded["src.ui.launch"] = { C = setmetatable({}, { __index = function() return {} end }), color = nothing }
  package.loaded["src.app"] = { fonts = { small = font } }
  local Notes = require("src.ui.notes")
  local n = Notes.new("## Head\n" .. ("- point\n"):rep(200))
  local function draw()
    prints, wraps = 0, 0
    n:draw(0, 0, 300, 120)
  end
  draw()
  assert(prints <= 11 and wraps <= 11, "the first picture only makes what is seen: " .. prints .. ", " .. wraps)
  for _ = 1, 200 do
    draw()
    assert(prints <= 11 and wraps <= 1)
  end
  draw()
  assert(wraps == 0 and #n.lines == 201, "all is laid out, once")
  n:scroll(-50)
  draw()
  assert(n.pos == 0)
  n:scroll(1e6)
  draw()
  assert(n.pos == n.high - 120 and prints > 0 and prints <= 11, "it ends at the last line")
  package.loaded["src.app"].fonts.small = setmetatable({}, { __index = font })
  draw()
  assert(n.pos == n.high - 120, "with another font it stays where it was")
end
print("version tests passed")
