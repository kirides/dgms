-- One of the evolution trees in the DigiLab of Digimon Story: Lost Evolution, to look at: from place to place with the
-- buttons or the stylus, and through the ways to other trees (0x021093FC). Numbers: data/games/lostevo/digilab.lua.
local Scenes = require("src.core.scenes")
local App = require("src.app")
local Sound = require("src.sound")
local World = require("src.leworld")
local Two = require("src.ui.twoscreens")
local Page = require("src.ui.page")
local Pen = require("src.ui.pen")
local Tree = require("src.ui.treeview")
local Ground = require("src.ui.treeground")

local S = Page.kind()
local SPECIES, WAY = 0, 3
local MIDDLE, HALF = Two.W / 2, Two.H / 2

function S.new(tree)
  local self = Page.begin(S, { tree = tree, ground = Ground.new(tree) })
  self:rise(self.look.tree.opens)
  return self
end

-- Stays dark for a while, in which the tune begins: { steps until that, until it gets light }
function S:rise(times)
  self:after(times[1], function() Sound.music(App.content.treepage.cfg.tune) end)
  self:hold(times[2])
end
function S:resume()
  Page.enter(self)
  self:rise(self.look.tree.returns)
end

-- What can be done at the chosen place: "warp", "look" at its Digimon, or nil. A Digimon needs all of its DigiPlates.
function S:choice()
  local p = self.ground:at()
  if self.ground.loose or not p then return nil end
  if p.kind == WAY then return "warp" end
  if p.kind ~= SPECIES then return nil end
  local own, all = Tree.plates(App.state, App.content, p)
  return own == all and "look" or nil
end

-- What it is called. A Digimon tells its name as soon as so many of its plates are set as its place asks for
function S:name(p)
  local content = App.content
  if p.kind == SPECIES then
    return Tree.plates(App.state, content, p) >= p.asks and content.species[p.id].name or Page.unknown()
  end
  if p.id > 0 then return content.items[p.id].name end
  return p.kind == WAY and content.restoration.warp or ""
end

function S:confirm()
  local choice = self:choice()
  if choice == "warp" then
    self:warp(self.ground:at())
  elseif choice == "look" then
    local id = self.ground:at().id
    self:sound("yes")
    self:darken(nil, function() Scenes.push(require("src.scenes.gallery").new(id)) end)
  end
end

function S:warp(p)
  self:sound("warp")
  self:darken(self.look.tree.warps.dark, function()
    self.tree = App.content.trees[p.tree]
    self.ground = Ground.new(self.tree, p.to % 256, math.floor(p.to / 256))
    Sound.music(nil) -- the tune begins again
    self:rise(self.look.tree.warps)
  end)
end

function S:leave()
  self:sound("no")
  self:darken(nil, function() Scenes.pop() end)
end

function S:changed()
  local n = self.look.sounds.place
  Sound.stop(n)
  Sound.effect(n)
end

function S:move()
  Pen.follow(self)
  self.ground:move()
end

S.pointer, S.dragged = Pen.pointer, Pen.dragged
function S:down(x, y)
  local choice = self:choice()
  self.fromX = nil
  if Page.on(self.look.back, x, y) then
    self:leave()
  elseif choice and y >= self.look.tree[choice].y and x >= self.look.tree[choice].x - self.look.tree[choice].w then
    self:confirm()
  else
    self.fromX, self.fromY = x, y
  end
end
function S:held(x, y)
  if self.fromX and self.ground:follow(self.fromX - x, self.fromY - y) then
    self.fromX, self.fromY = x, y
  end
end
function S:up(x, y)
  if self.fromX and self.ground:lift(x, y) then self:changed() end
  self.fromX = nil
end

local STEP = { left = { -1, 0 }, right = { 1, 0 }, up = { 0, -1 }, down = { 0, 1 } }
function S:act(a)
  local d = STEP[a]
  if d then
    if self.ground:step(d[1], d[2]) then self:changed() end
  elseif a == "primary" then
    self:confirm()
  elseif a == "secondary" then
    self:leave()
  end
end

function S:upper()
  local look, name = self.look, self.look.tree.name
  self.ground:draw(true)
  local band, t = look.set.band, look.set.tree
  Two.sheet(band.sheet, band.x, band.y, band.part)
  Two.sprite(look.list.icon.sprite, App.content.species[self.tree.sign].race, 0, t.icon[1], t.icon[2])
  Two.text(0, self.tree.title, { x = t.x, y = t.y, w = Two.W - t.x, ink = Page.inks.plain })
  local p = not self.ground.loose and self.ground:at()
  if not p then return end
  Two.text(name.font, self:name(p), { x = 0, y = name.y, w = name.right, align = "right", ink = Page.inks.place })
end

function S:lower()
  local look, p = self.look.tree, not self.ground.loose and self.ground:at()
  self.ground:draw(false)
  self:put(self.look.back)
  local choice = self:choice()
  if choice then self:put(look[choice]) end
  if not p or p.kind ~= SPECIES then return end
  local at = look.percent
  Two.text(at.font, World.percent(App.state, App.content, p.id) .. "%", {
    x = MIDDLE + at.x[p.y],
    y = HALF + at.y[p.y],
    ink = Page.inks.percent,
  })
end

return S
