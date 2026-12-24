-- Run: luajit tests/test_named.lua   Long names under the platforms of the Digivolution page
package.path = "./?.lua;" .. package.path
love = { graphics = {} }
require("tests.utf8stub")
local named = require("src.ui.digimonpage").named
local font = { getWidth = function(_, s) return #s * 5 end }
local function is(name, w, text)
  local got = table.concat(named(name, w, font), "/")
  assert(got == text, got)
end
is("Gabumon", 50, "Gabumon")
is("WereGarurumon(Blue)", 50, "Were/Garurumon/(Blue)")
is("WereGarurumon(Blue)", 70, "WereGarurumon/(Blue)")
is("Imperialdramon Dragon Mode", 75, "Imperialdramon/Dragon Mode")
is("MetalSeadramon", 50, "Metal/Seadramon")
is("Kabuterimonster", 50, "Kabuter...")
is("Aa Bb Cc Dd Ee", 25, "Aa Bb/Cc Dd/Ee")

-- The forms in the DigiDex: what the next ones take fits below the card, even in the narrow window
local App, Page = require("src.app"), require("src.ui.digimonpage")
font.getWrap = function(_, text, w) -- as LÖVE does, 5 px a letter
  local out = {}
  for word in text:gmatch("%S+") do
    if #out > 0 and (#out[#out] + 1 + #word) * 5 <= w then
      out[#out] = out[#out] .. " " .. word
    else
      out[#out + 1] = word
    end
  end
  return w, out
end
App.fonts = { small = font, tiny = font }
local level = { { type = 2, value = 1200 }, { type = 11, value = 240 }, { type = 17, value = 80 } }
App.content = {
  game = { conditions = require("data.games.dwds.conditions") },
  species = {
    [1] = { name = "Agumon", evolutions = {} },
    [2] = {
      name = "Greymon",
      degeneratesTo = 1,
      evolutions = { { target = 3, level = 36, needs = level }, { target = 1, level = 30, needs = {} } },
    },
    [3] = { name = "MetalGreymon", degeneratesTo = 2, evolutions = {} },
  },
}
local columns, before, need = Page.shared(2, 262)
assert(#columns == 2 and before == 1 and columns[1].w == 56 and columns[1].forms[1].bare and not columns[2].w)
assert(need >= 2 * 9 * (1 + #select(2, font:getWrap(columns[2].forms[1].text, 262 - 56 - 51))), "room for every line")
columns, before = Page.shared(2, 480)
assert(#columns == 3 and not before and columns[1].w)
columns, before = Page.shared(3, 262)
assert(#columns == 2 and not before and not columns[2].forms[1].bare, "the last form: as it was")
columns = Page.shared(2, 480, { [1] = true, [2] = true })
assert(columns[3].forms[1].unknown and not columns[1].forms[1].unknown, "MetalGreymon was never met")
print("names ok")
