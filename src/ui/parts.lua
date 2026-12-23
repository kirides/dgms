-- Draws the parts of the original menus (content.menuPart, src/rom/menuparts.lua) in any size. Every function answers false where the game
-- has no such part, so that the caller draws its own.
local App = require("src.app")
local View = require("src.core.view")
local G = require("src.gfx")
local Theme = require("src.ui.theme")
local compose = require("src.rom.menuparts").compose
local P = {}
local MOST = 160                                          -- pictures kept; a window that is being resized makes many
local made, count, owner = {}, 0, nil

-- A theme of its own says which of them it still wants (`parts`: patterns), "classic" wants them all.
function P.get(name)
  local f, theme = App.content and App.content.menuPart, Theme.get()
  if not f then return nil end
  if theme then
    local wanted = false
    for _, p in ipairs(theme.parts) do wanted = wanted or name:match(p) ~= nil end
    if not wanted then return nil end
  end
  return f(name)
end

local function whole(v) local k = View.zoom(); return math.floor(v * k + 0.5) / k end

local function picture(name, p, w, h)
  if owner ~= App.content or count > MOST then made, count, owner = {}, 0, App.content end
  local key = name .. ":" .. w .. ":" .. h
  if not made[key] then
    local from, to = love.image.newImageData(p.w, p.h, "rgba8", p.rgba), love.image.newImageData(w, h)
    for _, c in ipairs(compose(p, w, h)) do to:paste(from, c[3], c[4], c[1], c[2], c[5], c[6]) end
    made[key] = love.graphics.newImage(to)
    made[key]:setFilter("nearest", "nearest")
    count = count + 1
  end
  return made[key]
end

-- The picture of a part as a box of w x h, or as large as it is, to be drawn in a scale of one's own; nil without it
function P.image(name, w, h)
  local p = P.get(name)
  if not p then return nil end
  return w and picture(name, p, w, h or p.h) or G.picture(p)
end

-- The part as a box of w x h px from (x, y); without w and h as large as it is.
function P.draw(name, x, y, w, h, alpha)
  local p = P.get(name)
  if not p then return false end
  love.graphics.setColor(1, 1, 1, alpha or 1)
  if w then
    local o = p.out
    w, h = math.max(1, math.floor(w + 2 * o + 0.5)), math.max(1, math.floor((h or p.h - 2 * o) + 2 * o + 0.5))
    love.graphics.draw(picture(name, p, w, h), whole(x - o), whole(y - o))
  else love.graphics.draw(G.picture(p), whole(x), whole(y)) end
  return true
end

return P
