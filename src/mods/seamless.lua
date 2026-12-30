-- Mod "seamless": places that lie beside each other are one world. Only the field looks at content.seamless, see
-- src/seamless.lua.
return function(add)
  add.set(add.content, "seamless", require("data.mods.seamless." .. add.content.game.id))
  -- each time the player can walk: a talk or a scene may have changed who stands where
  add.hook("place", function(_, _, field) field:surround() end)
end
