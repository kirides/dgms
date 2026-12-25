-- The game in a browser: how it talks to its page (tools/web/page.js). Everywhere else Web.on is false and nothing here
-- does anything. To the page: a printed line "@web", a word and what belongs to it, with tabs between them:
--   ready                the first picture is there
--   open  .nds,.zip      choose a file; accept as in HTML
--   save  /web/out/name  offer this file as a download; the page removes it
--   copy  /web/out/name  put the text of this file on the clipboard; the page removes it
--   share /web/out/name  let the player choose an app for this file; the page removes it
--   reload               start the page anew, after an error
--   full  1 or 0         fill the screen or not
-- From the page: lines in the file /web/events, which is gone once they are read:
--   picked  path         the chosen file
--   dropped path         a file that was dropped on the page
--   full    1 or 0       the browser has changed it
--   share   1            this browser can share files
--   back                 the back button or gesture of a phone
-- Files from the page lie in memory in /web/files; Web.done(path) lets go of one.
-- The page stores the save folder in the browser by itself after something was written.
local Web = { on = love ~= nil and love.system ~= nil and love.system.getOS() == "Web" }
local EVENTS, FILES, OUT = "/web/events", "/web/files/", "/web/out/"
local wanted, full, wait, ready = nil, false, 0, false

local function tell(...) print(table.concat({ "@web", ... }, "\t")) end

-- pattern: endings as in src/ui/filepick.lua, "sav;dsv". done(path) is called when a file was chosen; when the player
-- chooses none, never.
function Web.choose(pattern, done)
  wanted = done
  tell("open", "." .. pattern:gsub(";", ",."))
end

function Web.place(name) return OUT .. name end
function Web.offer(path) tell("save", path) end

-- Text for the page. word: "copy" or "share". Returns whether it got it.
local function hand(word, name, text)
  local f = io.open(OUT .. name, "wb")
  if not f then return false end
  f:write(text)
  f:close()
  tell(word, OUT .. name)
  return true
end

function Web.copy(text) return hand("copy", "bug-report.txt", text) end
function Web.share(name, text) return hand("share", name, text) end -- only when Web.shares

function Web.reload() tell("reload") end

function Web.done(path)
  if Web.on and path and path:sub(1, #FILES) == FILES then os.remove(path) end
end

-- A file from the page with what the launcher uses of a dropped file of LÖVE
local function dropped(path)
  local f
  return {
    getFilename = function() return path end,
    open = function()
      f = io.open(path, "rb")
      return f ~= nil
    end,
    read = function() return f:read("*a") end,
    close = function()
      f:close()
      Web.done(path)
    end,
  }
end

local act = {
  picked = function(path)
    local done = wanted
    wanted = nil
    if done then
      done(path)
    else
      Web.done(path)
    end
  end,
  dropped = function(path)
    local Scenes = require("src.core.scenes")
    local top = Scenes.top()
    if top and top.filedropped then
      Scenes.call("filedropped", dropped(path))
    else
      Web.done(path)
    end
  end,
  share = function(v) Web.shares = v == "1" end,
  back = function() require("src.core.input").emit("secondary") end,
  full = function(v)
    full = v == "1"
    require("src.settings").fullscreen = full
  end,
}

-- Call it every frame.
function Web.update(dt)
  if not Web.on then return end
  if not ready then
    ready = true
    tell("ready")
  end
  wait = wait - dt
  if wait > 0 then return end
  wait = 0.1
  local f = io.open(EVENTS, "rb")
  if not f then return end
  local lines = f:read("*a")
  f:close()
  os.remove(EVENTS)
  for word, rest in lines:gmatch("([^\t\n]+)\t([^\n]*)\n") do
    if act[word] then act[word](rest) end
  end
end

if Web.on then
  -- The page does this: LÖVE would change the size of the canvas, and a browser only allows it right after a click or a
  -- key.
  function love.window.setFullscreen(on)
    full = on and true or false
    tell("full", full and "1" or "0")
    return true
  end
  function love.window.getFullscreen() return full end
end

return Web
