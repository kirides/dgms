-- A language out of a translated ROM: letters told by their pictures, the list of letters, what is written. Invented
-- game, no ROM.
package.path = "./?.lua;" .. package.path
local files = {}
love = {
  filesystem = {
    write = function(name, s)
      files[name] = s
      return true
    end,
    read = function(name) return files[name] end,
    getInfo = function(name) return files[name] and { type = "file" } end,
    createDirectory = function() return true end,
    getDirectoryItems = function() return {} end,
  },
}
local Lang = require("src.lang")
local R = require("src.langrom")

for _, code in ipairs({ 0, 1, 0x41, 0x7F, 0x80, 0xFFF, 0x7FFF, 0x8000, 0x8140, 0xFFFF }) do
  local s = R.token(code)
  assert(#s == 4 and R.code(s) == code and s:byte(4) % 2 == 1, code)
end

-- Codes 1 to 5 are "a" to "e" in the original. The patch swapped the pictures of a and b, and drew c anew; code 6 is
-- a letter the font has no picture for, 7 an empty one.
local charset = { [0] = " ", "a", "b", "c", "d", "e", "f", "g" }
local shapes = { a = 1, b = 2, c = 3, d = 4, e = 5, new = 6 }
local function font(cells)
  local f = { w = 3, h = 1, given = #cells, code = {}, advance = {} }
  function f.value(i, x) return cells[i] and math.floor(cells[i] / 2 ^ x) % 2 or 0 end
  return f
end
local original = font({ 1, 2, 3, 4, 5 })
local sums = {}
for letter, i in pairs(shapes) do
  if letter ~= "new" then sums[#sums + 1] = R.picture(original, i) .. " " .. letter end
end
package.loaded["data.games.test.letters"] = table.concat(sums, "\n")
assert(R.picture(font({ 0 }), 1) == nil, "an empty picture")

local game = { id = "test", title = "Test", reader = "test.reader", charset = charset, classic = { fonts = {} } }
local said = {
  { 1, 2, 3, 0, 4 }, -- "abc d"
  { 3, 3, 6, 7 },
  { 5 },
}
package.loaded["src.games"] = { find = function() return game end }
package.loaded["src.rom.locate"] = { find = function() end, fit = function(g) return g end }
package.loaded["test.reader"] = {
  load = function(_, own)
    assert(own ~= game and own.charset ~= charset, "the game itself stays as it is")
    local function text(codes)
      local out = {}
      for i, c in ipairs(codes) do
        out[i] = own.charset[c]
      end
      return table.concat(out)
    end
    local f = font({ shapes.b, shapes.a, shapes.new, shapes.d, shapes.e, 0, 0 })
    for _, c in ipairs({ 1, 2, 3, 4, 5, 7 }) do
      f.code[own.charset[c]] = c
    end
    Lang.begin(own)
    Lang.bind({ name = text(said[3]) }, "name", "species/1/name")
    return {
      words = setmetatable({ { "item/%d/name", 1, function() return text(said[1]) end, 1 } }, {
        __index = {
          messages = function(insert)
            return {
              { "talk", 1, function() return insert(0xFFED) .. " " .. text(said[2]) .. "\n" .. insert(0xFFEE) end },
            }
          end,
        },
      }),
      battleParts = { font = function() return f end },
    }
  end,
}

local job = R.open("rom")
local by = {}
for _, l in ipairs(job.letters) do
  by[l.code] = l
end
assert(charset[1] == "a" and #job.letters == 7)
assert(by[1].letter == "b" and by[1].sure and by[2].letter == "a" and by[2].sure, "the picture tells, not the code")
assert(job.letters[1] == by[3] and not by[3].sure and by[3].count == 3, "the unknown ones first")
assert(by[4].sure and by[5].sure and by[6].sure and by[6].letter == "f", "no picture: as in the original")
assert(by[7].sure and by[7].letter == " ")
assert(R.say(job, job.texts["item/1/name"], "_") == "ba_ d" and R.say(job, job.texts["item/1/name"]) == "bac d")

R.useList(job, "# note\n0003 = ж\n")
assert(by[3].sure and by[3].letter == "ж")
local list = R.list(job)
assert(list:find("\n0003 = ж\n", 1, true) and list:find("\n0001 = b\n", 1, true) and not list:find("0007", 1, true))

assert(R.save(job, "ru") == 3)
local out = Lang.parse(files["lang/ru/test-zz-rom.txt"])
assert(out["item/1/name"] == "baж d" and out["species/1/name"] == "e")
assert(out["msg/talk/0"] == "{player} жжf\n{FFEE}", out["msg/talk/0"])
assert(files["lang/ru/name.txt"] == "language.name = Русский\n" and files["lang/ru/test.letters"] == list)

-- What nobody translated is left out, so that the English shows there
by[4].letter = "の"
local texts, count = R.texts(job, "ru")
assert(count == 2 and not texts["item/1/name"] and select(2, R.texts(job, "ja")) == 3)

assert(R.write({ ["msg/1/10"] = "b\nc", ["msg/1/9"] = "a\\" }) == "msg/1/9 = a\\\\\nmsg/1/10 = b\\nc\n")
assert(R.clean("  a \r\n123456789\nb  \n") == "a\nb")
print("langrom ok")
