-- The evolution trees of Lost Evolution, as its DigiLab shows them: a list of all of them, then one tree to walk
-- through. A way to another tree leads there. What a tree looks like: src/ui/treeview.lua.
local T = require("src.lang").text
local Input = require("src.core.input")
local Scenes = require("src.core.scenes")
local View = require("src.core.view")
local G = require("src.gfx")
local Skin = require("src.ui.skin")
local Layout = require("src.ui.layout")
local App = require("src.app")
local List = require("src.ui.list")
local Sound = require("src.sound")
local Tree = require("src.ui.treeview")
local C = require("data.ui.skin")

local S = {}
S.__index = S
local NEED = { w = 256, h = 168 } -- so much of a tree is to be seen at least, in px of the original
local HEAD, GLIDE, REACH = 40, 0.2, 48
local WAY = 3
local PALE = { 0.8, 0.9, 1 }
local DIRS = { left = { -1, 0 }, right = { 1, 0 }, up = { 0, -1 }, down = { 0, 1 } }

function S.new()
  local self = setmetatable({ t = 0, list = List.new(nil, true) }, S)
  local rows = {}
  for i = 0, #App.content.trees do
    rows[#rows + 1] = { label = App.content.trees[i].title, tree = App.content.trees[i] }
  end
  self.list:set(rows)
  return self
end

function S:enter()
  Input.padVisible = false
  self.before = Sound.playing()
end

-- Shows a tree with the cursor on a place, or on its lowest
function S:look(tree, place)
  self.tree, self.camera = tree, nil
  if not place then
    for _, p in ipairs(tree.places) do
      if not place or p.y > place.y then place = p end
    end
  end
  self.place = place
  Sound.music(App.content.treepage.cfg.tune)
end

function S:leave()
  if self.tree then
    self.tree = nil
    return Sound.music(self.before)
  end
  Scenes.pop()
end

-- The next place in a direction: the nearest one, those off the line count as farther away, joined ones above and
-- below as nearer
function S:towards(dir)
  local d, best, least = DIRS[dir], nil, math.huge
  for _, p in ipairs(self.tree.places) do
    local x, y = p.x - self.place.x, p.y - self.place.y
    local along, aside = x * d[1] + y * d[2], math.abs(x * d[2]) + math.abs(y * d[1])
    local far = along + 2 * aside - (d[1] == 0 and Tree.joined(self.place, p) and 1.5 or 0)
    if along > 0 and far < least then
      best, least = p, far
    end
  end
  return best
end

-- Where the way on the chosen place leads to: tree, place
function S:way()
  local p = self.place
  local tree = p.kind == WAY and App.content.trees[p.tree]
  if not tree then return nil end
  return tree, tree.places[p.to % 256 .. "/" .. math.floor(p.to / 256)]
end

function S:confirm()
  if not self.tree then return self:look(self.list:current().tree) end
  local tree, place = self:way()
  if tree then
    Sound.menu("ok")
    self:look(tree, place)
  end
end

function S:pressed(a, isRepeat)
  if self.tree and DIRS[a] then
    local p = self:towards(a)
    if p then
      self.place = p
      Sound.menu("move")
    end
  elseif a == "up" or a == "down" then
    self.list:move(a == "up" and -1 or 1)
  elseif isRepeat then
    return
  elseif a == "primary" then
    self:confirm()
  elseif a == "secondary" or a == "menu" then
    self:leave()
  end
end

function S:pointer(x, y)
  if not self.tree then
    if self.close and Layout.holds(self.close, x, y) then return self:leave() end
    if self.ok and Layout.holds(self.ok, x, y) or self.list:click(x, y) then self:confirm() end
    return
  end
  if y >= View.h - C.footer then return x < 84 and self:leave() or nil end
  local v = self.ground
  if not v then return end
  local best, least = nil, REACH ^ 2
  for _, p in ipairs(self.tree.places) do
    local px, py = Tree.at(App.content, p)
    local d = (v.x + px * v.z - x) ^ 2 + (v.y + py * v.z - y) ^ 2
    if d < least * v.z ^ 2 then
      best, least = p, d / v.z ^ 2
    end
  end
  if best and best == self.place then return self:confirm() end
  self.place = best or self.place
end

function S:update(dt) self.t = self.t + dt * 60 end

-- The list, and what the chosen tree is about
function S:drawList()
  local px, py, pw, ph, back =
    Skin.page(T("trees.title"), Skin.keys("primary", "choose", "secondary", "back"), nil, nil, self.t / 60)
  self.close = back
  local content, row, small = App.content, self.list:current(), App.fonts.small
  local x, y, w, h = px - 10, py, pw + 20, ph
  local lw = math.min(260, math.floor(w * 0.42))
  self.list:draw(x + 10, y, lw, h, true)
  local dx = x + lw + 28
  local dw = x + w - dx - 18
  Skin.card("green", dx - 9, y, dw + 17, h)
  local name, font = Layout.fit(row.label, dw, App.fonts.big, App.fonts.talk, App.fonts.normal, small)
  G.text(name, dx, y + 8, nil, font)
  local n = #row.tree.shown
  local size = math.min(56, dw / n)
  for i, id in ipairs(row.tree.shown) do
    G.digimon(content, id, dx + dw * (i - 0.5) / n, y + 96, size)
  end
  love.graphics.setFont(small)
  love.graphics.setColor(PALE)
  love.graphics.printf(row.tree.text, dx, y + 112, dw)
  self.ok = { dx, y + h - 32, 130, 24 }
  Skin.button(T("lab.look"), dx, y + h - 32, 130)
end

-- The ground, larger than the tree: it moves with it
local function ground(view, w, h)
  local page = App.content.treepage
  local image, lg = G.picture(page.sheet(page.cfg.ground, true)), love.graphics
  local iw, ih = image:getDimensions()
  iw, ih = iw * view.z, ih * view.z
  lg.setColor(1, 1, 1)
  for y = view.y % ih - ih, h, ih do
    for x = view.x % iw - iw, w, iw do
      lg.draw(image, x, y, 0, view.z, view.z)
    end
  end
end

-- One coordinate of the upper left corner of the tree: the chosen place in the middle, unless all of it can be seen
local function aim(at, room, z)
  if Tree.SIZE * z <= room then return (room - Tree.SIZE * z) / 2 end
  return Layout.clamp(room / 2 - at * z, room - Tree.SIZE * z, 0)
end

-- Four corners around the chosen place
local function corners(x, y, r, t)
  local lg = love.graphics
  local out = r + 1.5 + 1.5 * math.sin(t / 10)
  lg.setLineWidth(2)
  lg.setColor(1, 1, 1)
  for _, c in ipairs({ { -1, -1 }, { 1, -1 }, { -1, 1 }, { 1, 1 } }) do
    local cx, cy = x + c[1] * out, y + c[2] * out
    lg.line(cx, cy - c[2] * 9, cx, cy, cx - c[1] * 9, cy)
  end
  lg.setLineWidth(1)
end

-- What stands on a place, and what there is to say about it
function S:about()
  local p, content = self.place, App.content
  local name, more = "", ""
  if p.kind == 0 then
    name = content.species[p.id].name
    more = T("trees.scan", App.state.scan[p.id] or 0)
    local own, all = Tree.plates(App.state, content, p)
    if own < all then more = T("trees.plates", own, all) .. "   " .. more end
  elseif p.id > 0 then
    name = content.items[p.id].name
  end
  local tree = self:way()
  if tree then more = T("trees.way", tree.title) end
  return name, more
end

function S:drawTree()
  local lg, W, H, fonts = love.graphics, View.w, View.h - C.footer, App.fonts
  local z, room = View.mapZoom(NEED.w, NEED.h, W, H - HEAD), H - HEAD
  local px, py = Tree.at(App.content, self.place)
  local want = { x = aim(px, W, z), y = HEAD + aim(py, room, z) }
  local cam = self.camera or want
  for _, k in ipairs({ "x", "y" }) do
    cam[k] = math.abs(want[k] - cam[k]) < 0.5 and want[k] or cam[k] + (want[k] - cam[k]) * GLIDE
  end
  self.camera = cam
  local fine = View.density()
  local view = { x = math.floor(cam.x * fine + 0.5) / fine, y = math.floor(cam.y * fine + 0.5) / fine, z = z }
  self.ground = view
  View.scissor(0, HEAD, W, room)
  ground(view, W, H)
  lg.push()
  lg.translate(view.x, view.y)
  lg.scale(z)
  Tree.draw(App.state, App.content, self.tree, self.t)
  corners(px, py, 28, self.t)
  lg.pop()
  View.scissor()
  Skin.card("green", 0, 0, W, HEAD)
  local name, more = self:about()
  local half = (W - 36) / 2
  local title, font = Layout.fit(self.tree.title, half, fonts.big, fonts.talk, fonts.normal, fonts.small)
  G.text(title, 12, Layout.middle(0, HEAD, font), nil, font)
  local who, own = Layout.fit(name, half, fonts.talk, fonts.normal, fonts.small)
  G.text(who, W - 12 - own:getWidth(who), 4, nil, own)
  G.text(more, W - 12 - fonts.small:getWidth(more), HEAD - 17, PALE, fonts.small)
  Skin.footer(T("trees.title"))
  Skin.hint(self:way() and Skin.keys("primary", "choose", "secondary", "back") or Skin.keys("secondary", "back"))
end

function S:draw()
  if self.tree then return self:drawTree() end
  self:drawList()
end

return S
