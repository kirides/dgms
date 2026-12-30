-- "Wild Digimon on the Map": they are seen walking about, and touching one begins the battle; none comes by chance any
-- more. What is done with this: src/mods/roaming.lua. Lengths in px of the map, times in field steps (60 a second).
return {
  id = "roaming",
  game = { "dwds", "dawn", "dusk", "lostevo" },
  run = "src.mods.roaming",
  options = { { id = "shown", choices = { "strongest", "weakest", "random" } } }, -- who of a group is seen

  -- How many there are: one for so many cells of 8 x 8 px one can walk on, but not more than `most`
  room = 140,
  most = 6,
  apart = 56, -- from one to the next
  away = 104, -- from the player when they appear; `near` in a small room, where nothing is that far
  near = 64,
  back = { 480, 960 }, -- so long until another one comes, out of sight, for one that is gone
  patient = 5, -- seconds more until it may come in sight, where nothing else is left

  walk = 0.75, -- px a step while they stroll; the player has 2
  stroll = { 24, 88 }, -- how far they go
  rest = { 50, 200 }, -- and how long they stand between that

  -- What they notice: 96 px are about four and a half metres, a tamer is some 30 px high. angle: degrees to each side of
  -- where they look
  sight = 96,
  angle = 50,
  startle = 30, -- they stand still under their "!" first
  chase = 300,
  speed = 1.85, -- just below that of the player, in every direction
  calm = 180, -- after it they notice nobody for a while; so do all of them after a battle

  touch = { x = 6, y = 10, most = 14 }, -- half the player's box, and how much of a large one counts to each side
  behind = 60, -- degrees to each side of straight behind: touched there, one is taken by surprise
  flee = 72, -- with a Repel at work they keep that far away
}
