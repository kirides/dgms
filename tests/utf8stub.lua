-- LÖVE has the module utf8, plain LuaJIT has not. Enough of it for the tests, which only use plain letters.
if not pcall(require, "utf8") then
  package.loaded.utf8 = {
    len = function(s) return #s end,
    offset = function(s, n)
      if n < 0 then return #s > 0 and #s + n + 1 or nil end
      return n
    end,
  }
end
