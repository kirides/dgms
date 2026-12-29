-- The battle screens of Digimon World Dusk: those of Dawn with the purple parts. *Not compared with the running game.*
local out = require("data.games.dawn.classic")(require("data.games.dusk.sprites"))
out.scan.colours = "bt_scanbg_m"
out.colours = {
  bt_me_bak = "bt_me_bak_m",
  bt_hlp_pn = "bt_hlp_pn_m",
  bt_ndm_pn = "bt_ndm_pn_m",
  bt_exp_pn00 = "bt_exp_pn00_m",
  bt_exp_pn01 = "bt_exp_pn01_m",
  bt_lvup_pn = "bt_exp_pn01_m",
  b_win02 = "b_win02_m",
  b_win02a = "b_win02_m",
}
out.box = { fill = { 0.22, 0.05, 0.78 }, line = { 0.7, 0.5, 1 } }
out.text.box = { { 1, 1, 1 }, { 0.12, 0.02, 0.4 } }
return out
