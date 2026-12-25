-- Controllers: which kind one is, and the signs of its buttons. A sign is a letter of assets/fonts/buttons.ttf
-- (tools/signs.py), so it can stand in any text, also one that is measured, wrapped or centred.
--   Pads.sign(js, "a")   the sign of a button or, with "leftx-", of a direction; js nil: the buttons of this device
--   Pads.isSign(text)    begins the text with one?
local P = {}

-- In the order of tools/signs.py, from U+E100
local ORDER = [[a b x y cross circle square triangle plus minus menu view options create
  up right down left psup psright psdown psleft
  lstickup lstickright lstickdown lstickleft rstickup rstickright rstickdown rstickleft
  lb rb lt rt ls rs l r zl zr lclick rclick l1 r1 l2 r2 l3 r3 start back select share options4]]
local SIGNS, code = {}, 0x80
for name in ORDER:gmatch("%S+") do
  SIGNS[name] = "\238\132" .. string.char(code)
  code = code + 1
end
P.signs = SIGNS

-- What lies behind a sign on a coloured ground: a disc or a plate, a little larger. Printed at the same place it is
-- exactly in the middle.
function P.back(sign) return "\238\133" .. sign:sub(3, 3) end

function P.isSign(text) return text:find("^\238\132") ~= nil end

-- What every controller has; the kinds below only name what is different there
local COMMON = {
  a = "a",
  b = "b",
  x = "x",
  y = "y",
  dpup = "up",
  dpdown = "down",
  dpleft = "left",
  dpright = "right",
  ["leftx-"] = "lstickleft",
  ["leftx+"] = "lstickright",
  ["lefty-"] = "lstickup",
  ["lefty+"] = "lstickdown",
  ["rightx-"] = "rstickleft",
  ["rightx+"] = "rstickright",
  ["righty-"] = "rstickup",
  ["righty+"] = "rstickdown",
  leftshoulder = "lb",
  rightshoulder = "rb",
  ["triggerleft+"] = "lt",
  ["triggerright+"] = "rt",
  leftstick = "ls",
  rightstick = "rs",
  start = "menu",
  back = "view",
}

local function kind(from, changes)
  local out = {}
  for k, v in pairs(from) do
    out[k] = v
  end
  for k, v in pairs(changes) do
    out[k] = v
  end
  return out
end

local KINDS = { xbox = COMMON }
KINDS.xbox360 = kind(COMMON, { start = "start", back = "back" })
KINDS.ps4 = kind(COMMON, {
  a = "cross",
  b = "circle",
  x = "square",
  y = "triangle",
  leftshoulder = "l1",
  rightshoulder = "r1",
  ["triggerleft+"] = "l2",
  ["triggerright+"] = "r2",
  leftstick = "l3",
  rightstick = "r3",
  dpup = "psup",
  dpdown = "psdown",
  dpleft = "psleft",
  dpright = "psright",
  start = "options4",
  back = "share",
})
KINDS.ps5 = kind(KINDS.ps4, { start = "options", back = "create" })
KINDS.ps3 = kind(KINDS.ps4, { start = "start", back = "select" })
KINDS.vita = kind(KINDS.ps3, { leftshoulder = "l", rightshoulder = "r" })
KINDS.steam = kind(COMMON, {
  leftshoulder = "l1",
  rightshoulder = "r1",
  ["triggerleft+"] = "l2",
  ["triggerright+"] = "r2",
  leftstick = "l3",
  rightstick = "r3",
})
KINDS.switch = kind(COMMON, {
  leftshoulder = "l",
  rightshoulder = "r",
  ["triggerleft+"] = "zl",
  ["triggerright+"] = "zr",
  leftstick = "lclick",
  rightstick = "rclick",
  start = "plus",
  back = "minus",
})
-- LÖVE 12 and browsers call buttons by their place, "a" is the lower one: that is B there. LÖVE 11 on a computer goes
-- by what is printed on them.
KINDS.switchPlaces = kind(KINDS.switch, { a = "b", b = "a", x = "y", y = "x" })

local SONY = { [0x0268] = "ps3", [0x0CE6] = "ps5", [0x0DF2] = "ps5" } -- products; all others are like the PS4's
-- Those of the 360 itself. Windows and browsers there give its name to every controller that works like one.
local OLD = { [0x028E] = true, [0x028F] = true, [0x0719] = true }

-- Maker and product: from LÖVE, or from the name, where browsers write them
local function maker(js, name)
  if js.getDeviceInfo then
    local ok, vendor, product = pcall(js.getDeviceInfo, js)
    if ok and vendor and vendor ~= 0 then return vendor, product end
  end
  local v, p = name:match("vendor: (%x+) product: (%x+)") -- Chrome, Edge
  if not v then
    v, p = name:match("^(%x+)%-(%x+)%-") -- Firefox
  end
  return tonumber(v or "", 16), tonumber(p or "", 16)
end

local function has(text, words)
  for _, w in ipairs(words) do
    if text:find(w) then return true end
  end
  return false
end

-- places: buttons are called by their place, see switchPlaces
function P.kind(js, places)
  local usual = love._os == "Vita" and "vita" or "xbox" -- where nothing else is known
  if not js then return usual end
  local name = (js:getName() or ""):lower()
  local type = js.getGamepadType and js:getGamepadType() or ""
  local vendor, product = maker(js, name)
  if name:find("vita") then return "vita" end
  if
    has(type, { "^joycon", "^switch" })
    or vendor == 0x057E
    or has(name, { "nintendo", "joy%-?con", "switch", "^pro controller" })
  then
    return places and "switchPlaces" or "switch"
  end
  local ps = type:match("^ps[345]$") or name:match("ps[345]")
  if ps then return ps end
  if vendor == 0x054C then return SONY[product] or "ps4" end
  if name:find("dualsense") then return "ps5" end
  if has(name, { "dualshock 3", "%(r%)3 controller", "sixaxis" }) then return "ps3" end
  if has(name, { "playstation", "dualshock", "sony" }) then return "ps4" end
  if vendor == 0x28DE or name:find("steam") then return "steam" end
  if not name:find("xinput") and (type == "xbox360" or name:find("360")) and (not product or OLD[product]) then
    return "xbox360"
  end
  return usual
end

local last, lastKind -- that of a controller does not change
function P.sign(js, button)
  local major = love.getVersion and love.getVersion() or 12
  if js ~= last or not lastKind then
    last, lastKind = js, P.kind(js, major >= 12 or love._os == "Web")
  end
  return SIGNS[KINDS[lastKind][button]]
end

return P
