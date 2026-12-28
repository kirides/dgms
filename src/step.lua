-- Where the start of a game is, for faults that only the console has: each step is written at once to freeze.txt in the save folder, where a
-- thread also writes what the app is in when no picture comes any more (tools/vita/watch.cpp). Elsewhere nothing happens.
--   Step("text")   Step.variant(): L held at "Play" uses the thread of src/writer.lua, to compare
local ok, watch = pcall(require, "vita.watch")
watch = ok and type(watch) == "table" and watch or nil
local S = {}

function S.variant()
  if not watch then return end
  for _, js in ipairs(love.joystick.getJoysticks()) do
    if js:isGamepadDown("leftshoulder") then
      require("src.writer").on = true
      watch.note("L is held: files are written on a thread")
    end
  end
end

return setmetatable(S, {
  __call = function(_, text)
    if watch then watch.note(text) end
  end,
})
