-- Mod "restoration": how Bug Plates are repaired in Lost Evolution. content.restoration (src/rom/lerestore.lua) is what
-- the bag and the small game look at. A number that another mod has put there is multiplied, not replaced.
return function(add)
  local r = add.content.restoration
  if not r then return end
  if add.option("bag") then add.set(r, "bag", true) end
  local how = add.option("how")
  if how == "click" then
    add.set(r, "instant", true)
  elseif how == "time" then
    add.set(r, "times", r.times * add.mod.times)
  end
end
