-- What is kept on the disk (src/diskcache.lua):  luajit tests/test_diskcache.lua
package.path = "./?.lua;" .. package.path
local files, full, opened, removed = {}, false, {}, 0 -- opened: how often, by path
local function below(dir)
  local out, seen = {}, {}
  for path in pairs(files) do
    local name = path:sub(1, #dir + 1) == dir .. "/" and path:sub(#dir + 2):match("^[^/]+")
    if name and not seen[name] then
      seen[name], out[#out + 1] = true, name
    end
  end
  return out
end
local now = 0
love = {
  timer = { getTime = function() return now end },
  filesystem = {
    getInfo = function(p) return files[p] and { size = #files[p] } or below(p)[1] and {} or nil end,
    read = function(p) return files[p] end,
    write = function(p, s)
      if full then return false, "disk full" end
      files[p] = s
      return true
    end,
    append = function(p, s)
      if full then return false, "disk full" end
      assert((opened[p] or 0) == 0, "never written while it is open")
      files[p] = (files[p] or "") .. s
      return true
    end,
    newFile = function(p)
      if not files[p] then return nil end
      local at, file = 0, {}
      opened[p] = (opened[p] or 0) + 1
      function file.seek(_, n)
        at = n
        return true
      end
      function file.read(_, n) return files[p]:sub(at + 1, at + n) end
      function file.close() opened[p] = opened[p] - 1 end
      return file
    end,
    remove = function(p)
      files[p], removed = nil, removed + 1
    end,
    createDirectory = function() return true end,
    getDirectoryItems = below,
  },
  data = {
    compress = function(_, _, s) return "z" .. s end,
    decompress = function(_, _, s)
      assert(s:sub(1, 1) == "z")
      return s:sub(2)
    end,
  },
}
local settings = { diskCache = true }
package.loaded["src.settings"] = settings
package.loaded["src.log"] = { warn = function() end }
local Disk = require("src.diskcache")

local sprite = { w = 8, h = 16, rgba = "\0;}{:\255s5", anims = { [0] = { { ax = -3, flip = true, ticks = 0.5 } }, {} } }
local again = Disk.unpack(Disk.pack(sprite))
assert(again.rgba == sprite.rgba and again.anims[0][1].ax == -3 and again.anims[0][1].flip == true)
assert(again.anims[0][1].ticks == 0.5 and #again.anims == 1 and Disk.unpack(Disk.pack(false)) == false)
assert(Disk.pack({ f = print }) == nil and Disk.pack(setmetatable({}, {})) == nil, "no functions, nothing special")

local BIN, IDX = "cache/dawn/pictures.bin", "cache/dawn/pictures.idx"
files["cache/version"], files["cache/dawn/old"] = "0", "zt"
local keep, calls = Disk.keeper("dawn"), 0
local function make()
  calls = calls + 1
  return sprite
end
assert(keep("a", make) == sprite and calls == 1 and not files["cache/dawn/old"], "what an older version made is gone")
assert(keep("a", make).rgba == sprite.rgba and calls == 1, "from the disk")
assert(keep("b2", function() return "two" end) == "two" and keep("b2") == "two" and not files[BIN], "not written yet")
Disk.update()
assert(not files[BIN])
now = now + 2
Disk.update()
assert(files[BIN] and keep("b2") == "two" and keep("a").w == 8 and opened[BIN] == 1)
assert(files[IDX] == ("#\na 0 %d\nb2 %d 7\n"):format(#files[BIN] - 7, #files[BIN] - 7), files[IDX])
local good = files[BIN]
for _, broken in ipairs({ "z" .. ("?"):rep(#good - 1), "", "zs99:abc", good:sub(1, 20) }) do
  files[BIN], calls = broken, 0
  assert(keep("a", make).w == 8 and calls == 1, "a damaged file is made anew")
  Disk.flush()
  assert(keep("a", make).w == 8)
end
assert(not pcall(keep, "b", error) and keep("b") == nil, "an error is not kept")
assert(keep("c", function() end) == nil and keep("c") == nil)
assert(type(keep("d", function() return { print } end)[1]) == "function" and keep("d") == nil)

-- another run of the game finds it, also after the index was cut short
Disk.clear("dawn")
keep("a", make)
Disk.flush()
package.loaded["src.diskcache"] = nil
local Later = require("src.diskcache")
opened, calls = {}, 0
assert(Later.keeper("dawn")("a", make).w == 8 and calls == 0)
files[IDX], opened = files[IDX] .. "x 9", {}
package.loaded["src.diskcache"] = nil
assert(require("src.diskcache").keeper("dawn")("a", make).w == 8 and calls == 0)

-- files of their own, of older versions: found, taken over when they are read, and the rest by moves()
opened = {}
files = { ["cache/version"] = "1", ["cache/dawn/a"] = "zs1:A", ["cache/dawn/b"] = "zs1:B", ["cache/dusk/a"] = "zt" }
package.loaded["src.diskcache"] = nil
Disk = require("src.diskcache")
keep = Disk.keeper("dawn")
assert(keep("a") == "A" and not files[BIN] and keep("none") == nil)
removed = 0
local moves = Disk.moves("dawn")
assert(#moves == 6)
for _, f in ipairs(moves) do
  f()
  assert(files[BIN] or removed == 0, "nothing goes before it is safe")
end
assert(removed == 2 and not files["cache/dawn/a"] and not files["cache/dawn/b"] and files["cache/dusk/a"])
assert(keep("a") == "A" and keep("b") == "B" and #files[BIN] == 10 and #Disk.moves("dawn") == 0)

Disk.keeper("dawn-de")("a", make)
Disk.keeper("dawnish")("a", make)
Disk.flush()
local size = 0
for _, f in ipairs({ BIN, IDX, "cache/dawn-de/pictures.bin", "cache/dawn-de/pictures.idx" }) do
  size = size + #files[f]
end
assert(Disk.size("dawn") == size)
Disk.clear("dawn")
assert(not files[BIN] and not files["cache/dawn-de/pictures.bin"] and files["cache/dawnish/pictures.bin"])
assert(opened[BIN] == 0 and keep("a") == nil)

settings.diskCache, calls = false, 0
keep("e", make)
assert(calls == 1 and #Disk.moves("dusk") == 0, "switched off")
settings.diskCache = true
assert(keep("e") == nil)
full = true
assert(keep("f", make) == sprite)
Disk.flush()
assert(not Disk.on() and keep("g", make) == sprite, "without room the game goes on without it")
print("ok")
