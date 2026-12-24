-- Words of the ROM in another language: ids, changing the language in a running game, the converter of translations.
-- Invented texts, no ROM.
package.path = "./?.lua;" .. package.path
local Lang, Words, Import = require("src.lang"), require("src.rom.words"), require("tools.lang_import")
local Bytes = require("src.rom.bytes")
local decode = require("src.rom.text")

-- letters are their ASCII codes here; "|" new line, "/" end of a page, "@" the player, "#" the first value, "*" a
-- colour, "~" a sign without a letter
local cs, CODE = {}, { ["|"] = 0xFFFD, ["/"] = 0xFFFE, ["@"] = 0xFFED, ["#"] = 0xFFF0, ["*"] = 0xFFEE, ["~"] = 0x99 }
for i = 32, 126 do
  if not CODE[string.char(i)] then cs[i] = string.char(i) end
end

local function u16(v) return string.char(v % 256, math.floor(v / 256)) end
local function file(...)
  local at, head, body = 4 * select("#", ...), "", ""
  for _, s in ipairs({ ... }) do
    head = head .. u16(at + #body) .. u16(0)
    for c in s:gmatch(".") do
      body = body .. u16(CODE[c] or c:byte())
    end
    body = body .. u16(0xFFFF)
  end
  return Bytes.new(head .. body)
end
local files = { [3] = { file("Hello @!|You got a #./", "*Red* moon", "One|Two|Three"), "talk" } }
local opened = 0
local raw, say = Words.messages(function(n)
  opened = opened + 1
  return files[n][1], files[n][2]
end, function(b, at, insert) return (decode(b, at, b.n, cs, insert)) end)
local function insert(u)
  if u == 0xFFED then
    return "Ana"
  elseif u == 0xFFF0 then
    return "Pear"
  end
end

Lang.set({}, {}, {})
assert(say(3, 0, insert) == "Hello Ana!\nYou got a Pear.")
local text, id = raw(3, 1)
assert(text == " Red  moon" and id == "msg/talk/1" and opened == 1)
local t = Words.put(Words.put({}, "name", "Stone", "item/7/name"), "help", raw(3, 1))
Words.shaped(Words.flat, t, "flat", raw(3, 2))
Words.shaped(Words.line(2), t, "second", raw(3, 2))
Words.put(t, "own", "No id")
assert(
  t.name == "Stone"
    and t.flat == "One Two Three"
    and t.second == "Two"
    and t.own == "No id"
    and Words.put({}, "x", nil, "y").x == nil
)

-- another language at once, and back
local words = {
  ["item/7/name"] = "Stein",
  ["msg/talk/0"] = "Ein {0} f\195\188r {player}!",
  ["msg/talk/1"] = "{FFEE}Roter{FFEE} Mond",
  ["msg/talk/2"] = "Eins\nZwei\nDrei",
}
Lang.set({}, {}, words)
assert(
  t.name == "Stein"
    and t.help == "Roter Mond"
    and t.flat == "Eins Zwei Drei"
    and t.second == "Zwei"
    and t.own == "No id"
)
assert(say(3, 0, insert) == "Ein Pear f\195\188r Ana!")
local later = Words.put({}, "name", "Stone", "item/7/name") -- read while the other language is on
assert(later.name == "Stein")
Lang.set({}, {}, {})
assert(
  t.name == "Stone"
    and t.help == " Red  moon"
    and t.second == "Two"
    and later.name == "Stone"
    and say(3, 1, insert) == "Red moon"
)

-- readers bind what they copy
local Quests = require("src.rom.quests")
local q = Quests.load(
  Bytes.new(("\0"):rep(64)),
  function(a) return a end,
  { count = 2, address = 0, text = 9, friendship = 1 },
  function(f, i) return "text " .. i, "msg/quests/" .. i end
)
Lang.set({}, {}, { ["msg/quests/3"] = "Titel" })
assert(q[1].title == "Titel" and q[1].conditions == "text 4" and q[0].title == "text 0")
Lang.set({}, {}, {})
assert(q[1].title == "text 3")

-- the converter
local j = Import.json('\239\187\191 { "a": ["x\\"y", "\\u00fc\\n", -1.5, true, {}], "b": { "c": [] , "d":null } }')
assert(j.a[1] == 'x"y' and j.a[2] == "\195\188\n" and j.a[3] == -1.5 and j.a[4] == true and #j.b.c == 0)
assert(not pcall(Import.json, '{ "a" 1 }') and not pcall(Import.json, '{ "a": "x }'))
assert(
  Import.convert("{FFEE}Hi{FFEE} {FFED},{FFFD}{FFF2} {FFEC}{99}{41}{FFFE}", cs)
    == "{FFEE}Hi{FFEE} {player},\n{2} {digimon}A"
)
local function read(i)
  return (raw(3, i, function() return " " end))
end
local catalog = {
  files = {
    ["dat/msg/talk.sdb"] = {
      src = { "Hello {FFED}!{FFFD}You got a {FFF0}.{FFFE}", "{FFEE}Red{FFEE} moon{FFFF}", "Something else{FFFF}" },
    },
  },
}
local german = {
  ["Hello {FFED}!{FFFD}You got a {FFF0}.{FFFE}"] = "Ein {FFF0} f\195\188r {FFED}!{FFFE}",
  ["Stone{FFFF}"] = "Stein{FFFF}",
  ["Dark {FFFF}"] = "Finster{FFFF}",
  ["Dark{FFFF}"] = "Dunkel{FFFF}",
  ["Lamp{FFFF}"] = "Lamp{FFFF}",
  ["Water{FFFF}"] = "Wass.{FFFF}",
}
local list = {
  { "item/7/name", "Stone" },
  { "item/8/name", "Lamp" },
  { "race/1", "Dark" },
  { "place/2/name", "Dark" },
  { "element/3", "Water" },
  { "item/9/name", "Robe" },
  { "item/10/name", "" },
  { "msg/talk/1", "Red moon" },
}
local out, r = Import.build(
  list,
  { { "talk", 3, read } },
  catalog,
  german,
  { ["dat/msg/talk.sdb:1"] = "{FFEE}Blut{FFEE}mond{FFFF}" },
  cs
)
assert(
  out["msg/talk/0"] == "Ein {0} f\195\188r {player}!"
    and out["msg/talk/1"] == "{FFEE}Blut{FFEE}mond"
    and not out["msg/talk/2"],
  "one of its own, and never one from the wrong place"
)
assert(out["item/7/name"] == "Stein" and out["race/1"] == "Dunkel" and out["item/8/name"] == nil and r.same == 1)
assert(
  #r.other == 1
    and #r.gaps == 1
    and r.gaps[1][1] == "item/9/name"
    and #r.short == 1
    and #r.shared == 1
    and #r.unclear == 2
)
local s = Import.write({ ["msg/a/10"] = "x", ["msg/a/9"] = "back\\slash\nline" })
assert(s == "msg/a/9 = back\\\\slash\\nline\nmsg/a/10 = x\n")
assert(Lang.parse(s)["msg/a/9"] == "back\\slash\nline")
assert(Import.report(r):find("item/9/name | Robe", 1, true))
print("words of the ROM: all tests passed")
