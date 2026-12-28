-- The games the player has imported. Each has a folder library/<id>/ in the save folder with one folder per part
-- (src/store.lua) and manifest.lua: { parts = { [name] = version }, source = path of the ROM }. A part counts only when
-- its version stands there, and that is written last, so an import that was cut short does no harm.
local Log = require("src.log")
local T = require("src.lang").text
local Games = require("src.games")
local Archive = require("src.archive")
local Disk = require("src.diskcache")
local Web = require("src.web")
local Num = require("src.num")
local L = { store = require("src.store") }
local DIR = "library/"

local function fs() return love.filesystem end
local function folder(id, part) return DIR .. id .. (part and "/" .. part or "") end

function L.manifest(id)
  local file = folder(id) .. "/manifest.lua"
  if not fs().getInfo(file) then return { parts = {} } end
  local ok, data = pcall(function()
    local chunk = fs().load(file)
    if setfenv then setfenv(chunk, {}) end
    return chunk()
  end)
  if not ok or type(data) ~= "table" or type(data.parts) ~= "table" then return { parts = {} } end
  return data
end

local function writeManifest(id, m)
  local names, out = {}, { "return {\n  parts = {" }
  for name in pairs(m.parts) do
    names[#names + 1] = name
  end
  table.sort(names)
  for _, name in ipairs(names) do
    out[#out + 1] = (" [%q] = %d,"):format(name, m.parts[name])
  end
  out[#out + 1] = " },\n"
  if m.source then out[#out + 1] = ("  source = %q,\n"):format(m.source) end
  out[#out + 1] = "}\n"
  return assert(fs().write(folder(id) .. "/manifest.lua", table.concat(out)))
end

-- "ready", "update" (this version of the engine needs more from the ROM) or "none", and the parts that are missing
function L.state(game)
  local have, stale, any = L.manifest(game.id).parts, {}, false
  for _, p in ipairs(L.store.parts(game)) do
    if have[p.name] ~= p.version then stale[#stale + 1] = p end
  end
  for _ in pairs(have) do
    any = true
  end
  return #stale == 0 and "ready" or any and "update" or "none", stale
end

-- files: a list that gets each file that is opened
local function opener(game, files)
  return function(part, path)
    local open = fs().openFile or fs().newFile -- the name in LÖVE 12 and in 11
    local f = open(folder(game.id, part) .. "/" .. path, "r")
    if files then files[#files + 1] = f end
    return f
  end
end

-- Reading a game goes through a lot of different code once. In the emulator of the Vita LuaJIT spends two thirds of that time on compiling it,
-- so there it is off meanwhile.
local function open(...)
  local vita = love and love._os == "Vita" and jit and jit.status()
  if not vita then return L.store.open(...) end
  require("src.rom.maps") -- it looks whether the compiler is on
  jit.off()
  local ok, content = pcall(L.store.open, ...)
  jit.on()
  if not ok then error(content, 0) end
  return content
end
-- Writes beside the copy where its tables are, when that had to be searched again
local function keeper(game)
  return function(part, path, bytes) fs().write(folder(game.id, part) .. "/" .. path, bytes) end
end
-- files: see opener(). src/opening.lua reads the game in pieces then, and sees to the compiler itself
function L.open(game, files)
  if not files then return open(game, opener(game), false, keeper(game)) end
  require("src.rom.maps")
  return L.store.open(game, opener(game, files), false, keeper(game))
end
function L.guest(game) return open(game, opener(game), true, keeper(game)) end

local function clear(path)
  for _, name in ipairs(fs().getDirectoryItems(path)) do
    local p = path .. "/" .. name
    local info = fs().getInfo(p)
    if info and info.type == "directory" then clear(p) end
    fs().remove(p)
  end
end

-- An import in small steps. Returns nil and a message for a ROM that is not supported, else a job: call
-- job:step(seconds) until it returns true, then job.error is nil or says what went wrong. job.game, job.label,
-- job.progress (0 to 1) are for showing. rom: its bytes, or a reader of L.romFile(), which is closed at the end.
-- all: decode everything again, not only what is missing. source: where the ROM lies, to find it again after an update.
function L.import(rom, source, all)
  local ok, game = pcall(Games.find, rom)
  if not ok then return nil, game end
  local job = { game = game, label = T("launch.readingrom"), progress = 0 }
  local co = coroutine.create(function()
    Disk.clear(game.id) -- it may be another ROM of the same game
    local _, stale = L.state(game)
    local parts, manifest = all and L.store.parts(game) or stale, L.manifest(game.id)
    coroutine.yield()
    local content = Games.read(rom, game)
    for i, p in ipairs(parts) do
      job.label = p.label
      local dir = folder(game.id, p.name)
      manifest.parts[p.name] = nil
      assert(fs().createDirectory(dir))
      writeManifest(game.id, manifest)
      clear(dir)
      local function step(done)
        job.progress = (i - 1 + Num.clamp(done or 0, 0, 1)) / #parts
        coroutine.yield()
      end
      step(0)
      p.write(content, function(path, bytes, more)
        local sub = path:match("^(.*)/[^/]*$")
        if sub then assert(fs().createDirectory(dir .. "/" .. sub)) end
        local fine, why = (more and fs().append or fs().write)(dir .. "/" .. path, bytes)
        if not fine then error("could not write " .. path .. ": " .. tostring(why), 0) end
      end, step, rom)
      manifest.parts[p.name], manifest.source = p.version, source or manifest.source
      writeManifest(game.id, manifest)
    end
    local wanted = {} -- parts an older version wrote and nobody reads any more
    for _, p in ipairs(L.store.parts(game)) do
      wanted[p.name] = true
    end
    for name in pairs(L.manifest(game.id).parts) do
      if not wanted[name] then
        manifest.parts[name] = nil
        clear(folder(game.id, name))
        fs().remove(folder(game.id, name))
      end
    end
    writeManifest(game.id, manifest)
    job.progress = 1
  end)
  local function over()
    if type(rom) == "table" and rom.close then rom.close() end
    return true
  end
  function job.step(_, budget)
    local start = love.timer.getTime()
    repeat
      local fine, why = coroutine.resume(co)
      if not fine then
        job.error = tostring(why)
        Log.warn("import", "%s: %s", game.id, debug.traceback(co, job.error))
        return over()
      end
      if coroutine.status(co) == "dead" then
        Log.info("import", "%s is ready", game.id)
        return over()
      end
    until love.timer.getTime() - start >= (budget or 0)
    return false
  end
  return job
end

-- The ROMs in a file: { read, ... }; each read() gives the bytes of one, which may still be another game. A packed file
-- is opened with step as in src/archive.lua. Raises an error when it can't be read.
function L.roms(bytes, step)
  if not Archive.kind(bytes) then return { function() return bytes end } end
  local named, big = {}, {}
  for _, f in ipairs(Archive.files(bytes, step)) do
    if f.size > 2 ^ 29 then
      -- no card is larger; unpacking it could take all memory there is
      Log.warn("import", "%s in the archive is too large: %.0f", f.name, f.size)
    elseif f.name:lower():match("%.nds$") then
      named[#named + 1] = f.read
    elseif f.size >= 2 ^ 20 then
      big[#big + 1] = f.read
    end
  end
  return #named > 0 and named or big
end

-- The first supported ROM in the bytes of a file, packed or not. Raises an error that says why there is none.
function L.romIn(bytes)
  local why
  for _, read in ipairs(L.roms(bytes)) do
    local fine, rom = pcall(read)
    if fine and L.isRom(rom) then return rom end
    if not fine then why = why or rom end
    if fine and not Archive.kind(bytes) then return rom end -- Games.load says what it is
  end
  error(why or T("archive.none"), 0)
end

-- Packed ROMs in the save folder that were not looked into yet, rom.zip and the like: { { name, done = function }, ...
-- }; done() keeps in mind that this one was, since unpacking takes a while.
function L.loose()
  local out, file = {}, DIR .. "searched.txt"
  local seen = fs().getInfo(file) and fs().read(file) or ""
  for _, name in ipairs({ "rom.zip", "rom.7z", "rom.gz", "rom.tar.gz" }) do
    local info = fs().getInfo(name)
    local mark = info and ("%s %s %s\n"):format(name, tostring(info.size), tostring(info.modtime))
    if mark and not seen:find(mark, 1, true) then
      out[#out + 1] = {
        name = name,
        done = function()
          seen = seen .. mark
          fs().createDirectory(DIR:sub(1, -2))
          fs().write(file, seen)
        end,
      }
    end
  end
  return out
end

-- The content straight from a ROM anywhere on the device, without the library. Raises an error when that does not work.
function L.openRom(path)
  local f = io.open(path, "rb")
  local head = f and f:read(512)
  if f and not Archive.kind(head or "") then
    local rom
    local ok, content = pcall(function()
      rom = require("src.rom.romfile").file(f)
      return Games.load(rom)
    end)
    if ok then return content end
    f:close()
    error(content, 0)
  end
  if f then f:close() end
  local bytes = assert(L.readFile(path))
  return Games.load(L.romIn(bytes))
end

-- Where the copy is packed anyway, or made piece by piece: a supported ROM that is not in a packed file, as a reader that takes it piece by
-- piece, since a browser on a phone has no room for all of it several times. Else nil.
function L.romFile(path)
  if not (L.store.packed or L.store.pieces) then return nil end
  local f = io.open(path, "rb")
  if not f then return nil end
  local head = f:read(512) or ""
  if Archive.kind(head) or not L.isRom(head) then
    f:close()
    return nil
  end
  local ok, rom = pcall(require("src.rom.romfile").file, f)
  if not ok then
    f:close()
    return nil
  end
  rom.close = function()
    f:close()
    Web.done(path)
  end
  return rom
end

-- Bytes of a file anywhere on the device, or nil and why not.
function L.readFile(path)
  local f, why = io.open(path, "rb")
  if f then
    local s = f:read("*a")
    f:close()
    Web.done(path)
    return s
  end
  if fs().openNativeFile then -- LÖVE 12; also knows the paths that the file dialog of Android gives
    local ok, file = pcall(fs().openNativeFile, path, "r")
    if ok and file then
      local s = file:read()
      file:close()
      return s
    end
  end
  return nil, why
end

-- Writes a file anywhere on the device. Returns true, or nil and why not.
function L.writeFile(path, bytes)
  local f, why = io.open(path, "wb")
  if f then
    local ok = f:write(bytes)
    f:close()
    return ok and true or nil, T("launch.write")
  end
  if fs().openNativeFile then
    local ok, file = pcall(fs().openNativeFile, path, "w")
    if ok and file then
      ok = file:write(bytes)
      file:close()
      return ok and true or nil, T("launch.write")
    end
  end
  return nil, why
end

-- The ROM of a game: the copy in the library, so that an update of the engine need not ask for it; else where it lay at
-- the last import, or as rom.nds in the save folder. nil when there is none. outside: not the copy, the player wants to
-- read the file anew. When it lay in a packed file: nil, where that is and its bytes, as unpacking takes a while and is
-- up to the caller.
function L.findRom(game, outside)
  local m = L.manifest(game.id)
  local own
  if not outside and m.parts.rom then
    if L.store.packed then
      local fine, bytes = pcall(L.store.bytes, opener(game))
      own = fine and bytes or nil
    else
      own = fs().read(folder(game.id, "rom") .. "/game.nds")
    end
  end
  if own and L.isRom(own, game) then return own end
  local source = m.source
  local s = source and L.readFile(source)
  if s and L.isRom(s, game) then return s, source end
  if s and Archive.kind(s) then return nil, source, s end
  local info = fs().getInfo("rom.nds")
  if info and L.isRom(fs().read("rom.nds", 16), game) then return fs().read("rom.nds") end
end

function L.isRom(bytes, game)
  local ok, found = pcall(Games.find, bytes or "")
  return ok and (not game or found.id == game.id)
end

return L
