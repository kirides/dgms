-- The app on Android, on the PS Vita and on a PC is only this loader: it fetches the game itself. See main.lua.
function love.conf(t)
  t.identity = "dwds-engine" -- the save folder of the game
  -- LÖVE leaves its own folder out for a game inside the .exe. This way it has the same saves as a checkout and digital-world.love.
  if love._os == "Windows" and love.filesystem.isFused() then t.identity = "LOVE/" .. t.identity end
  t.version = love._os ~= "Vita" and (love._version_major or 12) >= 12 and "12.0" or "11.5"
  t.window.title = "Digital World"
  t.window.width, t.window.height = 1280, 720
  -- keeps the screen lying, without the bars of the system
  if love._os == "Android" or love._os == "Vita" then
    t.window.resizable, t.window.fullscreen = false, true
  end
  if love._os ~= "Android" and love._os ~= "Vita" then -- a PC, as in the conf.lua of the game
    t.window.resizable = true
    t.window.minwidth, t.window.minheight = 480, 270
  end
  -- places in 3D are drawn right into the window there, see src/ui/landview.lua
  if love._os == "Android" then t.window.depth = true end
  t.highdpi = true
  -- One unit is one px. Otherwise a phone counts in units of several px, and the game has to draw through a canvas
  -- (V.direct in src/core/view.lua), which costs a chip that draws in tiles a round through the memory.
  t.window.usedpiscale = love._os ~= "Android" and love._os ~= "Vita"
  -- Android takes the window away while another app is in front, also for its file dialog, and LÖVE's Vulkan does not
  -- get over that.
  if t.graphics and love._os == "Android" then t.graphics.renderers = { "opengl" } end
  t.modules.physics = false
  t.modules.video = false
end
