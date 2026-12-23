-- What the player prefers on this device, apart from the controls (src/core/input.lua keeps those). Not part of a save.
local Lang = require("src.lang")
local Fixes = require("src.fixes")
local S = { textSpeed = 2, fullscreen = false, music = 0.6, effects = 0.6, pictures = true, battle = "modern", smallEnemies = true, reflections = true, partyCards = false, farm = false, farmEvents = true, font = "modern", theme = "classic", language = "en",
  uiScale = 1, mapScale = 1, farmScale = 1 }
local FILE = "settings.lua"

local VOLUMES = { { 0, "choice.off" }, { 0.3, "choice.quiet" }, { 0.6, "choice.normal" }, { 1, "choice.loud" } }

local SIZES = {}
for i, p in ipairs({ 50, 75, 100, 125, 150, 175, 200 }) do SIZES[i] = { p / 100, name = p .. "%" } end

-- key, label, choices { value, label }; the labels are ids of lang/, only a language and a size have their name there
S.list = {
  { key = "language", label = "setting.language", choices = Lang.list() },
  { key = "theme", label = "setting.theme", choices = require("src.ui.theme").list },
  { key = "textSpeed", label = "setting.textSpeed", choices = { { 1, "choice.slow" }, { 2, "choice.normal" }, { 4, "choice.fast" }, { 1000, "choice.atonce" } } },
  { key = "font", label = "setting.font", choices = { { "modern", "choice.sharp" }, { "classic", "choice.pixels" } } },
  { key = "music", label = "setting.music", choices = VOLUMES },
  { key = "effects", label = "setting.effects", choices = VOLUMES },
  { key = "pictures", label = "setting.pictures", choices = { { true, "choice.on" }, { false, "choice.off" } } },
  { key = "battle", label = "setting.battle", choices = { { "modern", "choice.modern" }, { "classic", "choice.classic" }, { "horizontal", "choice.wide" } } },
  { key = "smallEnemies", label = "setting.smallEnemies", choices = { { true, "choice.on" }, { false, "choice.off" } } },
  { key = "reflections", label = "setting.reflections", choices = { { true, "choice.on" }, { false, "choice.off" } } },
  { key = "farm", label = "setting.farm", choices = { { false, "choice.off" }, { true, "choice.on" } } },
  { key = "farmEvents", label = "setting.farmEvents", choices = { { true, "choice.on" }, { false, "choice.off" } } },
  { key = "partyCards", label = "setting.partyCards", choices = { { false, "choice.off" }, { true, "choice.on" } } },
  { key = "uiScale", label = "setting.uiScale", choices = SIZES },
  { key = "mapScale", label = "setting.mapScale", choices = SIZES },
  { key = "farmScale", label = "setting.farmScale", choices = SIZES },
  { key = "fullscreen", label = "setting.fullscreen", choices = { { false, "choice.off" }, { true, "choice.on" } } },
}

local function apply()
  if Lang.code ~= S.language then
    Lang.use(S.language)
    local App = require("src.app")
    if App.state then require("src.state").names(App.state, App.content) end        -- Digimon without a nickname are called after their species
  end
  if love.window.getFullscreen() ~= S.fullscreen then love.window.setFullscreen(S.fullscreen) end
end

function S.label(item)
  for _, c in ipairs(item.choices) do if c[1] == S[item.key] then return c.name or Lang.text(c[2]) end end
  return tostring(S[item.key])
end

-- Go to the next choice, and keep it.
function S.cycle(item)
  local at = 0
  for i, c in ipairs(item.choices) do if c[1] == S[item.key] then at = i end end
  S.set(item.key, item.choices[at % #item.choices + 1][1])
end

function S.set(key, value)
  S[key] = value
  apply()
  S.save()
end

function S.fix(game, id, on)
  Fixes.set(game, id, on)
  S.save()
end

function S.save()
  local out = { "return {\n" }
  for _, item in ipairs(S.list) do out[#out + 1] = ("  %s = %s,\n"):format(item.key, type(S[item.key]) == "string" and ("%q"):format(S[item.key]) or tostring(S[item.key])) end
  local off = {}
  for k in pairs(Fixes.off) do off[#off + 1] = ("[%q] = true"):format(k) end
  table.sort(off)
  out[#out + 1] = "  fixesOff = { " .. table.concat(off, ", ") .. " },\n}\n"
  love.filesystem.write(FILE, table.concat(out))
end

-- Only known choices are taken over, so a broken file does no harm.
function S.load()
  Lang.use(S.language)
  if not love.filesystem.getInfo(FILE) then return end
  local ok, data = pcall(function()
    local chunk = love.filesystem.load(FILE)
    if setfenv then setfenv(chunk, {}) end
    return chunk()
  end)
  if not ok or type(data) ~= "table" then return end
  for _, item in ipairs(S.list) do for _, c in ipairs(item.choices) do if data[item.key] == c[1] then S[item.key] = c[1] end end end
  Fixes.off = {}
  for k, v in pairs(type(data.fixesOff) == "table" and data.fixesOff or {}) do if type(k) == "string" and v == true then Fixes.off[k] = true end end
  apply()
end

return S
