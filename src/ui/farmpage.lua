-- Menu page with an overview of the farms; same form as the pages in src/ui/bag.lua. Primary goes there, unless the
-- game has a gate for it (content.game.farm.gate = where).
local T = require("src.lang").text
local Skin = require("src.ui.skin")
local Scenes = require("src.core.scenes")
local App = require("src.app")
local G = require("src.gfx")
local Farm = require("src.farm")
local List = require("src.ui.list")
local Text = require("src.ui.farmtext")

local P = {}
P.__index = P
function P.new() return setmetatable({ list = List.new(nil, true) }, P) end

function P:refresh()
  local st, content, rows = App.state, App.content, {}
  for i in ipairs(content.farm and st.farms or {}) do
    rows[i] = {
      label = ("%d. %s"):format(i, Farm.name(st, content, i)),
      right = T("farmpage.count", #Farm.digimon(st, i)),
      i = i,
    }
  end
  self.list:set(rows)
end

function P:pressed(a)
  local row = self.list:current()
  if a == "up" or a == "down" then
    self.list:move(a == "up" and -1 or 1)
    return true
  end
  if a == "primary" then
    if row and not App.content.game.farm.gate then Scenes.push(require("src.scenes.farm").new(row.i)) end
    return true
  end
  return false
end

function P:pointer(x, y)
  if self.list:click(x, y) then self:pressed("primary") end
end

function P:hint()
  local gate = App.content.game.farm and App.content.game.farm.gate
  return T("farmpage.hint") .. "\n" .. (gate and T("farmpage.gate", gate) or Skin.keys("primary", "go"))
end

function P:draw(x, y, w, h)
  local st, content, lw = App.state, App.content, math.min(250, math.floor(w * 0.42))
  local row, dx = self.list:current(), x + lw + 12
  local dw = x + w - dx
  self.list:draw(x, y, lw, h)
  if not row then
    G.text(T("farmpage.none"), x + 10, y + 8, nil, App.fonts.normal)
    return
  end
  local top = Skin.card("green", dx, y, dw, math.min(168, h - 72), Farm.name(st, content, row.i))
  Text.lines(Text.farm(st.farms[row.i].type, st.farms[row.i]), dx + 9, top, dw - 18)
  top = Skin.card("green", dx, y + math.min(178, h - 62), dw, 62, T("farmpage.all"))
  local all, food = { T("farmpage.goods", #Farm.goods(st)) }, Text.food(st, content)
  if food then table.insert(all, 1, food) end
  Text.lines(all, dx + 9, top, dw - 18)
end

return P
