-- No shader reads a picture inside the call that reads another one: browsers on Windows (Direct3D) then take both from
-- the same picture. luajit tests/test_shaders.lua
local list = io.popen("grep -rl newShader main.lua src")
local seen = 0
for path in list:lines() do
  local f = assert(io.open(path, "rb"))
  local s = f:read("*a")
  f:close()
  for at in s:gmatch("()Texel%(") do
    seen = seen + 1
    local call = s:sub(at):match("^Texel(%b())")
    assert(not call:sub(2):find("Texel%("), path .. ": Texel inside Texel, use a variable: Texel" .. call)
  end
end
list:close()
assert(seen > 0)
print("shaders ok")
