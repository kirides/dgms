-- The loader of the Android app: versions, the way back, and reading the index: luajit tests/test_loader.lua
package.path = "./tools/android/loader/?.lua;" .. package.path
local files = {}
love = {
  getVersion = function() return 12 end,
  filesystem = {
    createDirectory = function() return true end,
    write = function(p, s)
      files[p] = s
      return true
    end,
    read = function(p) return files[p] end,
    remove = function(p) files[p] = nil end,
    load = function(p) return assert(loadstring(files[p])) end,
    getInfo = function(p)
      if files[p] then return {} end
      for k in pairs(files) do
        if k:sub(1, #p + 1) == p .. "/" then return {} end
      end
    end,
    getDirectoryItems = function(p)
      local out = {}
      for k in pairs(files) do
        out[#out + 1] = k:match("^" .. p .. "/(.+)$")
      end
      return out
    end,
  },
  data = {
    hash = function(_, _, s) return "sum of " .. s end,
    encode = function(_, how, s) return how == "hex" and s or "<" .. s .. ">" end,
  },
}
local V, Json = require("loader.versions"), require("loader.json")
local function add(code, bytes) V.store(code, bytes or "zip " .. code, V.hash("zip " .. code)) end

-- The newest complete and undamaged one starts
local s = V.load()
assert(V.choose(s) == nil)
add(10)
add(20)
files["app/40.zip"] = "half" -- broken off while it was written
add(30, "damaged")
assert(V.choose(s) == 20 and not files["app/30.zip"])

-- Tried twice without getting to run: back to the one before, also after the app was closed
V.starting(s, 20)
s = V.load()
assert(V.choose(s) == 20)
V.starting(s, 20)
s = V.load()
assert(V.choose(s) == 10 and s.bad[20])
V.starting(s, 10)
V.works(s, 10)
s = V.load()
assert(not s.trying and not files["app/20.zip"] and V.choose(s) == 10)
assert(
  V.newer({ versions = { { code = 20, url = "a", sha256 = "b" } } }, 10, s.bad) == nil,
  "a bad one is not loaded again"
)
-- The only one is never given up
assert(not V.failed(s, 10) and V.choose(s) == 10)
V.starting(s, 10)
V.starting(s, 10)
assert(V.choose(s) == 10)
-- An error at the start of a new one, then two good ones: two stay
add(50)
assert(V.failed(s, 50) and V.choose(s) == 10)
add(60)
add(70)
V.starting(s, 70)
V.works(s, 70)
local left = V.installed()
assert(#left == 2 and left[1] == 70 and left[2] == 60)
s.address = 'https://a/"b"'
V.save(s)
assert(V.load().address == s.address and V.load().bad[50])

-- Addresses
assert(
  V.address(" my.server/game/ ") == "https://my.server/game/index.json"
    and V.address("http://a:8/x.json") == "http://a:8/x.json"
)
assert(not V.address("") and not V.address("ftp://a") and not V.address("https://"))
local url, head = V.login("https://me:p%40ss@a/b")
assert(url == "https://a/b" and head.Authorization == "Basic <me:p@ss>")
assert(
  V.resolve("https://a/g/index.json", "x.zip") == "https://a/g/x.zip"
    and V.resolve("https://a/g/index.json", "/x.zip") == "https://a/x.zip"
)
assert(V.resolve("https://me:p@a/index.json", "https://a/x.zip") == "https://me:p@a/x.zip")
assert(
  V.resolve("https://me:p@a/index.json", "https://b/x.zip") == "https://b/x.zip",
  "the login stays with its server"
)

-- The index
local index = assert(
  Json.decode(
    '{"versions": [ {"code": 80, "url": "a.zip", "sha256": "AB", "wrapper": 99}, {"code":75,"url":"b.zip","sha256":"CD","wrapper":1, "notes":"\\u00e4 \\ud83d\\ude00 \\"x\\"", "n": null, "t":[true,false,-1.5e1,{}]}]}'
  )
)
local new, tooNew = V.newer(index, 70, {})
assert(
  new.code == 75
    and tooNew
    and new.notes == 'ä 😀 "x"'
    and new.t[1] == true
    and new.t[2] == false
    and new.t[3] == -15
)
assert(not V.newer(index, 75, {}) and not V.newer({}, 0, {}) and not V.newer("x", 0, {}))
for _, wrong in ipairs({ "", "<html>", "{", '{"a" 1}', "[1,]", '"a', "{} x" }) do
  local v, why = Json.decode(wrong)
  assert(v == nil and why, wrong)
end

-- A version the player chose stays: it starts instead of a newer one and is not cleared away
files, s = {}, { bad = {} }
for _, code in ipairs({ 10, 20, 30, 40 }) do
  add(code)
end
s.pinned = 10
assert(V.choose(s) == 10)
V.starting(s, 40)
V.works(s, 40)
assert(files["app/10.zip"] and files["app/40.zip"] and V.load().pinned == 10)
s.pinned = 20 -- not on the device any more
files["app/20.zip"] = nil
assert(V.choose(s) == 40)
s.pinned = 40 -- does not run: back to the newest that does, and no longer chosen
assert(V.failed(s, 40) and not s.pinned and V.choose(s) == 30)

-- The list: what the server has and what is here, the newest first
local list = V.list({ { code = 50, name = "e", size = 5 }, { code = 30, name = "c" } })
assert(#list == 4 and list[1].code == 50 and not list[1].here and list[2].code == 40 and list[2].here)
assert(list[3].name == "c" and list[3].here and list[4].name == "2026.01.01-0010 UTC")

-- The PS Vita takes only versions that say they are for it
package.loaded["loader.versions"], love._os = nil, "Vita"
local Vita = require("loader.versions")
local both = { versions = { { code = 3, url = "a", sha256 = "b", wrapper = 1 }, { code = 2, url = "a", sha256 = "b", wrapper = 9, vita = 1 } } }
assert(#Vita.offers(both) == 1 and Vita.newer(both, 0, {}).code == 2 and V.newer(both, 0, {}).code == 3)
print("ok")
