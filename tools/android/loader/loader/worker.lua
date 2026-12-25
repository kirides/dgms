-- Runs in a thread: looks at the server, and stores a newer version. Says what happens on the channel `out`:
-- { "offers", list } with all this app can run, { "loading", version }, then one of { "stored", code }, { "none" }, { "newapp" }, { "error", why }.
-- want: the code of a version to fetch, false for none; nil means the newest, if it is newer than `have`.
local out, address, have, want, bad = ...
require("love.filesystem")
require("love.data")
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
  local offers = {}
  for i, v in ipairs(V.offers(index)) do
    offers[i] = {
      code = v.code,
      name = tostring(v.version or v.code),
      notes = type(v.notes) == "string" and v.notes or nil,
      size = tonumber(v.size),
    }
  end
  out:push({ "offers", offers })
  local new, tooNew
  if want == nil then
    new, tooNew = V.newer(index, have, bad)
  elseif want then
    for _, v in ipairs(V.offers(index)) do
      if v.code == want then new = v end
    end
  end
  if not new then return out:push({ tooNew and "newapp" or "none" }) end
  out:push({ "loading", tostring(new.version or new.code) })
  local bytes = get(V.resolve(address, new.url))
  if V.hash(bytes) ~= new.sha256:lower() then error("checksum", 0) end
  V.store(new.code, bytes, new.sha256:lower(), tostring(new.version or new.code))
  out:push({ "stored", new.code })
end)
if not ok then out:push({ "error", tostring(why) }) end
