-- The values of a Digimon and what would become of them, on the upper screen of the DigiLab's pages in px of the
-- original: what rises and what falls has another colour. Numbers: `forms.compare` of data/games/lostevo/digilab.lua.
local App = require("src.app")
local St = require("src.state")
local Two = require("src.ui.twoscreens")
local Page = require("src.ui.page")
local C = {}
-- Texts of `view` and the values
local ROWS =
  { { 41, "hp" }, { 42, "sp" }, { 16, "atk" }, { 17, "def" }, { 18, "spd" }, { 19, "degree" }, { 20, "aptitude" } }

-- new: its values then, with `degreeMost` if that changes too; those that are not in it are not shown
function C.rows(m, new)
  local old, out = St.baseStats(App.content, m), {}
  local most = m.degreeMost or App.content.game.evolve.degrees
  for _, r in ipairs(ROWS) do
    local k = r[2]
    if new[k] then
      out[#out + 1] = {
        text = r[1],
        now = old[k] or m[k] or 0,
        new = new[k],
        of = k == "degree" and { most, new.degreeMost or most } or nil,
      }
    end
  end
  return out
end

function C.draw(rows, t)
  local c, inks = App.content.game.lab.menu.forms.compare, Page.inks
  for i, r in ipairs(rows) do
    local y = c.y + 16 * (i - 1)
    Two.text(0, Page.text("view", r.text), { x = c.label, y = y, w = 56, ink = inks.value })
    Two.sprite(c.arrow.sprite, 0, t, c.arrow.x, y)
    local inksOf = { inks.plain, r.new > r.now and inks.higher or r.new < r.now and inks.lower or inks.plain }
    for k, n in ipairs({ r.now, r.new }) do
      Page.places(n, c.values[k], y, inksOf[k], r.of and r.of[k])
    end
  end
end

return C
