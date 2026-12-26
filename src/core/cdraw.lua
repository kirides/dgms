-- Which drawing is done in C++ (tools/vita/draw.cpp), chosen once at the start by switches of the settings. Only the
-- engine of the Vita has it; nil everywhere else, and then the Lua code beside each use draws the same.
--   C.text     text, with and without an outline: src/core/batch.lua
--   C.sprites  the sprites of the field: src/gfx.lua
-- "Combine draw calls" (src/core/batch.lua) notes everything first, so there is none of it then.
local C = {}
local engine = require("src.cpp").find("dgms.draw")
engine = type(engine) == "table" and engine.version == 2 and engine or nil
C.there = engine ~= nil

-- started: the settings as they were at the start (src/settings.lua)
function C.choose(started)
  local on = engine and not started.grouped
  C.text = on and started.cppText and engine or nil
  C.sprites = on and started.cppSprites and engine or nil
end

return C
