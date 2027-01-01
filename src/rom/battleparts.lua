-- What the classic battle screens are made of (game.classic names the parts): panels are whole pictures of a screen in
-- dat/bg (NCGR tiles, NCLR colours, NSCR screen), fonts are in dat/font; the buttons and cards are menu sprites
-- (content.menuSprite).
local nitro = require("src.rom.nitro")
local font = require("src.rom.font")
local Native = require("src.native")
local Cache = require("src.cache")
local Fold = require("src.fold")
local KEPT = 40 -- panels, 192 KB each, as in src/rom/shared.lua
local M = {}

-- file(path under dat/) returns the unpacked file or nil. Returns { panel(name, colours, swap, tiles), font(name) }, a
-- font with its own colours as .palette; nil when missing.
function M.new(file, charset)
  local panels, fonts = Cache.new(KEPT), {}
  return {
    -- colours, tiles: names of the files with these, where they differ from the name of the screen; swap: { [colour] =
    -- colour of the same table to take instead }; cols, rows: tiles of a screen of another size than 32 x 32
    panel = function(name, colours, swap, tiles, cols, rows)
      local key, other = name .. ":" .. (colours or name) .. ":" .. (tiles or name) .. ":" .. (cols or 32), {}
      for a, b in pairs(swap or {}) do
        other[#other + 1] = a .. ">" .. b
      end
      table.sort(other)
      key = key .. ":" .. table.concat(other, ",")
      local had = panels:get(key)
      if had == nil then
        local c, p, s =
          file("bg/" .. (tiles or name) .. ".NCGR"),
          file("bg/" .. (colours or name) .. ".NCLR"),
          file("bg/" .. name .. ".NSCR")
        Native.pause()
        had = panels:put(
          key,
          c and p and s and Fold.add(nitro.screen(c, p, s, cols or 32, rows or 32, swap and { swap = swap })) or false
        )
      end
      return had or nil
    end,
    font = function(name)
      if fonts[name] == nil then
        local s = file("font/" .. name .. ".ntt")
        Native.pause()
        local f = s and font.load(s, charset) or false
        Native.pause()
        local p = s and file("font/" .. name .. ".ntp")
        if p then f.palette = font.palette(p) end
        fonts[name] = f -- complete: in a task others go on in between
      end
      return fonts[name] or nil
    end,
  }
end

return M
