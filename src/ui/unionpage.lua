-- The quests of the Tamer Unions: the list and what is known about the chosen one. A page of the menu, and the counter
-- in src/scenes/union.lua. The rules are in src/union.lua.
local T = require("src.lang").text
local G = require("src.gfx")
local Skin = require("src.ui.skin")
local App = require("src.app")
local Union = function() return require("src.union").of(App.content) end
local List = require("src.ui.list")
local Icons = require("src.ui.icons")
local ModQuests = require("src.ui.modquests")

local P = {}
P.__index = P
local TITLES = { active = "quest.active", open = "quest.open", wanting = "quest.wanting", done = "quest.done" }

-- counter: the kind of quests that are offered here; nil for the page of the menu
function P.new(counter) return setmetatable({ list = List.new(nil, true), counter = counter }, P) end

function P:refresh()
  local rows, last = {}, nil
  for _, q in ipairs(Union().list(App.state, App.content, self.counter)) do
    if q.state ~= last then
      rows[#rows + 1], last = { title = T(TITLES[q.state]) }, q.state
    end
    rows[#rows + 1] = {
      label = q.quest.title,
      right = q.ready and T("quest.ready") or nil,
      dim = q.state == "wanting" or q.state == "done",
      q = q,
    }
  end
  if not self.counter then ModQuests.rows(rows) end
  self.list:set(rows)
end

function P:pressed(a)
  if a == "up" or a == "down" then self.list:move(a == "up" and -1 or 1) end
  return a == "up" or a == "down" or a == "primary"
end

function P:pointer(x, y) return self.list:click(x, y) end

local function client(q)
  local c = App.content
  return q.person and c.maps.person(q.person) or q.species and c.species[q.species].name
end

function P:draw(x, y, w, h, active)
  local lw = math.min(250, math.floor(w * 0.42))
  self.list:draw(x, y, lw, h, active)
  local row, dx, small = self.list:current(), x + lw + 21, App.fonts.small
  local n, all = Union().count(App.state, App.content)
  local dw, yy = x + w - dx - 9, y + 7
  Skin.card("green", dx - 9, y, x + w - dx + 9, h)
  local function say(text, color, font)
    if text == "" then return end
    font = font or small
    local _, lines = font:getWrap(text, dw)
    for _, l in ipairs(lines) do
      G.text(l, dx, yy, color, font)
      yy = yy + font:getHeight() + 2
    end
  end
  local function part(title, text)
    yy = yy + 6
    say(title, { 1, 0.9, 0.5 })
    say(text)
  end
  if row and row.ours then
    ModQuests.tell(row, say, part)
  elseif row then
    local q, s = row.q.quest, row.q
    say(q.title, nil, App.fonts.big)
    say(client(q) and T("quest.for", ("*"):rep(q.stars), client(q)) or ("*"):rep(q.stars), { 0.8, 0.9, 1 })
    if s.state == "wanting" then
      part(T("quest.needed"), Union().needs(q))
    else
      say(q.about)
      local out = {}
      if q.points > 0 then out[#out + 1] = T("points", q.points) end
      if q.money > 0 then out[#out + 1] = T("bit", q.money) end
      local items = q.items or { { id = q.item } }
      if #out > 0 or items[1] and items[1].id then part(T("quest.reward"), table.concat(out, ", ")) end
      for _, r in ipairs(items) do
        if r.id then yy = yy + Icons.line(r.id, dx, yy, nil, nil, r.n) end
      end
      if s.state == "active" then
        local steps, coming = Union().steps(App.state, q)
        if coming then part(T("quest.next"), coming) end
        if #steps > 0 then part(T("quest.sofar"), table.concat(steps, "\n")) end
        if s.ready and not self.counter then part(T("quest.isready"), T("quest.report")) end
      end
    end
  else
    say(self.counter and T("quest.nomoment") or T("quest.noaccepted"), nil, App.fonts.normal)
  end
  if yy <= y + h - 18 then G.text(T("quest.count", n, all), dx, y + h - 18, { 0.8, 0.9, 1 }, small) end
end

return P
