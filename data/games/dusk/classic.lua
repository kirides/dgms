-- Digimon World Dusk: the purple twins of Dawn's parts, each one number further. *Not compared with the running game.*
local dawn = require("data.games.dawn.classic")
local function twin(t, keep)
  local out = {}
  for k, v in pairs(t) do out[k] = keep and keep[k] and v or type(v) == "number" and v + 1 or v end
  return out
end
local out = {}
for k, v in pairs(dawn) do out[k] = v end
for _, k in ipairs({ "title", "confirm", "back", "moveBack", "next" }) do out[k] = { dawn[k][1] + 1, dawn[k][2], dawn[k][3] } end
out.menu = {}
for k, v in pairs(dawn.menu) do out.menu[k] = type(k) == "number" and { id = v.id, sprite = v.sprite + 1 } or v end
for _, k in ipairs({ "cursor", "up", "down", "actorCard", "foeCard", "actorFrame", "miss", "critical" }) do out[k] = dawn[k] + 1 end
out.digits = twin(dawn.digits)
out.orderCard = twin(dawn.orderCard)
out.placeCard = { party = dawn.placeCard.party + 1, enemy = twin(dawn.placeCard.enemy) }
out.scan = { frame = "bt_scanbg", colours = "bt_scanbg_m", sprite = 160, sight = 1008 }
local w = dawn.windows
out.windows = { skills = { w.skills[1] + 1, w.skills[2] }, items = { w.items[1] + 1, w.items[2] }, side = w.side + 1, note = { w.note[1] + 1, w.note[2], w.note[3], w.note[4], w.note[5] } }
out.panels = {}
for k, v in pairs(dawn.panels) do out.panels[k] = v end
out.colours = { bt_me_bak = "bt_me_bak_m", bt_hlp_pn = "bt_hlp_pn_m", bt_ndm_pn = "bt_ndm_pn_m",
  bt_exp_pn00 = "bt_exp_pn00_m", bt_exp_pn01 = "bt_exp_pn01_m", bt_lvup_pn = "bt_exp_pn01_m" }
out.box = { fill = { 0.22, 0.05, 0.78 }, line = { 0.7, 0.5, 1 } }
out.text = { box = { { 1, 1, 1 }, { 0.12, 0.02, 0.4 } }, info = dawn.text.info, label = dawn.text.label, card = dawn.text.card }
return out
