function love.conf(t)
  t.identity = "dwds-engine"
  -- Baseline is LÖVE 12.0. The code also avoids 12-only APIs and FFI, so 11.5 and the web ports still run it.
  t.version = (love._version_major or 12) >= 12 and "12.0" or "11.5"
  t.window.title = "Digital World"
  t.window.width, t.window.height = 1280, 720
  t.window.minwidth, t.window.minheight = 480, 270
  -- there the page decides, also on an upright phone
  if love._os == "Web" then
    t.window.minwidth, t.window.minheight = 1, 1
  end
  t.window.resizable = true
  -- keeps the screen lying, without the bars of the system
  if love._os == "Android" or love._os == "Vita" then
    t.window.resizable, t.window.fullscreen = false, true
  end
  -- places in 3D are drawn right into the window there, see src/ui/landview.lua
  if love._os == "Android" or love._os == "iOS" then t.window.depth = t.version == "12.0" or 24 end
  -- 12.0 moved highdpi out of t.window (the old field still works but prints a warning on screen)
  if t.version == "12.0" then
    t.highdpi = true
  else
    t.window.highdpi = true
  end
  t.modules.physics = false
  t.modules.video = false
end
