-- What a Digimon without a nickname is called after a change of its form (src/state.lua, fix "names")
package.path = "./?.lua;" .. package.path
require("tests.utf8stub")
local St = require("src.state")
local Fixes = require("src.fixes")
local content = {
  game = { id = "test", fixes = { { id = "names" } } },
  species = { [0] = { name = "Agumon" }, { name = "RiseGreymon" }, { name = "WarGreymon" } },
}
local m = { id = 2, called = 1 }
local s = { party = { m } }
St.names(s, content)
assert(m.name == "WarGreymon")
Fixes.set(content.game, "names", false)
St.names(s, content)
assert(m.name == "RiseGrey", "eight letters of the name it had")
m.called = nil
St.names(s, content)
assert(m.name == "WarGreym")
St.rename(content, m, "Kiri")
assert(m.name == "Kiri" and m.nick == "Kiri")
content.game = { id = "other" } -- a game without this fix
m.nick = nil
St.names(s, content)
assert(m.name == "WarGreymon")
print("ok")
