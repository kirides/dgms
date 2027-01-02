-- What the player prefers on this device, apart from the controls (src/core/input.lua keeps those). Not part of a save.
local Log = require("src.log")
local Lang = require("src.lang")
local Fixes = require("src.fixes")
local Mods = require("src.mods")
local S = {
  textSpeed = 2,
  fullscreen = false,
  music = 0.6,
  effects = 0.6,
  pictures = true,
  battle = "modern",
  smallEnemies = true,
  bossArt = true, -- the only enemy of a story battle keeps its battle sprite all the same
  reflections = true,
  models = "high", -- figures of resource packs in battle: "off", "sprites", or how fine the 3D models are (src/model.lua)
  lands = "high", -- places in 3D, where a resource pack has them: "off", or how fine (src/land.lua)
  msaa = 4, -- smooth edges of all that is drawn in 3D: 0, 2 or 4 samples for each px
  landsOn = "high", -- what it was before it was switched off, see S.flat
  walkers = true, -- Digimon and people in those places as 3D models, where a resource pack has them
  outline = "high", -- a dark line around all 3D models, in battle and in those places: "off", "low": only that, "high": also
  -- at arms before the body, and with shadows as in anime (src/model.lua)
  glass = "refractions", -- of those places: "simple": opaque, "translucent" or "refractions", see src/ui/glass.lua
  pfx = "high", -- what shines in those places: "off": it only has its colour, "low", "medium" or "high", see src/ui/glow.lua
  landView = "free", -- they are seen in perspective and the player can turn the camera, "deep": he can't, or "straight" as
  -- in the original
  landScale = 1, -- px of the picture in 3D for each px of the screen: fewer are faster. All else stays sharp
  partyCards = false,
  farm = false,
  farmEvents = true,
  font = "modern",
  theme = "classic",
  language = "en",
  names = "language",
  uiScale = 1,
  minimap = "on", -- or "off", or "swipe": none, but a finger moves the view, as in the originals
  mapScale = 1,
  farmScale = 1,
  fps = 0,
  fastPictures = false, -- only 30 pictures per second while fast forward is on, see src/power.lua
  diskCache = not require("src.web").on, -- see src/diskcache.lua
  direct = false, -- large boxes of the menus are drawn anew in each frame, see P.box in src/ui/paint.lua
  compress = false, -- menu backgrounds as BC1, see P.ground in src/ui/paint.lua
  compiler = false, -- LuaJIT while a game is played, only asked on the Vita and Android, see src/compiler.lua
  sleep = true, -- the Vita may go dark and fall asleep while nobody plays, see src/power.lua
  saving = false, -- the Vita: 30 pictures per second and lower clocks, see src/power.lua; phones: src/cores.lua
  grouped = false, -- fewer draw calls for more work in Lua, see src/core/batch.lua
  transparent = true, -- false: panels of the UI are opaque, and what is under them is not drawn
  perf = "off", -- numbers about speed and memory over the picture, see src/perf.lua
  places = 32, -- MB of graphics memory for the places left behind, see src/places.lua
}
if love ~= nil and love._os == "Android" then
  S.fullscreen, S.fps, S.models, S.lands, S.outline, S.msaa = true, 60, "low", "low", "low", 0
  S.glass, S.pfx = "translucent", "low" -- the weak ones have "simple" and "off" all the same
elseif love ~= nil and love._os == "Vita" then
  S.outline, S.glass, S.pfx = "low", "simple", "off"
  S.fullscreen, S.reflections, S.models, S.lands, S.msaa = true, false, "low", "low", 0 -- what we add to the picture costs memory, and there is little
end
local FILE = "settings.lua"
S.cppText, S.cppSprites, S.cppBoxes = true, true, true -- drawing in C++, see src/core/cdraw.lua
if love ~= nil and love._os == "Vita" then
  S.places, S.direct = 8, true
elseif require("src.web").on or love ~= nil and (love._os == "Android" or love._os == "iOS") then
  S.places = 16
end
if require("src.web").on then
  S.models, S.lands, S.outline, S.glass, S.pfx, S.msaa = "low", "low", "low", "simple", "off", 0
end
if love ~= nil and (love._os == "Vita" or love._os == "Android" or love._os == "iOS") then S.compress = true end

