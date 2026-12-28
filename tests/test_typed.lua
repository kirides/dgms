-- Typed names in Lost Evolution: what was typed has wide letters, what is left of the suggestion has not. No ROM needed.
package.path = "./?.lua;" .. package.path
package.loaded["src.core.view"] = package.loaded["src.core.view"] or { w = 640, h = 360 }
package.loaded["src.gfx"] = package.loaded["src.gfx"] or {}
require("tests.utf8stub")
local App, St, Typed = require("src.app"), require("src.state"), require("src.typed")
local Naming = require("src.scenes.naming")
local Scenes = require("src.core.scenes")
local B = Typed.broad
local species = {
  [0] = { name = "Agumon" },
  { name = "Koromon" },
  { name = "Lilimon" },
  { name = "MegaKabuterimon (Red)", short = "MKabuterimonR" },
}
local content = {
  species = species,
  game = {
    id = "lostevo",
    playerName = "Shuu",
    heroNames = { girl = "Kizuna" },
    start = require("data.games.lostevo.start"),
    maps = { hero = { girlFlag = 9, boy = 1, girl = 2 } },
  },
}

-- as in the original's memory: "Agumon11111" with five wide ones, "Shuu1Y", "1JLY"
local m = { id = 0, name = "Agumon" }
assert(Typed.mon(content, m) == "Agumon", "nobody typed it")
St.rename(content, m, "Agumon11", 6)
assert(Typed.mon(content, m) == "Agumon" .. B("11") and m.name == "Agumon11" and m.kept == 6)
St.rename(content, m, "Agumon11", 0)
assert(Typed.mon(content, m) == B("Agumon11"), "typed anew, letter by letter")
m.kept = nil -- a save from before they were counted
assert(Typed.mon(content, m) == "Agumon" .. B("11"))
St.rename(content, m, "Agumon", 0)
assert(not m.nick and not m.kept)
m.id = 1
St.rename(content, m, "Agumon", 6) -- it keeps its name in a new form
assert(m.nick == "Agumon" and Typed.mon(content, m) == "Agumon", "nobody typed that one either")
m = { id = 3, name = "MegaKabuterimon (Red)" }
assert(Typed.mon(content, m) == "MKabuterimonR" and Typed.kept(content, m) == 13)
St.rename(content, m, "MKabuterimonR", 13)
assert(not m.nick and m.name == "MegaKabuterimon (Red)", "its own name is no nickname")
local other = { species = species, game = { id = "dawn", playerName = "Hero" } }
assert(Typed.mon(other, { id = 0, name = "J1", nick = "J1" }) == "J1", "only one game has two kinds")

-- the player, and the names suggested to both
local state = { flags = {} }
assert(Typed.player(content, state) == "Shuu")
state.flags[9] = true
assert(Typed.player(content, state) == "Kizuna")
state.name = "Kizu7"
assert(Typed.player(content, state) == "Kizu" .. B("7"))
state.nameKept = 0
assert(Typed.player(content, state) == B("Kizu7"))

-- other fonts get them back, but no letters that are wide in a text of the game
local wide = B("Kizu7")
assert(Typed.plain("Hey, " .. wide .. "!\n" .. wide .. "?") == "Hey, Kizu7!\nKizu7?")
assert(Typed.plain("\239\188\168\239\188\176") == "\239\188\168\239\188\176" and Typed.plain(nil) == nil)

-- the keyboard counts the letters that are left
local was, wasState = App.content, App.state
App.content, App.state = content, { flags = {} }
content.battleParts = {}
local n = Naming.new({ max = 8, text = "Lilimon", default = "Lilimon" })
assert(n.kept == 7)
n:delete()
n:add("n")
assert(n.text == "Lilimon" and n.kept == 6, "the same word, but its end is typed")
for _ = 1, 9 do
  n:add("1")
end
assert(n.text == "Lilimon1111" and not n:room(), "16 bytes: 6 and 5 times 2")
n:clear()
for _ = 1, 9 do
  n:add("1")
