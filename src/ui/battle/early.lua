-- What the first battle after a start needs beside its fighters, made before it by src/ahead.lua: the code of the battle,
-- the wheel with its letters, the parts of the scan. Later battles have all of it.
--   Early.begin()   at once, while the game is loading anyway   Early.tasks() -> { function, ... }, each for Native.task
local App = require("src.app")
local Native = require("src.native")
local Settings = require("src.settings")
local E = {}

function E.begin()
  local classic = Settings.battle ~= "modern" and App.content.battleParts
  require(classic and "src.ui.battle.classic" or "src.ui.battle.modern")
  require("src.scenes.battle")
  if not classic then require("src.ui.battle.modern").prepare() end
end

local function scan()
  local Scan, n = require("src.ui.battle.scan"), 1
  while not Scan.load(n) do
    n = n + 1
    Native.pause()
  end
end

function E.tasks() return { scan } end

return E
