-- The versions of the game on this device: app/<code>.zip in the save folder, each with app/<code>.ok, which holds the
-- checksum and is written last, so a version without it is not complete. app/state.lua keeps which of them work.
-- app/<code>.name is what the version is called.
-- WRAPPER goes up when the game needs something new of this app (NEEDS in tools/release.py). The PS Vita has a number of
-- its own there: versions from before it was known do not run on it, and have none.
local VITA = love._os == "Vita"
local Channel = require("loader.channel")
-- CHANNELS: `address` in the state is kept as it was typed, and may be a folder on the device (src/update.lua asks)
-- LOVE goes up when the app gets another version of LÖVE: src/cpp.lua says what depends on it
local V = { WRAPPER = 1, CHANNELS = true, LOVE = 1 }
local NEEDS = VITA and "vita" or "wrapper"
local DIR, STATE = "app/", "app/state.lua"
local fs = love.filesystem

function V.hash(bytes)
  local twelve = love.getVersion() >= 12
  local sum = twelve and love.data.hash("string", "sha256", bytes) or love.data.hash("sha256", bytes)
  return (love.data.encode("string", "hex", sum))
end

-- state = { address, trying = code, tries, bad = { [code] = true }, pinned = code, bundled = code }
-- pinned: the version the player chose, which stays until another one is chosen; bundled: the last one that came with the app
function V.load()
  local ok, s = pcall(function() return fs.load(STATE)() end)
  if not ok or type(s) ~= "table" then s = {} end
  s.bad = type(s.bad) == "table" and s.bad or {}
  return s
end

