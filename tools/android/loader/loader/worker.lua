-- Runs in a thread: looks at the server, and stores a newer version. Says what happens on the channel "loader":
-- { "loading", version }, then one of { "stored", code }, { "none" }, { "newapp" }, { "error", why }.
local address, have, bad = ...
require("love.filesystem")
require("love.data")
local out = love.thread.getChannel("loader")
local V, Json = require("loader.versions"), require("loader.json")

local function get(url)
  local plain, headers = V.login(url)
  local code, body = require("https").request(plain, { headers = headers })
  if code == 0 or not code then error("offline", 0) end
  if code ~= 200 then error("http " .. code, 0) end
  return body
end

local ok, why = pcall(function()
  local index, wrong = Json.decode(get(address))
  if not index then error("index: " .. wrong, 0) end
  local new, tooNew = V.newer(index, have, bad)
  if not new then return out:push({ tooNew and "newapp" or "none" }) end
  out:push({ "loading", tostring(new.version or new.code) })
  local bytes = get(V.resolve(address, new.url))
  if V.hash(bytes) ~= new.sha256:lower() then error("checksum", 0) end
  V.store(new.code, bytes, new.sha256:lower())
  out:push({ "stored", new.code })
end)
if not ok then out:push({ "error", tostring(why) }) end
