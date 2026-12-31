-- The state in C++ behaves like tables of Lua
local a = { hp = 5, name = "x", list = { 1, 2, 3, { deep = true } }, [0] = "zero", [100] = "far", [false] = "no" }
a.me = a
local f = function() return 7 end
a.f = f
local list = a.list
engine.adopt(a)
assert(engine.isView(a) and engine.isView(list) and a.list == list and a.me == a and a.f == f)
assert(type(a) == "table" and getmetatable(a) == nil)
assert(a.hp == 5 and a.name == "x" and a[0] == "zero" and a[100] == "far" and a[false] == "no" and a.nothing == nil)
assert(#list == 4 and list[4].deep)
local n, sum = 0, 0
for k, v in pairs(a) do n = n + 1 end
assert(n == 8, n)
for i, v in ipairs(list) do if type(v) == "number" then sum = sum + i * v end end
assert(sum == 14)
table.insert(list, 1, "first") assert(list[1] == "first" and #list == 5 and list[5].deep)
assert(table.remove(list, 1) == "first" and #list == 4) table.remove(list) assert(#list == 3)
table.sort(list, function(x, y) return x > y end) assert(table.concat(list, ",") == "3,2,1")
assert(select("#", unpack(list)) == 3)
list[#list + 1] = 9 assert(#list == 4) list[4] = nil assert(#list == 3)
list[6] = 6 assert(list[6] == 6 and #list == 3) list[4], list[5] = 4, 5 assert(#list == 6)
-- a field may be taken away while one goes through all
for k in pairs(a) do a[k] = nil end
assert(next(a) == nil)
local base = { x = 1, y = 2 }
local b = engine.adopt(setmetatable({ y = 3 }, { __index = base }))
assert(b.x == 1 and b.y == 3 and rawget(b, "x") == nil) base.x = 10 assert(b.x == 10)
for i = 1, 60 do b["k" .. i] = i end
for i = 1, 60 do assert(b["k" .. i] == i) end
local set = engine.adopt({}) set[list] = true set[base] = 1 assert(set[list] and set[base] == 1 and not set[a])
local w = setmetatable({}, { __mode = "k" }) assert(not pcall(function() engine.adopt(w).x = 1 assert(engine.isView(w)) end))
collectgarbage() local before = engine.stats().objects
do local many = {} for i = 1, 1000 do many[i] = { i = i, t = { i } } end engine.adopt(many) many[1].t[1] = many end
collectgarbage() collectgarbage()
assert(engine.stats().objects <= before + 1, engine.stats().objects .. " " .. before)
assert(not pcall(function() local x = engine.adopt({}) return x.y.z end))
-- two reads in one comparison, compiled: LuaJIT must not move the first behind the second (see fastField in lua/store.cpp)
do
  local x, y = engine.adopt({ race = 3, list = { 4 } }), engine.adopt({ of = 2, list = { 5 } })
  local same = 0
  for i = 1, 2000 do
    if x.race == y.of then same = same + 1 end
    if x.list[1] == y.list[1] then same = same + 1 end
    if x.race < y.of then same = same + 1 end
    x.race = 3 + i % 2
    if x.race ~= 3 + i % 2 then same = same + 1 end
  end
  assert(same == 0, same)
end
print("store ok")
