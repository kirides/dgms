-- The keyboard of the PS Vita: a dialog of the console over the game, which hands over a whole text at once
-- (tools/vita/keyboard.cpp). So a page asks for it when the player presses the text, not when it gets the focus.
local Log = require("src.log")
local K = {}
local CALM = 0.3 -- s: the press that closes the dialog is not meant for the page below it
local done, calm

function K.here() return love._os == "Vita" end

-- text: what stands there first; act(text) when the player has entered another. Returns true, or nil and why not.
function K.ask(title, text, act)
  if done then return true end
  local ok, native = pcall(require, "vita.keyboard")
  if not ok then -- an older engine
    love.keyboard.setTextInput(false)
    love.keyboard.setTextInput(true)
    return true
  end
  local shown, code = native.open(title, text)
  if not shown then
    local why = ("0x%08X"):format(code)
    Log.warn("keyboard", "the console does not open it: %s", why)
    return nil, why
  end
  done = act
  return true
end

-- Once a frame
function K.update()
  if not done then return end
  local text = require("vita.keyboard").poll()
  if text == nil then return end
  local act = done
  done, calm = nil, love.timer.getTime() + CALM
  if text then act(text) end
end

-- Whether presses belong to the dialog
function K.busy() return done ~= nil or calm ~= nil and love.timer.getTime() < calm end

return K
