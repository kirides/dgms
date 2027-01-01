-- Farm screen: the picture fills the left side, the panel with the choices is on the right.
return {
  panel = 224, -- width of the panel, at most 46% of the view
  -- so many map pixels are always in view beside the panel; least: the width that stays when a low picture gets larger
  view = { w = 160, h = 216, least = 116 },
  header = 46, -- height the header takes at the top
  ring = { w = 13, h = 6, up = 0 },
  foot = { w = 22, h = 10, up = 9 }, -- the ring under a Digimon and the one where goods stand
  empty = { 0.35, 0.8, 1 }, -- marks of the places where goods can stand
  character = 30, -- height of a Digimon without a field sprite, in map pixels
  -- the tool of a training in the hand: px of the picture it waits above the feet of a Digimon; part of the way it flies
  -- in a tick, from how near on it sticks to the mouse; how near to a border it moves the picture, by how much a tick.
  -- fresh, tired: the lines of the bar for the stress, colours from 0 to 31
  tool = {
    above = 32,
    speed = 0.12,
    near = 8,
    border = 24,
    scroll = 2,
    fresh = { { 5, 31, 19 }, { 31, 30, 30 }, { 21, 31, 26 }, { 5, 31, 19 } },
    tired = { { 31, 10, 0 }, { 31, 20, 0 }, { 31, 15, 0 }, { 31, 10, 0 } },
  },
  ground = { 0.10, 0.16, 0.14 }, -- around the picture
}
