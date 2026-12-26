-- Which drawing is done in C++ (tools/vita/draw.cpp), chosen once at the start by switches of the settings. Only the
-- engine of the Vita has it; nil everywhere else, and then the Lua code beside each use draws the same.
--   C.text     text, with and without an outline: src/core/batch.lua
--   C.sprites  the sprites of the field: src/gfx.lua
-- "Combine draw calls" (src/core/batch.lua) notes everything first, so there is none of it then.
local C = {}
local engine = require("src.cpp").find("dgms.draw")
engine = type(engine) == "table" and engine.version == 2 and engine or nil
C.there = engine ~= nil

function C.choose(settings)
  local on = engine and not settings.grouped
  C.text = on and settings.cppText and engine or nil
  C.sprites = on and settings.cppSprites and engine or nil
end

return C
