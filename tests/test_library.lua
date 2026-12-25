-- The imported games, on a file system in memory: luajit tests/test_library.lua
package.path = "./?.lua;" .. package.path
require("src.lang") -- reads its words before there is an invented file system
local files, clock = {}, 0
love = {
  timer = {
    getTime = function()
      clock = clock + 1
      return clock
    end,
  },
  filesystem = {
    createDirectory = function() return true end,
    write = function(p, s)
      files[p] = s
      return true
    end,
    openFile = function(p)
      return files[p] and { read = function() return files[p] end }
    end,
    read = function(p, n)
      local s = files[p]
      return s and (type(n) == "number" and s:sub(1, n) or s)
    end,
    remove = function(p)
      files[p] = nil
      return true
    end,
    load = function(p) return assert(loadstring(files[p])) end,
    getInfo = function(p)
      if files[p] then return { type = "file" } end
      for k in pairs(files) do
        if k:sub(1, #p + 1) == p .. "/" then return { type = "directory" } end
      end
    end,
    getDirectoryItems = function(p)
      local seen, out = {}, {}
      for k in pairs(files) do
        local name = k:sub(1, #p + 1) == p .. "/" and k:sub(#p + 2):match("^[^/]+")
        if name and not seen[name] then
          seen[name] = true
          out[#out + 1] = name
        end
      end
      return out
    end,
  },
}

local dusk = require("data.games.dusk.game")
package.loaded[dusk.reader] = { load = function(rom) return { rom = rom } end }
package.loaded["src.rom.locate"] = { find = function() return {} end, fit = function(game) return game end } -- no real ROM
local rom = ("x"):rep(12) .. dusk.codes[1] .. "rest"
local L = require("src.library")
local wrote = {}
local function part(name, version, fail)
  return {
    name = name,
    version = version,
    label = name,
    write = function(content, out, step)
      wrote[#wrote + 1] = name
      assert(content.rom == rom)
      out("a/b.bin", name .. version)
      step(0.5)
      if fail then error("disk is full", 0) end
      out("c", "\0\1")
    end,
  }
end
local parts = { part("tables", 1), part("pictures", 1) }
L.store = { parts = function() return parts end, open = function(_, open) return open("tables", "a/b.bin"):read() end }
local function run(all)
  wrote = {}
  local job = assert(L.import(rom, 'C:\\my "games"\\dusk.nds', all))
  local last = 0
  while not job:step() do
    assert(job.progress >= last)
    last = job.progress
  end
  return job
end

assert(not L.import("nothing", "x") and select(2, L.import("nothing")):find("not supported"))
assert(L.state(dusk) == "none")
local job = run()
assert(not job.error and job.progress == 1 and L.state(dusk) == "ready" and L.open(dusk) == "tables1")
assert(L.manifest("dusk").source == 'C:\\my "games"\\dusk.nds')
run()
assert(#wrote == 0, "nothing to do")
run(true)
assert(#wrote == 2, "all again")

parts[2] = part("pictures", 2)
assert(L.state(dusk) == "update")
run()
assert(#wrote == 1 and wrote[1] == "pictures" and files["library/dusk/pictures/a/b.bin"] == "pictures2")

parts[1] = part("tables", 2, true) -- fails halfway: not counted, the rest is still good
assert(run().error == "disk is full" and L.state(dusk) == "update")
parts[1] = part("tables", 2)
run()
assert(#wrote == 1 and L.state(dusk) == "ready")

parts = { part("tables", 2) } -- a part nobody reads any more goes
run(true)
for p in pairs(files) do
  assert(not p:find("pictures"), p)
end

files["library/dusk/rom/game.nds"] = rom -- the copy serves an update of the engine
files["library/dusk/manifest.lua"] = "return { parts = { rom = 1 } }"
assert(L.findRom(dusk) == rom and not L.findRom(dusk, true))
files["rom.nds"] = rom
assert(L.findRom(dusk) == rom and not L.findRom(require("data.games.dawn.game")))

-- a ROM in a packed file is not unpacked here but handed over, and opening one says what is wrong with it
local function tar(name, data)
  local head = name
    .. ("\0"):rep(124 - #name)
    .. ("%011o\0"):format(#data)
    .. ("\0"):rep(20)
    .. "0"
    .. ("\0"):rep(100)
    .. "ustar\0"
    .. "00"
  return head .. ("\0"):rep(512 - #head) .. data .. ("\0"):rep(-#data % 512) .. ("\0"):rep(1024)
end
files["rom.nds"], files["library/dusk/manifest.lua"] = nil, 'return { parts = {}, source = "dusk.tar" }'
local packed, read = tar("a.nds", rom), L.readFile
L.readFile = function() return packed end
local got, source, inside = L.findRom(dusk)
assert(got == nil and source == "dusk.tar" and inside == packed)
packed = tar("note.txt", "nothing")
local ok, why = pcall(L.openRom, "no such file")
assert(not ok and why == require("src.lang").text("archive.none"), why)
packed = "PK\3\4 cut off"
ok, why = pcall(L.openRom, "no such file")
assert(not ok and why == require("src.lang").text("archive.damaged"), why)
L.readFile = read
print("library tests passed")
