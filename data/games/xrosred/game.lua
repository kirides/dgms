-- Digimon Story: Super Xros Wars Red (Japan): Blue with other scripts, and so another story. All other files are the same.
local out = {}
for k, v in pairs(require("data.games.xrosblue.game")) do
  out[k] = v
end
out.id = "xrosred"
out.title = "Digimon Story: Super Xros Wars Red"
out.tint = { 0.80, 0.20, 0.20 }
out.codes = { "TLTJ" }
out.scripts = "DXW_TL_SCRIPT_ROM"
out.edition = 1
return out
