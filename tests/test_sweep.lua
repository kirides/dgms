-- Old pictures are moved aside at once and deleted on a thread, which can be stopped: luajit tests/test_sweep.lua
package.path = "./?.lua;" .. package.path
local files, dirs, code, given, slept = {}, {}, nil, nil, 0
local function has(p)
  if files[p] then return "file" end
  for k in pairs(files) do
    if k:sub(1, #p + 1) == p .. "/" then return "directory" end
  end
  return dirs[p] and "directory" or nil
end
local function items(p)
  local out, seen = {}, {}
  for _, list in ipairs({ files, dirs }) do
    for k in pairs(list) do
      local rest = p == "" and k or k:sub(1, #p + 1) == p .. "/" and k:sub(#p + 2) or nil
      local name = rest and rest:match("^[^/]+")
      if name and not seen[name] then
        seen[name], out[#out + 1] = true, name
      end
    end
  end
  return out
end
local function short(p) return assert(p:match("^/save/(.+)$"), p) end
local realRemove, realRename = os.remove, os.rename
os.remove = function(p)
  p = short(p)
  if files[p] or dirs[p] and #items(p) == 0 then
    files[p], dirs[p] = nil, nil
    return true
  end
  return nil, "no"
end
local able = true
os.rename = function(a, b)
  if not able then return nil, "no" end
  a, b = short(a), short(b)
  for _, list in ipairs({ files, dirs }) do
    local moved = {}
    for k in pairs(list) do
      if k == a or k:sub(1, #a + 1) == a .. "/" then moved[#moved + 1] = k end
    end
    for _, k in ipairs(moved) do
      list[b .. k:sub(#a + 1)], list[k] = list[k], nil
    end
  end
  return true
end
local halted = false
package.loaded["love.filesystem"], package.loaded["love.timer"] = true, true
love = {
  timer = { getTime = function() return 0 end, sleep = function() slept = slept + 1 end },
  filesystem = {
    getSaveDirectory = function() return "/save" end,
    getInfo = function(p)
      local kind = has(p)
      return kind and { type = kind, size = 0 } or nil
    end,
    read = function(p) return files[p] end,
    write = function(p, s)
      files[p] = s
      return true
    end,
    append = function(p, s)
      files[p] = (files[p] or "") .. s
      return true
    end,
    createDirectory = function(p)
      dirs[p] = true
      return true
    end,
    remove = function(p)
      files[p], dirs[p] = nil, nil
    end,
    getDirectoryItems = items,
  },
  data = {},
  thread = {
    newThread = function(text)
      code = text
      return { start = function(_, ...) given = { ... } end, wait = function() end }
    end,
    newChannel = function()
      return { getCount = function() return halted and 1 or 0 end, push = function() halted = true end }
    end,
  },
}
package.loaded["src.settings"] = { diskCache = true }
package.loaded["src.log"] = { warn = function() end, info = function() end }
local function fresh()
  package.loaded["src.diskcache"], code, given, halted, slept = nil, nil, nil, false, 0
  return require("src.diskcache")
end
local function old(top)
  dirs[top], dirs[top .. "/dwds"], files[top .. "/version"] = true, true, "1"
  for i = 1, 50 do
    files[top .. "/dwds/walk-" .. i] = "x"
  end
end
local function count(top)
  local n = 0
  for k in pairs(files) do
    if k:sub(1, #top) == top then n = n + 1 end
  end
  return n
end

old("cache")
files["save-dwds.lua"] = "save"
local Disk = fresh()
Disk.keeper("dwds")("a")
assert(count("cache-old1/") == 51 and files["cache/version"] == "5" and count("cache/dwds/walk") == 0 and slept == 0)
-- Stopped before the end, the rest is for the next start, also when there is a second folder
halted = true
assert(loadstring(code))(unpack(given))
assert(count("cache-old1/") == 51)
old("cache-old2")
Disk = fresh()
Disk.keeper("dwds")("a")
assert(#given[3] == 2)
assert(loadstring(code))(unpack(given))
assert(count("cache-old") == 0 and not has("cache-old1") and not has("cache-old2"))
assert(files["save-dwds.lua"] == "save" and files["cache/version"] == "5" and slept > 100)
-- Nothing old: no thread. Where moving does not work, all is deleted as before
Disk = fresh()
Disk.keeper("dwds")("a")
assert(not code)
Disk.stop()
files["cache/version"], able = "1", false
files["cache/dwds/walk-1"] = "x"
Disk = fresh()
Disk.keeper("dwds")("a")
assert(count("cache/dwds/walk") == 0 and files["cache/version"] == "5" and not code)
-- A folder that was emptied but is still there, as on the Vita: what is not known is not looked for, and the store goes to a new folder
able, love._os = true, "Vita"
files["cache/dwds/pictures.bin"], files["cache/dwds/pictures.idx"], dirs["cache/dwds"] = "abc", "a 0 3\n", true
local looked, read = 0, love.filesystem.read
love.filesystem.read = function(p)
  looked = looked + (p:match("^cache/dwds/[^p]") and 1 or 0)
  return read(p)
end
Disk = fresh()
local keep = Disk.keeper("dwds")
keep("b")
keep("c")
assert(looked == 0 and files["cache/dwds/pictures.bin"] == "abc" and files["cache/dwds/pictures.idx"] == "a 0 3\n#\n")
assert(has("cache-old1") == "directory" and count("cache-old1/") == 0)
-- With files of their own beside it nothing changes
files["cache/dwds/pictures.idx"], files["cache/dwds/b"] = "a 0 3\n", "x"
Disk = fresh()
Disk.keeper("dwds")("c")
assert(looked == 1 and files["cache/dwds/pictures.idx"] == "a 0 3\n" and files["cache/dwds/b"])
os.remove, os.rename = realRemove, realRename
print("ok")
