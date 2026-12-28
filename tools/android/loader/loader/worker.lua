-- Runs in a thread: looks at the server, and stores a newer version. Says what happens on the channel `out`:
-- { "offers", list } with all this app can run, { "loading", version }, then one of { "stored", code }, { "none", code, version } with the newest of the server,
-- { "newapp" }, { "error", why }.
-- want: the code of a version to fetch, false for none; nil means the newest, if it is newer than `have`.
local out, address, have, want, bad = ...
require("love.filesystem")
require("love.data")
local V, Json = require("loader.versions"), require("loader.json")
local Channel = require("loader.channel")

-- A file on this device, anywhere
local function read(path)
  local f = io.open(path, "rb")
  if not f and love.filesystem.openNativeFile then -- LÖVE 12; on Windows it also knows names with other letters
    local ok, native = pcall(love.filesystem.openNativeFile, path, "r")
    f = ok and native or nil
    if f then
      local bytes = f:read()
      f:close()
      return bytes
    end
  end
  if not f then error("nofile " .. path, 0) end
  local bytes = f:read("*a")
  f:close()
  return bytes or error("nofile " .. path, 0)
end

-- GitHub answers for a file of a release with the address where it lies. Not every system follows that by itself.
local function get(url, hops)
  if Channel.isLocal(url) then return read(url) end
  local plain, login = V.login(url)
  local code, body, headers = require("https").request(plain, { headers = login })
  if code == 0 or not code then error("offline: " .. tostring(body or ""), 0) end
  if code >= 301 and code <= 308 and (hops or 0) < 5 then
    for name, to in pairs(type(headers) == "table" and headers or {}) do
      if type(name) == "string" and name:lower() == "location" then
        to = V.resolve(url, to)
        if url:match("^https:") and not to:match("^https:") then break end -- not off https
        return get(to, (hops or 0) + 1)
      end
    end
  end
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
  if not new then
    local top = offers[1] or {}
    return out:push({ tooNew and "newapp" or "none", top.code, top.name })
  end
  out:push({ "loading", tostring(new.version or new.code) })
  local bytes = get(V.resolve(address, new.url))
  if V.hash(bytes) ~= new.sha256:lower() then error("checksum", 0) end
  V.store(new.code, bytes, new.sha256:lower(), tostring(new.version or new.code))
  out:push({ "stored", new.code })
end)
if not ok then out:push({ "error", tostring(why) }) end
