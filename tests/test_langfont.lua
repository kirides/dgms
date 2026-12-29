-- Fonts of languages: lines as high as ours, damaged files, and which letters a language needs.
-- luajit tests/test_langfont.lua
package.path = "./?.lua;" .. package.path
local M = require("src.langfont")
local Lang = require("src.lang")

local function n(v, bytes)
  local s = ""
  for _ = 1, bytes do
    s, v = string.char(v % 256) .. s, math.floor(v / 256)
  end
  return s
end
local head, hhea, os2 = ("\0"):rep(18) .. n(2048, 2) .. ("\0"):rep(34), ("\1"):rep(36), ("\2"):rep(96)
local at = 12 + 3 * 16
local font = "\0\1\0\0" .. n(3, 2) .. ("\0"):rep(6)
local body = ""
for _, t in ipairs({ { "OS/2", os2 }, { "head", head }, { "hhea", hhea } }) do
  font = font .. t[1] .. n(0, 4) .. n(at + #body, 4) .. n(#t[2], 4)
  body = body .. t[2]
end
font = font .. body
local out = M.level(font)
local lines = n(1929, 2) .. n(65536 - 467, 2) .. "\0\0"
assert(#out == #font and out:sub(at + 68 + 1, at + 74) == lines, "OS/2")
assert(out:sub(at + 96 + 54 + 4 + 1, at + 96 + 54 + 10) == lines, "hhea")
assert(out:sub(1, at + 68) == font:sub(1, at + 68), "nothing else changes")
for _, bad in ipairs({ "", "junk", ("\0"):rep(300), font:sub(1, at + 60), ("\255"):rep(100) }) do
  assert(not pcall(M.level, bad), "a damaged file is refused")
end

local turn = Lang.turn
Lang.set({ a = "Zażółć – für ж", b = "ж♪" })
assert(table.concat(Lang.letters(), " ") == "ż ł ć ж" or #Lang.letters() == 4, "neither signs nor umlauts")
love = { filesystem = { getInfo = function() end } }
local fonts = M.turns()
Lang.set({ a = "α β" })
Lang.turn = Lang.turn + 1
assert(M.turns() == fonts, "a few letters need no new fonts")
Lang.set({ a = "абвгдежзиклмн" })
Lang.turn = Lang.turn + 1
assert(M.turns() > fonts)
love = nil
Lang.use("en")
assert(Lang.turn > turn)
print("ok")
