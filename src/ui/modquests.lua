-- Quests of mods (src/modding/stories.lua) on the quest pages of the games: their rows, and what is said about one
local T = require("src.lang").text
local App = require("src.app")
local Manifest = require("src.modding.manifest")
local Mods = require("src.mods")
local Stories = require("src.modding.stories")
local M = {}

-- Puts them behind the rows that are there, under a title of their own
function M.rows(rows)
  local list = Stories.quests(App.state, App.content)
  if #list > 0 then rows[#rows + 1] = { title = T("modquest.title") } end
  for _, q in ipairs(list) do
    rows[#rows + 1] = {
      label = Manifest.words(q.quest.title),
      right = q.state == "ready" and T("quest.ready") or nil,
      dim = q.state == "done",
      ours = q,
    }
  end
end

-- say(text, color, font) and part(title, text) as the page has them
function M.tell(row, say, part)
  local q, mod = row.ours, Mods.find(row.ours.quest.mod)
  say(row.label, nil, App.fonts.big)
  say(T("modquest.from", mod and Mods.title(mod) or q.quest.mod), { 0.8, 0.9, 1 })
  say(Manifest.words(q.quest.text))
  part(T("modquest.goals"), table.concat(q.steps, "\n"))
  if #q.reward > 0 then part(T("quest.reward"), table.concat(q.reward, ", ")) end
  if q.state == "done" then part(T("quest.done"), "") end
end

return M
