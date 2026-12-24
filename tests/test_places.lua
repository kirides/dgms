-- The scripts of the places by number and by offset, and entrances in the middle of one: the end of World DS begins at
-- one of those.
local M = require("src.rom.maps")
local s = M.starts({ [0] = 100, 300, 200 }, 1000)
assert(s[0] == 100 and s[1] == 300 and s.byOffset[200] == 2 and s.of(1) == 1)
assert(s[3] == nil and s.byOffset[50] == nil and s.byOffset[1000] == nil, "neither a place nor inside one")
local inner = s.byOffset[250]
assert(inner and inner > 2 and s[inner] == 250, "goes on at that offset")
assert(s.of(inner) == 2 and s.of(s.byOffset[999]) == 1 and s.of(s.byOffset[101]) == 0, "the place it lies in")
print("ok")
