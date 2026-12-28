-- Where the start of a game is, for faults that only the console has: each step is written at once to freeze.txt in the save folder, where a
-- thread also writes what the app is in when no picture comes any more (tools/vita/watch.cpp). Elsewhere nothing happens.
--   require("src.step")("text")
local ok, watch = pcall(require, "vita.watch")
watch = ok and type(watch) == "table" and watch or nil
return function(text)
  if watch then watch.note(text) end
end
