-- Every condition formats, and EXP values are scaled back up (the ROM stores them divided by 10).
package.path = "./?.lua;" .. package.path
local C = require("data.games.dwds.conditions")
for _, list in ipairs({ C, require("data.games.dawn.conditions") }) do
  for _, c in pairs(list) do
    assert(c.what)
    if c.what ~= "always" then c.text:format("1") end
  end
end
assert(C[7].text:format(tostring(3 * C[7].scale)) == "Machine EXP >= 30")
assert(C[21].ref == "species" and C[19].ref == "item")
print("condition tests passed")
