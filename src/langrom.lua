-- A language out of a ROM somebody has translated: all its texts, with the letters its font really shows. Such a patch
-- draws letters of its own into the font, so that the code of "#" may look like "ł". Whatever looks like a letter of
-- the original (data/games/<id>/letters.lua, checksums of its pictures) is that letter, wherever it lies; about the
-- others the player is asked (src/ui/letterpage.lua) or a list says it, lang/<code>/<game>.letters.
--   local job = R.open(rom)      { game, letters = { { code, letter, sure, count, example }, ... }, font, texts }
--   R.useList(job, text)         takes the letters of such a list
--   R.save(job, code)            writes the language into the save folder, returns how many texts
-- Until then the texts hold a sign of the private area of Unicode for every code, R.token(code).
local Lang = require("src.lang")
local Locate = require("src.rom.locate")
local shiftjis = require("src.rom.shiftjis")
local floor, char = math.floor, string.char
local R = {}

-- The sign for a code of up to 16 bits: U+F0000 on, only odd ones, so that no byte of it is one the readers take away
function R.token(code)
  local c = 2 * code + 1
  return char(
    0xF3 + floor(c / 0x10000) % 2,
    0x80 + (floor(c / 0x1000) % 16 + (c < 0x10000 and 0x30 or 0)),
    0x80 + floor(c / 64) % 64,
    0x80 + c % 64
  )
end
local TOKEN = "[\243\244][\128-\191][\128-\191][\128-\191]"
function R.code(token)
  local a, b, c, d = token:byte(1, 4)
  local n = (a - 0xF3) * 0x40000 + (b - 0x80) * 0x1000 + (c - 0x80) * 64 + d - 0x80
  return floor((n - 0x30000) / 2)
end

