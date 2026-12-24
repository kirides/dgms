-- Signs of the commands of the main page, around 0, 0 and about 16 px large, in the colour that is set. dark: the
-- colour of what is cut out. require("src.ui.look.signs")(dark).items() draws the one of "menu.items".
local lg = love and love.graphics
local TAU = 2 * math.pi
return function(dark)
  local glyph = {}
  function glyph.digimon()
    lg.circle("fill", 0, 1.5, 6)
    lg.polygon("fill", -6, 1, -6.5, -7, -1, -4)
    lg.polygon("fill", 6, 1, 6.5, -7, 1, -4)
    lg.setColor(dark)
    lg.circle("fill", -2.3, 1, 1.2)
    lg.circle("fill", 2.3, 1, 1.2)
    lg.setLineWidth(0.9)
    lg.line(-2, 4.5, 2, 4.5)
  end
  function glyph.items()
    lg.rectangle("fill", -7, -3, 14, 9, 1.5, 1.5)
    lg.setLineWidth(1.6)
    lg.line(-3, -3, -3, -6, 3, -6, 3, -3)
    lg.setColor(dark)
    lg.rectangle("fill", -7, 0.5, 14, 0.9)
    lg.rectangle("fill", -1.5, -0.4, 3, 2.8)
  end
  function glyph.equip()
    lg.push()
    lg.rotate(math.pi / 4)
    lg.polygon("fill", -1.7, 2, -1.7, -7, 0, -9, 1.7, -7, 1.7, 2)
    lg.rectangle("fill", -4.5, 2.6, 9, 1.8)
    lg.rectangle("fill", -1, 4.4, 2, 4)
    lg.pop()
  end
  function glyph.quests()
    lg.rectangle("fill", -7.5, -6, 15, 9.5, 2, 2)
    lg.polygon("fill", -4, 3, 1, 3, -4, 7.5)
    lg.setColor(dark)
    for i = -1, 1 do
      lg.circle("fill", i * 3.8, -1.2, 1.1)
    end
  end
  function glyph.digifarm()
    lg.polygon("fill", -8, 0, 0, -7.5, 8, 0)
    lg.rectangle("fill", -5.5, 0, 11, 6.5)
    lg.setColor(dark)
    lg.rectangle("fill", -1.6, 2, 3.2, 4.5)
  end
  function glyph.digidex()
    lg.polygon("fill", -8, -5, -0.6, -3.5, -0.6, 6.5, -8, 5)
    lg.polygon("fill", 8, -5, 0.6, -3.5, 0.6, 6.5, 8, 5)
  end
  function glyph.system()
    for i = 0, 7 do
      lg.push()
      lg.rotate(i * TAU / 8)
      lg.rectangle("fill", -1.5, -8, 3, 4)
      lg.pop()
    end
    lg.circle("fill", 0, 0, 5.8)
    lg.setColor(dark)
    lg.circle("fill", 0, 0, 2.4)
  end
  function glyph.save()
    lg.polygon("fill", -6.5, -6.5, 4, -6.5, 6.5, -4, 6.5, 6.5, -6.5, 6.5)
    lg.setColor(dark)
    lg.rectangle("fill", -3.5, -6.5, 6, 4)
    lg.rectangle("fill", -4, 1, 8, 5.5)
  end
  return glyph
end
