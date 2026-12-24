-- Scene stack. A scene may define update, draw, pressed(action), pointer(x, y), filedropped(file).
local S = { stack = {} }
function S.top() return S.stack[#S.stack] end
function S.switch(s)
  S.stack = { s }
  if s.enter then s:enter() end
end

function S.push(s)
  S.stack[#S.stack + 1] = s
  if s.enter then s:enter() end
end

function S.pop()
  table.remove(S.stack)
  local t = S.top()
  if t and t.resume then t:resume() end
end

function S.call(name, ...)
  local t = S.top()
  if t and t[name] then return t[name](t, ...) end
end

function S.update(dt) S.call("update", dt) end
-- The size the scene on top wants to be shown in, see V.fit in src/core/view.lua.
function S.view() return S.call("view") end
function S.draw()
  -- draw from the lowest opaque scene up, so overlays show what is under them
  local first = #S.stack
  while first > 1 and S.stack[first].overlay do
    first = first - 1
  end
  for i = first, #S.stack do
    S.stack[i]:draw()
  end
end
return S
