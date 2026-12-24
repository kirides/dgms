-- The beginning of Dawn and Dusk: choosing a team, and the one that stays when the others turn back into rookies. No
-- ROM needed.
package.path = "./?.lua;" .. package.path
require("tests.utf8stub")
local St = require("src.state")
local App = require("src.app")
local Packs = require("src.scenes.packs")
local Scenes = require("src.core.scenes")

local species = {}
local function add(id, name, from, level)
  species[id] = {
    id = id,
    name = name,
    evolutions = {},
    degeneratesTo = from,
    base = {
      level = level,
      hp = 40,
      sp = 20,
      atk = 10,
      def = 10,
      spirit = 10,
      spd = 10,
      race = 0,
      aptitude = 50,
      traits = {},
      skills = {},
      growth = 0,
      statType = 0,
      resist = {},
    },
  }
end
add(1, "Baby", nil, 1)
add(11, "Rookie", 1, 2)
add(12, "Other", 1, 3)
add(21, "Champion", 11, 15)
add(31, "Ultimate", 21, 30)
local content = {
  species = species,
  count = 0,
  game = { stages = { { 10, 0 }, { 20, 1 }, { 30, 2 }, { 40, 3 } } },
  packs = {
    title = "",
    ask = "",
    answers = { "Yes", "No" },
    {
      name = "A",
      text = "",
      members = { { species = 31, level = 35 }, { species = 12, level = 20 }, { species = 21, level = 35 } },
    },
    { name = "B", text = "", members = { { species = 11, level = 5 } } },
  },
}
App.content = content
App.state = { party = {}, reserve = {}, farm = {}, scan = {}, flags = {}, items = {}, money = 0 }

local begun = 0
local p = Packs.new(function() begun = begun + 1 end)
p:pressed("up")
assert(p.sel == 2)
p:pressed("down")
assert(p.sel == 1)
p:pressed("primary")
p:pressed("down")
p:pressed("primary") -- no, choose again
assert(begun == 0 and not p.asking and #App.state.party == 0)
p:pressed("primary")
p:pressed("primary")
local function naming(title, text, answer) -- a nickname for each, the one in the middle first
  local n = Scenes.top()
  assert(begun == 0 and n.def.title == "A nickname for " .. title and n.text == text, n.def.title)
  n:close(answer)
end
naming("Other", "Other", "Other")
naming("Ultimate", "Ultimate", "Ulti")
naming("Champion", "Champion", nil)
assert(
  App.state.party[1].name == "Ulti"
    and App.state.party[1].nick == "Ulti"
    and not App.state.party[2].nick
    and not App.state.party[3].nick
)
St.rename(content, App.state.party[1], "Ultimate")
assert(begun == 1 and #App.state.party == 3)
local names = {}
for _, m in ipairs(App.state.party) do
  names[#names + 1] = m.name .. m.level
end
assert(table.concat(names, " ") == "Ultimate35 Other20 Champion35", table.concat(names, " "))

App.state.party[1].nick, App.state.party[1].name = "Rex", "Rex"
local place = App.state.party[1].place
St.rookies(App.state, content, 12)
local a, b, c = App.state.party[1], App.state.party[2], App.state.party[3]
assert(a.id == 11 and a.level == 2 and a.name == "Rex" and a.place == place and a.hp == a.stats.hp)
assert(b.id == 12 and b.level == 20)
assert(c.id == 11 and c.name == "Rookie")

-- A flag that tells the scripts which game of the pair it is
content.game.maps =
  { constants = { [7] = true, [8] = false }, story = { map = 1, trigger = 0, flags = { [9] = true } } }
local s = St.new(content)
assert(s.flags[7] and s.flags[8] == nil and s.flags[9])
-- Flags that are gone after loading a game, as after "Continue" in the original
content.game.maps.passing = { { 0, 5 }, { 7, 8 } }
for f = 0, 9 do
  s.flags[f] = true
end
St.forget(s.flags, content.game.maps)
assert(not s.flags[0] and not s.flags[5] and s.flags[6] and s.flags[7] and not s.flags[8] and s.flags[9])
print("ok")
