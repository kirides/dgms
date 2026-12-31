-- LuaJIT on the Vita and on Android, on in the launcher and by the setting in a game:  luajit tests/test_compiler.lua
package.path = "./?.lua;" .. package.path
local native = engine -- the native one has a rule of its own, see below
engine = nil
local on, flushed, said = true, 0, {}
local real = jit
jit = {
  status = function() return on end,
  on = function() on = true end,
  off = function() on = false end,
  flush = function() flushed = flushed + 1 end,
}
local Settings = { started = { compiler = false } }
package.loaded["src.settings"] = Settings
package.loaded["src.log"] = { info = function(_, text, ...) said[#said + 1] = text:format(...) end }

love = { _os = "Windows" }
local C = dofile("src/compiler.lua")
C.play(true)
assert(on and not C.available(), "elsewhere it stays as it is")

love._os = "Vita"
C = dofile("src/compiler.lua")
C.apply()
assert(on and #said == 0, "the launcher keeps it")
C.play(true)
assert(not on and flushed == 1, "a game begins")
Settings.started.compiler = true
C.apply()
assert(on and flushed == 1)
Settings.started.compiler = false
C.apply()
assert(not on and flushed == 2)
C.play(false)
assert(on, "back in the launcher")
assert(table.concat(said, " ") == "off on off on")
for _, os in ipairs({ "Android", "Vita", "Windows", "Linux" }) do
  love._os = os
  assert((dofile("src/compiler.lua").available() == true) == (os == "Android" or os == "Vita"), os)
end
engine = {}
for _, os in ipairs({ "Android", "Vita", "Windows" }) do
  love._os = os
  assert((dofile("src/compiler.lua").available() == true) == (os == "Vita"), "the native engine keeps it on Android")
end
jit, engine = real, native
print("ok")
