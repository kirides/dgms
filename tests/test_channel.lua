-- The update channel: what the player types becomes the place of an index.json. luajit tests/test_channel.lua
package.path = "./?.lua;" .. package.path
local C = require("src.channel")
local RAW = "https://raw.githubusercontent.com/kirides/dgms/"
for text, want in pairs({
  [C.DEFAULT] = RAW .. "update-info/index.json",
  ["github.com/kirides/dgms"] = RAW .. "update-info/index.json",
  ["https://GitHub.com/kirides/dgms.git/"] = RAW .. "update-info/index.json",
  ["https://github.com/kirides/dgms/releases/tag/x"] = RAW .. "update-info/index.json",
  ["https://github.com/kirides/dgms/blob/test/a/my.json"] = RAW .. "test/a/my.json",
  ["https://github.com/kirides/dgms/tree/test"] = RAW .. "test/index.json",
  [" my.server/game/ "] = "https://my.server/game/index.json",
  ["my.server:8000"] = "https://my.server:8000/index.json",
  ["HTTP://192.168.0.5:8000/x.json"] = "http://192.168.0.5:8000/x.json",
  ["https://me:p%40ss@a/b"] = "https://me:p%40ss@a/b/index.json",
  ["C:\\Games\\dgms\\"] = "C:\\Games\\dgms\\index.json",
  ['"C:\\My Games\\dgms"'] = "C:\\My Games\\dgms\\index.json",
  ["c:/games/other.json"] = "c:/games/other.json",
  ["\\\\nas\\share"] = "\\\\nas\\share\\index.json",
  ["/srv/dgms"] = "/srv/dgms/index.json",
  ["ux0:/data/dgms"] = "ux0:/data/dgms/index.json",
  ["file:///C:/My%20Games"] = "C:/My Games/index.json",
  ["file:///srv/dgms"] = "/srv/dgms/index.json",
  ["file://nas/share"] = "\\\\nas\\share\\index.json",
}) do
  local got = C.index(text)
  assert(got == want, ("%s: %s, not %s"):format(text, tostring(got), want))
  assert(C.isLocal(got) == (got:match("^http") == nil), text)
  assert(C.index(got) == got, text .. ": the same again")
end
for _, wrong in ipairs({ "", "  ", "ftp://a", "https://", "http:///x", "a b.de/x", "file://" }) do
  assert(C.index(wrong) == nil, wrong)
end
print("channel ok")
