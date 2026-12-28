-- Runs in a thread of src/engine.lua: fetches the program that belongs to a version of the game to the file `target`.
-- Answers on the channel `out`: { "ready", id }, { "none" } or { "error", why, true when the folder of the app is
-- closed to it }. skip: ids that are not wanted.
local out, address, version, target, skip = ...
require("love.filesystem")
require("love.data")
local V, Json = require("loader.versions"), require("loader.json")
local Channel = require("src.channel")
local PIECE = 256 * 1024

local function get(url)
  if Channel.isLocal(url) then
    local f = io.open(url, "rb")
    local bytes = f and f:read("*a")
    if f then f:close() end
    return bytes or error("can't read a file of the update channel", 0)
  end
  local plain, login = V.login(url)
  local code, body = require("https").request(plain, { headers = login }) -- on the Vita it follows where it is sent
  if code ~= 200 then error("no answer: " .. (code and code > 0 and code or tostring(body)), 0) end
  return body
end

-- What the index says of the program for this version; nil when that is not the newest one, so the player has chosen to stay
local function named(index)
  local newest = V.offers(index)[1]
  if not newest or newest.version ~= version then return nil end
  local e = type(newest.engine) == "table" and newest.engine.vita
  if type(e) ~= "table" then return nil end
  for _, key in ipairs({ "id", "url", "sha256" }) do
    if type(e[key]) ~= "string" then return nil end
  end
  return e.id:match("^%x+$") and e or nil
end

-- Apps from before 2026-12-28 may not write into their folder. To know that before 7 MB are loaded:
local function open()
  local f = io.open(target .. ".try", "wb")
  if f then
    f:close()
    os.remove(target .. ".try")
  end
  return f ~= nil
end

local function same(bytes)
  local f = io.open(target, "rb")
  if not f then return false end
  local at, fine = 1, true
  while fine and at <= #bytes do
    fine = f:read(PIECE) == bytes:sub(at, at + PIECE - 1)
    at = at + PIECE
  end
  fine = fine and f:read(1) == nil
  f:close()
  return fine
end

local ok, why = pcall(function()
  local index, wrong = Json.decode(get(address))
  if not index then error("index: " .. wrong, 0) end
  local e = named(index)
  if not e or skip[e.id] then return out:push({ "none" }) end
  if not open() then return out:push({ "error", "can't write into the folder of the app", true }) end
  local bytes = get(V.resolve(address, e.url))
  if V.hash(bytes) ~= e.sha256:lower() then error("the download was damaged", 0) end
  if bytes:sub(1, 4) ~= "SCE\0" then error("this is not a program", 0) end
  local f, no = io.open(target, "wb")
  if not f then error("can't write: " .. tostring(no), 0) end
  local wrote = f:write(bytes)
  wrote = f:close() and wrote
  if not wrote or not same(bytes) then
    os.remove(target)
    error("can't write the program: is there enough room?", 0)
  end
  out:push({ "ready", e.id })
end)
if not ok then out:push({ "error", tostring(why) }) end
