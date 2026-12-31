-- Whether LuaJIT compiles while a game is played, on the Vita and on Android. It gives up on most of what it tries
-- there: drawing is calls of LÖVE, and many small functions are made on the way. Giving up is an error inside LuaJIT,
-- which is slow on Android: on a tablet a picture of a battle took 5.8 ms with it and 4.5 ms without. In the emulator
-- of the Vita the pauses at new places and in battles are shorter without it. The launcher keeps it, for importing
-- and preparing pictures. The native engine (native/) leaves it on: over a longer session on a Moto G3 the
-- rules took 13 to 19 % less with it. The setting "compiler" is for comparing both on a real device.
local C = { playing = false }
local there = love ~= nil and (love._os == "Vita" or love._os == "Android" and not engine) and jit ~= nil and jit.status()

function C.available() return there end
function C.on() return jit ~= nil and jit.status() == true end

-- After a change of the setting, or of C.playing
function C.apply()
  local want = not C.playing or require("src.settings").started.compiler
  if not there or C.on() == want then return end
  if want then
    jit.on()
  else
    jit.off()
    jit.flush() -- what was compiled before would still run
  end
  require("src.log").info("compiler", "%s", want and "on" or "off")
end

-- playing: a game begins; otherwise the launcher is there
function C.play(playing)
  C.playing = playing
  C.apply()
end

return C