-- Shift-JIS with a token for each letter; "^P" and the like are codes of the game
local function decode(s)
  local out, i = {}, 1
  while i <= #s do
    local b, b2 = s:byte(i, i + 1)
    if b == 0x5E and b2 and s:find("^%w", i + 1) then
      out[#out + 1], i = s:sub(i, i + 1), i + 2
    elseif b <= 0x20 then
      out[#out + 1], i = char(b), i + 1
    elseif b < 0x80 or b >= 0xA1 and b <= 0xDF or not b2 then
      out[#out + 1], i = R.token(b), i + 1
    else
      local code = b * 256 + b2
      out[#out + 1], i = code == 0x8140 and "\227\128\128" or R.token(code), i + 2
    end
  end
  return table.concat(out)
end

local function copy(t, made)
  if type(t) ~= "table" then return t end
  if made[t] then return made[t] end
  local out = {}
  made[t] = out
  for k, v in pairs(t) do
    out[k] = copy(v, made)
  end
  return setmetatable(out, getmetatable(t))
end

-- What the original means by a code
local function usual(game, code)
  if game.charset then return game.charset[code] end
  return shiftjis.decode(code < 256 and char(code) or char(floor(code / 256), code % 256))
end

-- A checksum of the picture of a letter, nil when there is nothing in it
function R.picture(font, i)
  local h, ink = 7, false
  for y = 0, font.h - 1 do
    for x = 0, font.w - 1 do
      local v = font.value(i, x, y)
      ink = ink or v ~= 0
      h = (h * 31 + v) % 4294967291
    end
  end
  return ink and ("%08x"):format(h) or nil
end

-- The letters a picture can be, from the list of the game
local function known(game)
  local ok, list = pcall(require, "data.games." .. game.id .. ".letters")
  local out = {}
  for sum, letter in (ok and list or ""):gmatch("(%x+) (%S+)") do
    out[sum] = out[sum] or {}
    table.insert(out[sum], letter)
  end
  return out
end

-- The game with a token for every code instead of its letters, and with lists of its own that may be written to
function R.tokens(game)
  local out = copy(game, {})
  if game.charset then
    out.charset = {}
    for code = 0, 0xFFF do
      out.charset[code] = game.charset[code] == " " and " " or R.token(code)
    end
  else
    out.decode = decode
  end
  return out
end

-- Control codes as a language writes them (lang/README.md)
local function insert(u)
  if u == 0xFFED then return "{player}" end
  if u == 0xFFEC then return "{digimon}" end
  if u >= 0xFFF0 and u <= 0xFFF7 then return "{" .. u - 0xFFF0 .. "}" end
  return ("{%04X}"):format(u)
end

-- Words the engine brings along for a game, not of the ROM
local OURS = {}
for k in
  ("player farm gate lift race element growth stattype personality rank condition eggcondition shop"):gmatch("%a+")
do
  OURS[k] = true
end

local function read(rom, game)
  local texts = {}
  local function add(id, text)
    if id and text and text:find(TOKEN) then texts[id] = text end
  end
  local content = Lang.hear(function(id, text, shape)
    local own = game.charset and OURS[id:match("^%a+")]
    if not shape and not own and not id:find("^msg/") then add(id, text) end
  end, function()
    local c = require(game.reader).load(rom, game)
    for i = 0, c.maps and c.maps.count - 1 or -1 do
      pcall(c.maps.info, i) -- places are read one by one
    end
    return c
  end)
  for _, w in ipairs(content.words) do
    for i = 0, w[2] - 1 do
      local ok, text = pcall(w[3], i)
      if ok then add(w[1]:format(i + (w[4] or 0)), text) end
    end
  end
  for _, m in ipairs(content.words.messages(insert)) do
    for i = 0, m[2] - 1 do
      local ok, text, id = pcall(m[3], i)
      if ok then add(id or "msg/" .. m[1] .. "/" .. i, text) end
    end
  end
  return content, texts
end

-- rom: bytes, or a reader of src/rom/romfile.lua. Raises an error when it is not a ROM of a game.
function R.open(rom)
  local game = require("src.games").find(rom)
  local own = R.tokens(Locate.fit(game, Locate.find(rom, game)))
  local content, texts = read(rom, own)
  local font = content.battleParts.font(own.classic.fonts.text)
  local job = { game = game, texts = texts, font = font, letters = {}, of = {} }
  local pictures = known(game)
  for id, text in pairs(texts) do
    local length = #text
    for token in text:gmatch(TOKEN) do
      local l = job.of[token]
      if not l then
        l = { code = R.code(token), token = token, count = 0 }
        job.of[token], job.letters[#job.letters + 1] = l, l
      end
      l.count = l.count + 1
      -- A short sentence shows best what a letter is; the id decides between equal ones
      local far = math.abs(length - 100)
      if not l.far or far < l.far or far == l.far and id < l.id then
        l.far, l.id, l.example = far, id, text
      end
    end
  end
  for _, l in ipairs(job.letters) do
    l.cell = font.code[l.token]
    local sum, letter = l.cell and R.picture(font, l.cell), usual(game, l.code)
    local list = sum and pictures[sum]
    l.letter = letter
    if list then
      l.letter, l.sure = list[1], true
      for _, c in ipairs(list) do
        if c == letter then l.letter = c end
      end
    elseif l.cell and not sum then
      l.letter, l.sure = " ", true
    elseif not l.cell then -- the font has nothing for it, so nobody can tell better
      l.sure = letter ~= nil
    end
  end
  table.sort(job.letters, function(a, b)
    if not a.sure ~= not b.sure then return not a.sure end
    if a.count ~= b.count then return a.count > b.count end
    return a.code < b.code
  end)
  return job
end

-- Lists of letters --------------------------------------------------------------

local function path(job, code, ending) return "lang/" .. code .. "/" .. job.game.id .. ending end
function R.listPath(job, code) return path(job, code, ".letters") end

function R.useList(job, text)
  local list = Lang.parse(text)
  for _, l in ipairs(job.letters) do
    local letter = list[("%04X"):format(l.code)]
    if letter then
      l.letter, l.sure = letter, true
    end
  end
end

function R.list(job)
  local out = {
    "# Letters of the ROM this language was taken from: code = letter. Lines can be changed; the next import from",
    "# such a ROM uses them.",
  }
  local rows = {}
  for _, l in ipairs(job.letters) do
    if l.letter and l.letter:find("%S") then
      rows[#rows + 1] = ("%04X = %s"):format(l.code, (l.letter:gsub("\\", "\\\\")))
    end
  end
  table.sort(rows)
  return table.concat(out, "\n") .. "\n" .. table.concat(rows, "\n") .. "\n"
end

-- Texts -------------------------------------------------------------------------

-- With the letters as they are chosen at the moment. blank: stands for those nobody has told yet
function R.say(job, text, blank)
  return (
    text:gsub(TOKEN, function(token)
      local l = job.of[token]
      return l and (l.sure or not blank) and l.letter or blank or "?"
    end)
  )
end

-- Lines with which the makers counted how many letters fit, in texts nobody was to see
local function measure(line) return line:find("23456789", 1, true) or line:find("２３４５６７８９", 1, true) end
function R.clean(s)
  local out = {}
  for line in (s:gsub("\r", "") .. "\n"):gmatch("(.-)\n") do
    if not measure(line) then out[#out + 1] = (line:gsub("%s+$", "")) end
  end
  return (table.concat(out, "\n"):gsub("^%s+", ""):gsub("%s+$", ""))
end

-- "msg/3/9" before "msg/3/10"
local function order(a, b)
  local function key(id)
    return (id:gsub("%d+", function(n) return ("%06d"):format(tonumber(n)) end))
  end
  return key(a) < key(b)
end

function R.write(texts)
  local ids, out = {}, {}
  for id in pairs(texts) do
    ids[#ids + 1] = id
  end
  table.sort(ids, order)
  for i, id in ipairs(ids) do
    out[i] = id .. " = " .. texts[id]:gsub("\\", "\\\\"):gsub("\n", "\\n")
  end
  return table.concat(out, "\n") .. "\n"
end

-- Kana and Chinese signs: a text nobody has translated yet
local function japanese(s) return s:find("[\228-\233][\128-\191][\128-\191]") or s:find("\227[\129-\131][\128-\191]") end

function R.texts(job, code)
  local out, count = {}, 0
  for id, text in pairs(job.texts) do
    text = R.clean(R.say(job, text))
    if text ~= "" and (code == "ja" or code == "zh" or code == "ko" or not japanese(text)) then
      out[id], count = text, count + 1
    end
  end
  return out, count
end

-- Languages one can choose, by their own names; others have a folder of their own in lang/ first
R.NAMES = {
  { "en", "English" },
  { "de", "Deutsch" },
  { "es", "Español" },
  { "fr", "Français" },
  { "it", "Italiano" },
  { "pt", "Português" },
  { "pl", "Polski" },
  { "ru", "Русский" },
  { "uk", "Українська" },
  { "cs", "Čeština" },
  { "hu", "Magyar" },
  { "nl", "Nederlands" },
  { "sv", "Svenska" },
  { "tr", "Türkçe" },
  { "id", "Bahasa Indonesia" },
  { "vi", "Tiếng Việt" },
  { "ja", "日本語" },
}

-- { { code, name }, ... }: those there are, then the others
function R.languages()
  local out, seen = {}, {}
  for _, list in ipairs({ Lang.list(), R.NAMES }) do
    for _, l in ipairs(list) do
      if not seen[l[1]] then
        out[#out + 1], seen[l[1]] = l, true
      end
    end
  end
  return out
end

-- "zz": read behind the texts that come with the engine, before <game>.txt with corrections of the player
function R.save(job, code)
  local fs = love.filesystem
  local texts, count = R.texts(job, code)
  local function write(to, s)
    local ok, why = fs.write(to, s)
    if not ok then error(tostring(why), 0) end
  end
  assert(fs.createDirectory("lang/" .. code))
  write(
    path(job, code, "-zz-rom.txt"),
    "# Taken from a ROM by the engine; the next import writes it anew\n" .. R.write(texts)
  )
  write(R.listPath(job, code), R.list(job))
  local there = false
  for _, l in ipairs(Lang.list()) do
    there = there or l[1] == code and l[2] ~= code
  end
  for _, l in ipairs(not there and R.NAMES or {}) do
    if l[1] == code then write("lang/" .. code .. "/name.txt", "language.name = " .. l[2] .. "\n") end
  end
  return count
end

return R