function V.save(s)
  local bad = {}
  for code in pairs(s.bad) do
    bad[#bad + 1] = ("[%d] = true"):format(code)
  end
  fs.createDirectory("app")
  fs.write(
    STATE,
    ("return { address = %s, trying = %s, tries = %d, bad = { %s }, pinned = %s, bundled = %s }\n"):format(
      s.address and ("%q"):format(s.address) or "nil",
      tostring(s.trying),
      s.tries or 0,
      table.concat(bad, ", "),
      tostring(s.pinned),
      tostring(s.bundled)
    )
  )
end

function V.zip(code) return DIR .. code .. ".zip" end

function V.store(code, bytes, sum, name)
  fs.createDirectory("app")
  if name then fs.write(DIR .. code .. ".name", name) end
  assert(fs.write(V.zip(code), bytes))
  assert(fs.write(DIR .. code .. ".ok", sum))
end

-- The version that came with the app. b = loader.bundled: { code, name, sum }; read() -> its zip. It is unpacked once. On the
-- Vita somebody has installed this app just now if it brings another one than the last: then this one is to run, also when it is
-- older, had failed before or another one was chosen. Elsewhere two copies of the app may lie side by side.
function V.bundle(state, b, read)
  if (state.bundled or 0) >= b.code and not (VITA and state.bundled ~= b.code) then return end
  V.store(b.code, assert(read()), b.sum, b.name)
  state.bundled = b.code
  if VITA then
    state.pinned, state.bad[b.code] = nil, nil
    state.trying, state.tries = nil, 0
    for _, code in ipairs(V.installed()) do
      if code > b.code then V.remove(code) end
    end
  end
  V.save(state)
end

-- false when this device has no network and the channel needs one. Only the Vita can tell.
function V.reachable(channel)
  if not VITA or Channel.isLocal(channel) then return true end
  local ok, https = pcall(require, "https")
  return not (ok and https.connected) or https.connected()
end

-- Complete ones, the newest first
function V.installed()
  local out = {}
  for _, name in ipairs(fs.getInfo("app") and fs.getDirectoryItems("app") or {}) do
    local code = tonumber(name:match("^(%d+)%.ok$"))
    if code and fs.getInfo(V.zip(code)) then out[#out + 1] = code end
  end
  table.sort(out, function(a, b) return a > b end)
  return out
end

-- The bytes of an intact one stay in V.bytes until V.source takes them: a second reading would cost a Vita half a second.
function V.intact(code)
  local bytes = fs.read(V.zip(code)) or ""
  local fine = V.hash(bytes) == fs.read(DIR .. code .. ".ok")
  V.bytes = fine and { code = code, bytes = bytes } or nil
  return fine
end

-- What to mount for a version, and whether it goes behind the save folder, as in a normal start of LÖVE. On the Vita the
-- zip stays in memory and goes in front: each of the 150 files the game reads at its start would be looked for in the
-- save folder first and then open the zip anew, and the memory card takes 10 to 20 ms for that.
function V.source(code)
  local had = V.bytes
  V.bytes = nil
  if not VITA then return V.zip(code), true end
  local bytes = had and had.code == code and had.bytes or fs.read(V.zip(code))
  return fs.newFileData(bytes, code .. ".zip"), false
end

-- Why there was no answer, in words of the player. text: what the module https says; W: the words of the loader
function V.why(text, W)
  local t = text:lower()
  local function has(...)
    for _, part in ipairs({ ... }) do
      if t:find(part, 1, true) then return true end
    end
  end
  if t == "" then return nil end
  if has("resolve") then return W.noname end
  if has("expired", "not yet valid") then return W.clock:format(os.date("%Y-%m-%d %H:%M")) end
  if has("certificate", "ssl", "tls") then return W.unsafe:format(text) end
  if has("timed out", "timeout", "too slow") then return W.slow end
  if has("connect") then return W.refused end
  return text
end

-- The code counts the minutes since the start of 2026 (tools/release.py), so there is a name also without the file.
function V.name(code)
  local name = fs.getInfo(DIR .. code .. ".name") and fs.read(DIR .. code .. ".name")
  return name or os.date("!%Y.%m.%d-%H%M UTC", 1767225600 + code * 60)
end

function V.remove(code)
  fs.remove(DIR .. code .. ".name")
  fs.remove(DIR .. code .. ".ok")
  fs.remove(V.zip(code))
end

-- The version to start, or nil. One that was tried twice and never got to run is left out as long as there is another.
function V.choose(state)
  if state.trying and (state.tries or 0) >= 2 then V.failed(state, state.trying) end
  local all = V.installed()
  if state.pinned then table.insert(all, 1, state.pinned) end
  for _, code in ipairs(all) do
    if not state.bad[code] and fs.getInfo(V.zip(code)) then
      if V.intact(code) then return code end
      V.remove(code)
    end
  end
end

function V.starting(state, code)
  state.tries = state.trying == code and (state.tries or 0) + 1 or 1
  state.trying = code
  V.save(state)
end

-- It runs: it and the one before it stay, for the way back.
function V.works(state, code)
  state.trying, state.tries = nil, 0
  state.address = V.load().address -- the launcher of the game may have changed it
  local kept = 0
  for _, c in ipairs(V.installed()) do
    if c == state.pinned then
      kept = kept + (c <= code and 1 or 0)
    elseif c <= code and not state.bad[c] then
      kept = kept + 1
      if kept > 2 then V.remove(c) end
    elseif state.bad[c] then
      V.remove(c)
    end
  end
  V.save(state)
end

-- Returns whether there is another one to go back to.
function V.failed(state, code)
  local other = false
  for _, c in ipairs(V.installed()) do
    other = other or c ~= code and not state.bad[c]
  end
  if other then
    state.bad[code] = true
    if state.pinned == code then state.pinned = nil end
  end
  state.trying, state.tries = nil, 0
  V.save(state)
  return other
end

-- Index of a server -----------------------------------------------------------

-- The update channel as the player knows it: what was typed, what came with this app (tools/android/wrapper.py --server),
-- or the releases on GitHub. V.address makes the place of the index of it.
V.address = Channel.index
function V.channel(state)
  local ok, given = pcall(require, "loader.address")
  return state.address or ok and type(given) == "string" and V.address(given) and given or Channel.DEFAULT
end

-- url without name and password, and the header that carries them
function V.login(url)
  local scheme, who, rest = url:match("^(https?://)([^/@]+)@(.*)$")
  if not who then return url, {} end
  who = who:gsub("%%(%x%x)", function(h) return string.char(tonumber(h, 16)) end)
  return scheme .. rest, { Authorization = "Basic " .. love.data.encode("string", "base64", who) }
end

local function origin(url) return url:match("^https?://[^/]+") end
-- Address of a file named in the index. The login goes along only to the same server.
function V.resolve(index, url)
  if not url:match("^https?://") then
    if Channel.isLocal(index) then return index:match("^(.*[\\/])") .. url end
    return (url:sub(1, 1) == "/" and origin(index) or index:match("^(.*)/") .. "/") .. url
  end
  local plain = V.login(index)
  if origin(plain) == origin(url) then
    return (index:match("^https?://[^/@]+@") or index:match("^https?://")) .. url:match("^https?://(.*)$")
  end
  return url
end

-- What the index has for this app, the newest first, and the highest code of those that need a newer app.
local function usable(index)
  local out, tooNew = {}, 0
  for _, v in ipairs(type(index) == "table" and type(index.versions) == "table" and index.versions or {}) do
    if
      type(v) == "table"
      and type(v.code) == "number"
      and v.code % 1 == 0
      and type(v.url) == "string"
      and type(v.sha256) == "string"
      and type(v[NEEDS] or not VITA and 1) == "number"
    then
      if (v[NEEDS] or 1) > V.WRAPPER then
        tooNew = math.max(tooNew, v.code)
      else
        out[#out + 1] = v
      end
    end
  end
  table.sort(out, function(a, b) return a.code > b.code end)
  return out, tooNew
end
function V.offers(index) return (usable(index)) end

-- The newest of the index that this app can run and that is newer than `have`. The second answer: a newer one needs a
-- newer app.
function V.newer(index, have, bad)
  local all, tooNew = usable(index)
  for _, v in ipairs(all) do
    if v.code > have and not bad[v.code] then return v, tooNew > have end
  end
  return nil, tooNew > have
end

-- For the list the player chooses from, the newest first: { code, name, notes, size, here = is on the device }
function V.list(offers)
  local out, known = {}, {}
  for _, v in ipairs(offers or {}) do
    known[v.code] = { code = v.code, name = v.name, notes = v.notes, size = v.size }
    out[#out + 1] = known[v.code]
  end
  for _, code in ipairs(V.installed()) do
    if not known[code] then
      known[code] = { code = code, name = V.name(code) }
      out[#out + 1] = known[code]
    end
    known[code].here = true
  end
  table.sort(out, function(a, b) return a.code > b.code end)
  return out
end

return V
