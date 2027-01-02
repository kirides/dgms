function love.conf(t)
  t.identity = os.getenv("SIGHT_SAVES") -- a folder of its own, sight.py deletes it
  t.version = "12.0"
  t.window.width, t.window.height = 640, 360
  t.modules.physics, t.modules.video = false, false
end
