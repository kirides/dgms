-- Menu page with the favours Digimon ask for; same form as the pages in src/ui/bag.lua. The rules are in
-- src/quests.lua.
local T = require("src.lang").text
local G = require("src.gfx")
local Skin = require("src.ui.skin")
local App = require("src.app")
local Quests = require("src.quests")
local List = require("src.ui.list")
local Icons = require("src.ui.icons")
local ModQuests = require("src.ui.modquests")

local Log = {}
Log.__index = Log
local TITLES = { active = "quest.active", known = "quest.known", unknown = "quest.unknown", done = "quest.done" }

function Log.new() return setmetatable({ list = List.new(nil, true) }, Log) end

function Log:refresh()
  local rows, last = {}, nil
  for _, q in ipairs(App.content.quests and Quests.list(App.state, App.content) or {}) do
    if q.state ~= last then
      rows[#rows + 1], last = { title = T(TITLES[q.state]) }, q.state
    end
    rows[#rows + 1] = {
      label = q.state == "unknown" and "???" or q.quest.title,
      right = q.ready and T("quest.ready") or q.locked and T("quest.rank", q.locked),
      dim = q.state == "unknown" or q.state == "done",
      q = q,
    }
  end
  ModQuests.rows(rows)
  self.list:set(rows)
end

function Log:pressed(a)
  if a == "up" or a == "down" then self.list:move(a == "up" and -1 or 1) end
  return a == "up" or a == "down" or a == "primary"
end

function Log:pointer(x, y) self.list:click(x, y) end

function Log:draw(x, y, w, h)
  local lw = math.min(250, math.floor(w * 0.42))
  self.list:draw(x, y, lw, h)
  local row, dx = self.list:current(), x + lw + 21
  if not row then
    G.text(T("quest.none"), x + 10, y + 8, nil, App.fonts.normal)
    return
  end
  Skin.card("green", dx - 9, y, x + w - dx + 9, h)
  local small, dw = App.fonts.small, x + w - dx - 9
  local yy = y + 7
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
  if row.ours then return ModQuests.tell(row, say, part) end
  local q, s = row.q.quest, row.q
  say(s.state == "unknown" and "???" or q.title, nil, App.fonts.big)
  if s.locked then return say(T("quest.needrank", s.locked)) end
  if s.state ~= "unknown" then say(q.text) end
  part(T("quest.when"), q.conditions)
  if s.state ~= "unknown" then
    local r, out = q.reward, {}
    if r.points > 0 then out[#out + 1] = T("points", r.points) end
    if r.money > 0 then out[#out + 1] = T("bit", r.money) end
    if r.friendship > 0 then out[#out + 1] = T("quest.friendship", r.friendship) end
    if #out > 0 or r.item then part(T("quest.reward"), table.concat(out, ", ")) end
    if r.item then yy = yy + Icons.line(r.item, dx, yy) end
  end
  if s.ready then part(T("quest.isready"), T("quest.tell")) end
end

return Log
