-- The update channel as the launcher shows and changes it. The versions themselves are fetched by the app around the
-- game (tools/android/loader) at its next start; it keeps the channel in app/state.lua of the save folder.
local Channel = require("src.channel")
local U = {}

-- The module of that app that knows its state. A checkout runs without the app, but holds its code: what is set there
-- counts for the app on the same device, since both have one save folder.
local versions
local function app()
  if versions ~= nil then return versions end
  versions = package.loaded["loader.versions"] or false
  if not versions and love._os ~= "Web" then
    package.preload["loader.channel"] = function() return Channel end
    local ok, found = pcall(require, "tools.android.loader.loader.versions")
    versions = ok and found or false
  end
  return versions
end

function U.available() return app() and true or false end

-- Does this very game come from the channel?
function U.running() return package.loaded["loader.versions"] ~= nil end

function U.get()
  local V = app()
  local state = V.load()
  if V.channel then return V.channel(state) end
  -- an app from before the channels: an address, or the one it was made with
  local ok, given = pcall(require, "loader.address")
  return state.address or ok and type(given) == "string" and given or ""
end

-- Returns true, or nil and the id of the text that says why not.
function U.set(text)
  local V, index = app(), Channel.index(text)
  if not index then return nil, "channel.wrong" end
  local state = V.load()
  if V.CHANNELS then
    state.address = Channel.trim(text)
  elseif Channel.isLocal(index) then
    return nil, "channel.oldapp"
  else
    state.address = index -- such an app asks for just this address
  end
  V.save(state)
  if V.load().address ~= state.address then return nil, "channel.notkept" end
  return true
end

return U
