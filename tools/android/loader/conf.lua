-- The Android app is only this loader: it fetches the game itself from a server. See main.lua.
function love.conf(t)
  t.identity = "dwds-engine" -- the save folder of the game
  t.version = "12.0"
  t.window.title = "Digital World"
  t.window.width, t.window.height = 1280, 720
  -- keeps the screen lying, without the bars of the system
  if love._os == "Android" then
    t.window.resizable, t.window.fullscreen = false, true
  end
  t.highdpi = true
  -- Android takes the window away while another app is in front, also for its file dialog, and LÖVE's Vulkan does not
  -- get over that.
  t.graphics.renderers = { "opengl" }
  t.modules.physics = false
  t.modules.video = false
end
