-- Runs a tool with what LÖVE brings along, no Lua needed:  lovec tools <name> [arguments]
function love.load(args)
  local root = love.filesystem.getSource():gsub("[/\\]+$", ""):gsub("[/\\][^/\\]+$", "")
  package.path = root .. "/?.lua;" .. package.path
  local ok, err = xpcall(
    function() require("tools." .. assert(args[1], "which tool?")).main({ select(2, unpack(args)) }) end,
    debug.traceback
  )
  if not ok then print(err) end
  io.stdout:flush()
  os.exit(ok and 0 or 1)
end