local VOLUMES = { { 0, "choice.off" }, { 0.3, "choice.quiet" }, { 0.6, "choice.normal" }, { 1, "choice.loud" } }

local SWITCH = { { false, "choice.off" }, { true, "choice.on" } }

local SIZES = {}
for i, p in ipairs({ 50, 75, 100, 125, 150, 175, 200 }) do
  SIZES[i] = { p / 100, name = p .. "%" }
end

local MEMORY = { { 0, "choice.off" } }
for i, n in ipairs({ 8, 16, 32, 64, 128, 256 }) do
  MEMORY[i + 1] = { n, name = n .. " MB" }
end

-- key, label, choices { value, label }; the labels are ids of lang/, only a language and a size have their name there
S.list = {
  { key = "language", label = "setting.language" },
  {
    key = "names",
    label = "setting.names",
    choices = { { "language", "choice.names.language" }, { "official", "choice.names.official" } },
  },
  { key = "theme", label = "setting.theme", choices = require("src.ui.theme").list },
  {
    key = "textSpeed",
    label = "setting.textSpeed",
    choices = { { 1, "choice.slow" }, { 2, "choice.normal" }, { 4, "choice.fast" }, { 1000, "choice.atonce" } },
  },
  { key = "transparent", label = "setting.transparent", choices = SWITCH },
  { key = "font", label = "setting.font", choices = { { "modern", "choice.sharp" }, { "classic", "choice.pixels" } } },
  { key = "music", label = "setting.music", choices = VOLUMES },
  { key = "effects", label = "setting.effects", choices = VOLUMES },
  { key = "pictures", label = "setting.pictures", choices = SWITCH },
  {
    key = "battle",
    label = "setting.battle",
    choices = { { "modern", "choice.modern" }, { "classic", "choice.classic" }, { "horizontal", "choice.wide" } },
  },
  {
    key = "smallEnemies", -- true and false as in older versions, whose settings are still read
    label = "setting.smallEnemies",
    choices = { { false, "choice.enemies.battle" }, { true, "choice.enemies.overworld" } },
  },
  { key = "bossArt", label = "setting.bossArt", choices = SWITCH },
  { key = "reflections", label = "setting.reflections", choices = SWITCH },
  {
    key = "models",
    label = "setting.models",
    choices = {
      { "off", "choice.figures.off" },
      { "sprites", "choice.figures.sprites" },
      { "low", "choice.figures.low" },
      { "medium", "choice.figures.medium" },
      { "high", "choice.figures.high" },
    },
  },
  {
    key = "lands",
    label = "setting.lands",
    choices = {
      { "off", "choice.off" },
      { "plain", "choice.lands.plain" },
      { "low", "choice.figures.low" },
      { "medium", "choice.figures.medium" },
      { "high", "choice.figures.high" },
    },
  },
  { key = "msaa", label = "setting.msaa", choices = { { 0, "choice.off" }, { 2, "choice.msaa.2" }, { 4, "choice.msaa.4" } } },
  { key = "walkers", label = "setting.walkers", choices = SWITCH },
  {
    key = "outline",
    label = "setting.outline",
    choices = { { "off", "choice.off" }, { "low", "choice.outline.low" }, { "high", "choice.outline.high" } },
  },
  {
    key = "glass",
    label = "setting.glass",
    choices = {
      { "simple", "choice.glass.simple" },
      { "translucent", "choice.glass.translucent" },
      { "refractions", "choice.glass.refractions" },
    },
  },
  {
    key = "pfx",
    label = "setting.pfx",
    choices = {
      { "off", "choice.off" },
      { "low", "choice.pfx.low" },
      { "medium", "choice.pfx.medium" },
      { "high", "choice.pfx.high" },
    },
  },
  {
    key = "landView",
    label = "setting.landView",
    choices = {
      { "straight", "choice.land.straight" },
      { "deep", "choice.land.deep" },
      { "free", "choice.land.free" },
      { "behind", "choice.land.behind" },
    },
  },
  { key = "landScale", label = "setting.landScale", choices = { SIZES[1], SIZES[2], SIZES[3] } },
  { key = "farm", label = "setting.farm", choices = SWITCH },
  { key = "farmEvents", label = "setting.farmEvents", choices = SWITCH },
  { key = "partyCards", label = "setting.partyCards", choices = SWITCH },
  { key = "uiScale", label = "setting.uiScale", choices = SIZES },
  {
    key = "minimap",
    label = "setting.minimap",
    choices = { { "off", "choice.off" }, { "on", "choice.on" }, { "swipe", "choice.swipe" } },
  },
  { key = "mapScale", label = "setting.mapScale", choices = SIZES },
  { key = "farmScale", label = "setting.farmScale", choices = SIZES },
  { key = "fullscreen", label = "setting.fullscreen", choices = SWITCH },
  { key = "places", label = "setting.places", choices = MEMORY },
}
-- A Vita has only its whole screen: anything else would cut the picture off. What an older version saved is not read then.
if love ~= nil and love._os == "Vita" then
  for i = #S.list, 1, -1 do
    if S.list[i].key == "fullscreen" then table.remove(S.list, i) end
  end
