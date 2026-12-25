-- The version history: every entry is well formed, and its changes are numbered without a gap. luajit
-- tests/test_version.lua
package.path = "./?.lua;" .. package.path
local packed
love = { filesystem = { read = function(name) return name == "version.txt" and packed or nil end } }
local Lang, Version = require("src.lang"), require("src.version")

local f = assert(io.open("lang/en/ui.txt", "rb"))
local en = Lang.parse(f:read("*a"))
f:close()

local known, newer = {}, nil
for i, v in ipairs(Version.list) do
  assert(v.id:match("^%d+$") and not known[v.id], "id " .. v.id)
  known[v.id] = v
  if v.version then
    assert(v.version:match("^%d%d%d%d%.%d%d%.%d%d%-%d%d%d%d$"), v.version)
    assert(not newer or v.version < newer, v.version .. ": the newest comes first")
    newer = v.version
  else
    assert(i == 1, "only the first entry has no version")
  end
end
Lang.set({}, en, {})
for id in pairs(en) do
  local of, n = id:match("^history%.(%d+)%.(%d+)$")
  if of then
    assert(known[of], id .. ": no such entry")
    assert(tonumber(n) <= #Version.changes(known[of]), id .. ": one before it is missing")
  end
end

Lang.set({ ["history.99.2"] = "Zwei" }, { ["history.99.1"] = "One", ["history.99.2"] = "Two" }, {})
local c = Version.changes({ id = "99" })
assert(#c == 2 and c[1] == "One" and c[2] == "Zwei" and #Version.changes({ id = "98" }) == 0)

assert(Version.now() == nil)
packed = "2026.12.24-1045\n"
assert(Version.now() == "2026.12.24-1045")
print("version tests passed")
