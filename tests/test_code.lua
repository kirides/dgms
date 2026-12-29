-- The compiled files that are kept for the next start (src/code.lua):  luajit tests/test_code.lua
package.path = "./?.lua;" .. package.path
local files, reads, now =
  { ["version.txt"] = "1", ["here/a.lua"] = "return { ... }", ["here/bad.lua"] = "return +" }, {}, 0
love = {
  _os = "Vita",
  timer = { getTime = function() return now end },
  filesystem = {
    getInfo = function(n) return files[n] and {} end,
    read = function(n)
      reads[n] = (reads[n] or 0) + 1
      return files[n]
    end,
    write = function(n, s) files[n] = s end,
    append = function(n, s) files[n] = (files[n] or "") .. s end,
    remove = function(n) files[n] = nil end,
  },
}
local usual = {}
for i, f in ipairs(package.loaders) do
  usual[i] = f
end
local function start()
  local l = package.loaders
  for i = #l, 1, -1 do
    l[i] = nil
  end
  for i, f in ipairs(usual) do
    l[i] = f
  end
  package.loaded["here.a"], reads, now = nil, {}, 0
  local C = dofile("src/code.lua")
  C.install()
  return C
end
local function try() return require("here.a")[1] == "here.a" and (reads["here/a.lua"] or 0) end

local C = start()
assert(try() == 1)
C.update() -- too early
local before = #files["code.bin"]
now = 10
C.update()
assert(#files["code.bin"] > before)
start()
assert(try() == 0) -- ready made
local ok, why = pcall(require, "here.bad")
assert(not ok and why:find("here/bad.lua", 1, true))
assert(not pcall(require, "here.none"))

files["version.txt"] = "2" -- a new version
C = start()
assert(try() == 1)
now = 10
C.update()
files["code.bin"] = files["code.bin"]:sub(1, -5) -- cut short
C = start()
assert(try() == 1)
now = 10
C.update()
start()
assert(try() == 0)

-- many new ones: some with every picture, and in the end all are there
for i = 1, 9 do
  files["here/m" .. i .. ".lua"] = "return " .. i
end
C = start()
C.PIECE = 1
for i = 1, 9 do
  assert(require("here.m" .. i) == i)
end
now = 10
local frames, size = 0, #files["code.bin"]
repeat
  C.update()
  frames, before, size = frames + 1, size, #files["code.bin"]
until size == before
assert(frames == 10)
start()
for i = 1, 9 do
  package.loaded["here.m" .. i] = nil
  assert(require("here.m" .. i) == i and not reads["here/m" .. i .. ".lua"])
end

-- another version: what the one before needed can be compiled before it is asked for
files["version.txt"], files["here/m3.lua"], files["here/m4.lua"] = "3", nil, "return 44"
for i = 1, 9 do
  package.loaded["here.m" .. i] = nil
end
C = start()
local warm = 0
while C.warm() do
  warm = warm + 1
end
assert(warm >= 8 and warm <= 9, warm) -- without the one that is gone
reads = {}
assert(require("here.m4") == 44 and not reads["here/m4.lua"])
now = 20
repeat
  size = #files["code.bin"]
  C.update()
until size == #files["code.bin"]
C = start()
package.loaded["here.m4"] = nil
assert(not C.warm() and require("here.m4") == 44 and not reads["here/m4.lua"])

love._os, files["code.bin"] = "Windows", nil
start()
assert(files["code.bin"] == nil)
print("ok")
