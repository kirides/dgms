-- Farm screen: the picture fills the left side, the panel with the choices is on the right.
return {
  panel = 224,                     -- width of the panel, at most 46% of the view
  view = { w = 160, h = 216, least = 116 },     -- so many map pixels are always in view beside the panel; least: the width that stays when a low picture gets larger
  header = 46,                     -- height the header takes at the top
  ring = { w = 13, h = 6, up = 0 }, foot = { w = 22, h = 10, up = 9 },      -- the ring under a Digimon and the one where goods stand
  empty = { 0.35, 0.8, 1 },        -- marks of the places where goods can stand
  character = 30,                  -- height of a Digimon without a field sprite, in map pixels
  ground = { 0.10, 0.16, 0.14 },   -- around the picture
}
