-- The versions of the game on this device: app/<code>.zip in the save folder, each with app/<code>.ok, which holds the
-- checksum and is written last, so a version without it is not complete. app/state.lua keeps which of them work.
local V = { WRAPPER = 1 } -- goes up when the game needs something new of this app (NEEDS in tools/release.py)
local DIR, STATE = "app/", "app/state.lua"
local fs = love.filesystem

function V.hash(bytes) return (love.data.encode("string", "hex", love.data.hash("string", "sha256", bytes))) end

-- state = { address, trying = code, tries, bad = { [code] = true } }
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
    ("return { address = %s, trying = %s, tries = %d, bad = { %s } }\n"):format(
      s.address and ("%q"):format(s.address) or "nil",
      tostring(s.trying),
      s.tries or 0,
      table.concat(bad, ", ")
    )
  )
end

function V.zip(code) return DIR .. code .. ".zip" end

function V.store(code, bytes, sum)
  fs.createDirectory("app")
  assert(fs.write(V.zip(code), bytes))
  assert(fs.write(DIR .. code .. ".ok", sum))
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

function V.intact(code) return V.hash(fs.read(V.zip(code)) or "") == fs.read(DIR .. code .. ".ok") end

function V.remove(code)
  fs.remove(DIR .. code .. ".ok")
  fs.remove(V.zip(code))
end

-- The version to start, or nil. One that was tried twice and never got to run is left out as long as there is another.
function V.choose(state)
  if state.trying and (state.tries or 0) >= 2 then V.failed(state, state.trying) end
  for _, code in ipairs(V.installed()) do
    if not state.bad[code] then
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
  local kept = 0
  for _, c in ipairs(V.installed()) do
    if c <= code and not state.bad[c] then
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
  if other then state.bad[code] = true end
  state.trying, state.tries = nil, 0
  V.save(state)
  return other
end

-- Index of a server -----------------------------------------------------------

-- What the player types: https is meant when nothing is said, and a folder holds index.json.
function V.address(text)
  text = text:match("^%s*(.-)%s*$")
  if text == "" then return nil end
  if not text:match("^%a[%w+.-]*://") then text = "https://" .. text end
  if not text:match("^https?://[^/]+") then return nil end
  if not text:match("%.json$") then text = text:gsub("/*$", "") .. "/index.json" end
  return text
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
    return (url:sub(1, 1) == "/" and origin(index) or index:match("^(.*)/") .. "/") .. url
  end
  local plain = V.login(index)
  if origin(plain) == origin(url) then
    return (index:match("^https?://[^/@]+@") or index:match("^https?://")) .. url:match("^https?://(.*)$")
  end
  return url
end

-- The newest of the index that this app can run and that is newer than `have`. The second answer: a newer one needs a
-- newer app.
function V.newer(index, have, bad)
  local best, tooNew
  for _, v in ipairs(type(index) == "table" and type(index.versions) == "table" and index.versions or {}) do
    if
      type(v) == "table"
      and type(v.code) == "number"
      and v.code % 1 == 0
      and type(v.url) == "string"
      and type(v.sha256) == "string"
      and v.code > have
      and not bad[v.code]
    then
      if (v.wrapper or 1) > V.WRAPPER then
        tooNew = true
      elseif not best or v.code > best.code then
        best = v
      end
    end
  end
  return best, tooNew
end

return V
