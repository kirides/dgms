-- Which drawing is done in C++ (tools/vita/draw.cpp), chosen once at the start by switches of the settings. The Vita has
-- it in its engine, the app for Android gets it with the game (src/cpp.lua); nil everywhere else, and then the Lua code
-- beside each use draws the same.
--   C.text     text, with and without an outline: src/core/batch.lua
--   C.sprites  the sprites of the field: src/gfx.lua
--   C.boxes    boxes, panels, bars and lines of the menus and battles: src/ui/paint.lua, src/ui/parts.lua
-- "Combine draw calls" (src/core/batch.lua) notes everything first, so there is none of it then.
local C = {}
local engine = require("src.cpp").find("dgms.draw")
engine = type(engine) == "table" and engine.version == 3 and engine or nil
C.there = engine ~= nil

-- started: the settings as they were at the start (src/settings.lua)
function C.choose(started)
  local on = engine and not started.grouped
  C.chosen = true
  C.text = on and started.cppText and engine or nil
  C.sprites = on and started.cppSprites and engine or nil
  C.boxes = on and started.cppBoxes and engine or nil
end

-- A function of C.boxes for Lua: where text stays Lua, src/core/late.lua may still hold back what LÖVE has to know
function C.box(name)
  local f = C.boxes[name]
  if C.text then return f end
  local Late = require("src.core.late")
  return function(...)
    Late.outside()
    return f(...)
  end
end

-- What is on, for the log and perf.txt
function C.names()
  if not C.there or not C.chosen then return "" end
  local out = {}
  for _, name in ipairs({ "text", "sprites", "boxes" }) do
    if C[name] then out[#out + 1] = name end
  end
  return #out > 0 and table.concat(out, " ") or "none"
end

-- For each picture, k: px of the screen for one of the view
function C.scale(k)
  if engine then engine.scale(k) end
end

return C