end
-- A browser sets the pace itself, and its files lie in memory anyway.
if not require("src.web").on then
  local rates = { { 0, "choice.display" } }
  for i, n in ipairs({ 20, 30, 60, 90, 120 }) do
    rates[i + 1] = { n, name = tostring(n) }
  end
  S.list[#S.list + 1] = { key = "fps", label = "setting.fps", choices = rates }
  S.list[#S.list + 1] = { key = "fastPictures", label = "setting.fastPictures", choices = SWITCH }
  S.list[#S.list + 1] = { key = "diskCache", label = "setting.diskCache", choices = SWITCH }
  S.list[#S.list + 1] = { key = "compress", label = "setting.compress", choices = SWITCH }
  S.list[#S.list + 1] = { key = "direct", label = "setting.direct", choices = SWITCH }
end
if love ~= nil and love._os == "Vita" then
  S.list[#S.list + 1] = { key = "saving", label = "setting.saving", choices = SWITCH }
  S.list[#S.list + 1] = { key = "sleep", label = "setting.sleep", choices = SWITCH }
elseif require("src.cores").mixed() then
  S.list[#S.list + 1] = { key = "saving", label = "setting.saving.cores", choices = SWITCH }
end
-- Switches for speed: `restart`, the page "Speed" of the menu has them and they count from the next start on, so that
-- whatever they choose stays the same while the game runs. S.started has the values that count now.
local function speed(key)
  S.list[#S.list + 1] = { key = key, label = "setting." .. key, choices = SWITCH, restart = true }
end
if require("src.core.cdraw").there then
  speed("cppText")
  speed("cppSprites")
  speed("cppBoxes")
end
if love ~= nil and (love._os == "Vita" or love._os == "Android") then speed("compiler") end
speed("grouped")
S.list[#S.list + 1] = {
  key = "perf",
  label = "setting.perf",
  choices = { { "off", "choice.off" }, { "fps", "choice.perf.fps" }, { "all", "choice.perf.all" } },
}

S.landsOn = S.lands
-- Places in 3D off, and on again as they were
function S.flat() S.set("lands", S.lands == "off" and S.landsOn or "off") end

S.started = {}
local function start()
  for _, item in ipairs(S.list) do
    if item.restart then S.started[item.key] = S[item.key] end
  end
end
start()

-- Whether a switch waits for the next start; without an item: whether any does
function S.waits(item)
  if item then return item.restart == true and S[item.key] ~= S.started[item.key] end
  for _, i in ipairs(S.list) do
    if S.waits(i) then return true end
  end
  return false
end

-- Looks which languages there are; again when the launcher has taken one over from a ROM
function S.languages() S.list[1].choices = Lang.list() end
S.languages()

local function apply()
  local official = S.names == "official"
  if Lang.code ~= S.language or Lang.official ~= official then
    if Lang.code ~= S.language then Lang.use(S.language) end
    if Lang.official ~= official then Lang.names(official) end
    local App = require("src.app")
    -- Digimon without a nickname are called after their species
    if App.state then require("src.state").names(App.state, App.content) end
  end
  require("src.places").trim()
  require("src.compiler").apply()
  require("src.core.stills").clear() -- what they show may look different now
  if love.window.getFullscreen() ~= S.fullscreen then love.window.setFullscreen(S.fullscreen) end
end

function S.label(item)
  for _, c in ipairs(item.choices) do
    if c[1] == S[item.key] then return c.name or Lang.text(c[2]) end
  end
  return tostring(S[item.key])
end

-- The entry of S.list for a key
function S.item(key)
  for _, item in ipairs(S.list) do
    if item.key == key then return item end
  end
end

-- Go to the next choice, or with by = -1 to the one before, and keep it.
function S.cycle(item, by)
  local at = 0
  for i, c in ipairs(item.choices) do
    if c[1] == S[item.key] then at = i end
  end
  at = at == 0 and 1 or (at - 1 + (by or 1)) % #item.choices + 1
  S.set(item.key, item.choices[at][1])
end

function S.set(key, value)
  S[key] = value
  if key == "lands" and value ~= "off" then S.landsOn = value end
  apply()
  S.save()
end

function S.fix(game, id, on)
  Fixes.set(game, id, on)
  local App = require("src.app")
  if id == "names" and App.state then require("src.state").names(App.state, App.content) end
  S.save()
end

-- key: "<mod>", or "<mod>.<option>"
function S.mod(key, on)
  Mods.values[key] = on
  S.save()
end

function S.save()
  local out = { "return {\n" }
  for _, item in ipairs(S.list) do
    out[#out + 1] = ("  %s = %s,\n"):format(
      item.key,
      type(S[item.key]) == "string" and ("%q"):format(S[item.key]) or tostring(S[item.key])
    )
  end
  out[#out + 1] = ("  landsOn = %q,\n"):format(S.landsOn)
  local off = {}
  for k in pairs(Fixes.off) do
    off[#off + 1] = ("[%q] = true"):format(k)
  end
  table.sort(off)
  out[#out + 1] = "  fixesOff = { " .. table.concat(off, ", ") .. " },\n"
  local mods = {}
  for k, on in pairs(Mods.values) do
    mods[#mods + 1] = ("[%q] = %s"):format(k, type(on) == "string" and ("%q"):format(on) or tostring(on))
  end
  table.sort(mods)
  out[#out + 1] = "  mods = { " .. table.concat(mods, ", ") .. " },\n"
  local order = {}
  for i, id in ipairs(Mods.order) do
    order[i] = ("%q"):format(id)
  end
  out[#out + 1] = "  modOrder = { " .. table.concat(order, ", ") .. " },\n}\n"
  love.filesystem.write(FILE, table.concat(out))
end

-- Only known choices are taken over, so a broken file does no harm.
function S.load()
  Lang.use(S.language)
  Mods.scan()
  if not love.filesystem.getInfo(FILE) then return end
  local ok, data = pcall(function()
    local chunk = love.filesystem.load(FILE)
    if setfenv then setfenv(chunk, {}) end
    return chunk()
  end)
  if not ok or type(data) ~= "table" then return Log.warn("settings", "damaged: %s", tostring(data)) end
  if data.models == "lowest" then data.models = "low" end -- there were four levels once
  if data.msaa == nil then -- it came with the level of detail once
    data.msaa = ({ plain = 0, low = 0, medium = 2, high = 4 })[data.lands ~= "off" and data.lands or data.models]
  end
  for _, item in ipairs(S.list) do
    for _, c in ipairs(item.choices) do
      if data[item.key] == c[1] then S[item.key] = c[1] end
    end
  end
  if S.lands ~= "off" then S.landsOn = S.lands end
  for _, c in ipairs(S.item("lands").choices) do
    if S.lands == "off" and c[1] ~= "off" and data.landsOn == c[1] then S.landsOn = c[1] end
  end
  start()
  Fixes.off = {}
  for k, v in pairs(type(data.fixesOff) == "table" and data.fixesOff or {}) do
    if type(k) == "string" and v == true then Fixes.off[k] = true end
  end
  Mods.values = {}
  for k, v in pairs(type(data.mods) == "table" and data.mods or {}) do
    if type(k) == "string" and (type(v) == "boolean" or type(v) == "string") then Mods.values[k] = v end
  end
  Mods.order = {}
  for _, id in ipairs(type(data.modOrder) == "table" and data.modOrder or {}) do
    if type(id) == "string" then Mods.order[#Mods.order + 1] = id end
  end
  Mods.arrange()
  apply()
end

return S
