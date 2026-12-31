// What LÖVE does around a game, in Lua as there: reads conf.lua, opens the window, runs main.lua and then picture after picture
#include "love/api.h"
namespace dgms::love {
const char *const BOOT = R"LUA(
local love = love
love.arg = { parseGameArguments = function(a) return { unpack(a) } end }
love.handlers = setmetatable({}, { __index = function(_, name)
  return function(...) if love[name] then return love[name](...) end end
end })

local function printer(message, layer) print((debug.traceback("Error: " .. tostring(message), 1 + (layer or 1)):gsub("\n[^\n]+$", ""))) end
function love.errorhandler(message)
  printer(message, 3)
  return function() return 1 end
end

function love.run()
  if love.load then love.load(love.arg.parseGameArguments(arg), arg) end
  love.timer.step()
  local dt = 0
  return function()
    love.event.answer()
    love.event.pump()
    for name, a, b, c, d, e, f in love.event.poll() do
      if name == "quit" then
        if not love.quit or not love.quit() then return a or 0, b end
      elseif name == "filedropped" then
        local file = love.filesystem.openNativeFile(a, "r")
        if file then
          file:close()
          love.handlers[name](file)
        end
      else
        love.handlers[name](a, b, c, d, e, f)
      end
    end
    dt = love.timer.step()
    if love.update then love.update(dt) end
    if love.graphics.isActive() then
      love.graphics.origin()
      love.graphics.clear(love.graphics.getBackgroundColor())
      if love.draw then love.draw() end
      love.graphics.present()
    end
    love.timer.sleep(0.001)
  end
end

return function(identity)
  local c = { identity = identity, version = "12.0", window = { title = "dgms", width = 800, height = 600, minwidth = 1, minheight = 1, resizable = false, fullscreen = false, vsync = 1 },
    modules = {}, audio = {}, graphics = {} }
  if love.filesystem.getInfo("conf.lua") then require("conf") end
  if love.conf then love.conf(c) end
  love.window.setMode(c.window.width, c.window.height, c.window)
  love.window.setTitle(c.window.title)
  local trace, handler
  local function broken(message)
    local h = love.errorhandler or love.errhand
    return h and h(message)
  end
  local function start()
    require("main")
    return love.run()
  end
  local ok, frame = xpcall(start, function(m) return broken(m) or function() return 1 end end)
  while true do
    local fine, code, how = xpcall(frame, function(m) return broken(m) or function() return 1 end end)
    if fine and code ~= nil then return code, how end
    if not fine then
      if type(code) ~= "function" then return 1 end
      frame = code
    end
  end
end
)LUA";
} // namespace dgms::love
