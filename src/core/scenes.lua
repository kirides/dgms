-- Scene stack. A scene may define update, prepare, draw, pressed(action), pointer(x, y), filedropped(file).
-- prepare draws the canvases that draw shows, in each picture anew: it is called before the picture is begun, so that
-- the graphics chip does not have to put the unfinished picture aside.
-- S.changed(), when set, hears that another scene is on top.
local S = { stack = {} }
local function told()
  if S.changed then S.changed() end
end

function S.top() return S.stack[#S.stack] end
function S.switch(s)
  S.stack = { s }
  told()
  if s.enter then s:enter() end
end

function S.push(s)
  S.stack[#S.stack + 1] = s
  told()
  if s.enter then s:enter() end
end

function S.pop()
  table.remove(S.stack)
  told()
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
-- From the lowest opaque scene up, so overlays show what is under them
local function each(name)
  local first = #S.stack
  while first > 1 and S.stack[first].overlay do
    first = first - 1
  end
  for i = first, #S.stack do
    local s = S.stack[i]
    if s[name] then s[name](s) end
  end
end
function S.prepare() each("prepare") end
function S.draw() each("draw") end
return S
