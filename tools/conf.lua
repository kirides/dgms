function love.conf(t)
  t.identity = "dwds-engine"                              -- that of the engine
  t.window, t.modules.window, t.modules.graphics, t.modules.audio, t.modules.sound = false, false, false, false, false
end