end
assert(n.text == "11111111")
n:add("J")
assert(n.text == "1111111J" and n.kept == 0, "a full name: the last letter is written over")
n:clear()
n:add("L")
assert(n.kept == 0)
n:default()
assert(n.kept == 7)
-- the islands: called by their number, at most eight letters
do
  local farm = { rules = "src.leislands", longest = 8, max = 4 }
  content.game.farm, content.farm = farm, { suggested = function(i) return "Farm " .. i end, types = {} }
  App.state = { flags = {}, farms = { { type = 0, name = "1JLY", kept = 0 }, { type = 0 } } }
  local k = require("src.events").naming({}, "farm", function() end)
  assert(k.text == "Farm 2" and k.kept == 6 and k.def.max == 8 and k:reach() == 3)
  k:add("J")
  k.def.done(k.text, k.kept)
  assert(Typed.farm(content, App.state, 2) == "Farm 2" .. B("J"))
  assert(Typed.farm(content, App.state, 1) == B("1JLY"))
  App.state.farms[2].name, App.state.farms[2].kept = nil, nil
  assert(Typed.farm(content, App.state, 2) == "Farm 2", "nobody named it")
  content.game.farm, content.farm = nil, nil
end
-- step by step as in the original's memory, without the fix
local Fixes = require("src.fixes")
content.game.fixes = { { id = "keyboard" } }
local function play(own, keys, lines)
  local k, i = Naming.new({ max = 8, text = own, default = own }), 0
  for c in keys:gmatch(".") do
    i = i + 1
    if c == "d" then
      k:delete()
    elseif c == "c" then
      k:clear()
    else
      k:add(c)
    end
    local got = Typed.letters(k.text, k.kept) .. " " .. k:reach()
    local text, wide, cells = unpack(lines[i])
    assert(got == text .. B(wide) .. " " .. cells, own .. " " .. keys:sub(1, i) .. ": " .. got)
  end
end
Fixes.set(content.game, "keyboard", false)
local K = "Koromon"
play(K, "11111dddddddd", {
  { K, "", 5 },
  { K, "", 6 },
  { K, "", 7 },
  { K, "", 8 },
  { K, "", 8 },
  { K, "", 7 },
  { K, "", 6 },
  { K, "", 5 },
  { K, "", 4 },
  { "Koromo", "", 3 },
  { "Koro", "", 2 },
  { "Ko", "", 1 },
  { "", "", 0 },
})
play(K, "1JdddJJ", {
  { K, "", 5 },
  { K, "", 6 },
  { K, "", 5 },
  { K, "", 4 },
  { "Koromo", "", 3 },
  { "Koromo", "J", 4 },
  { "Koromo", "JJ", 5 },
})
play("Tsunomon", "ddJJYYY11d", {
  { "Tsunom", "", 3 },
  { "Tsun", "", 2 },
  { "Tsun", "J", 3 },
  { "Tsun", "JJ", 4 },
  { "Tsun", "JJY", 5 },
  { "Tsun", "JJYY", 6 },
  { "Tsun", "JJYYY", 7 },
  { "Tsun", "JJYYY1", 8 },
  { "Tsun", "JJYYY1", 8 },
  { "Tsun", "JJYYY", 7 },
})
play(K, "1231232d", {
  { K, "", 5 },
  { K, "", 6 },
  { K, "", 7 },
  { K, "", 8 },
  { K, "", 8 },
  { K, "", 8 },
  { K, "", 8 },
  { K, "", 7 },
})
play(K, "1cJ", { { K, "", 5 }, { "", "", 0 }, { "", "J", 1 } })
Fixes.set(content.game, "keyboard", true)
play(K, "1Jddd", { { K, "1", 5 }, { K, "1J", 6 }, { K, "1", 5 }, { K, "", 4 }, { "Koromo", "", 3 } })
play("Tsunomon", "d", { { "Tsunomo", "", 4 } })
local New = require("src.scenes.newgame")
for i, name in ipairs({ "Shuu", "Kizuna" }) do
  local page = New.new(function() end)
  page.sel = i
  page:choose()
  local keys = Scenes.top()
  assert(keys.text == name and keys.def.default == name and keys.kept == #name, "it is there from the beginning")
  keys:delete()
  keys:add("7")
  keys:add("7")
  keys:close(keys.text)
  assert(App.state.name == name:sub(1, -2) .. "77" and App.state.nameKept == #name - 1)
end
App.content, App.state = was, wasState
print("ok")
