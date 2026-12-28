-- A resource pack: other pictures and models for what is in the game already. There is no main.lua, nothing here runs.
return {
  digimon = {
    Betamon = {
      -- On the map: 4 lines are down, left, up, right; the first picture of a line stands, the line is the walk.
      walker = { file = "map.png", width = 18, height = 27, ticks = 8, feet = { 9, 22 }, body = { 14, 8 } },
      -- In battle. body: how large it is while it stands, from its feet up; the rest is room for its movements.
      picture = {
        file = "battle.png",
        width = 53,
        height = 66,
        feet = { 29, 61 },
        body = { 36, 59 },
        animations = {
          stand = { 1, 2, 3, 4, ticks = 18 },
          attack = { 5, 6, 7, 8, ticks = 12 },
          hurt = { 9, 10, 11, 12, ticks = 9 },
        },
      },
      -- The same in 3D: scale is how many px of the battle sheet one unit of the model is high. Without 3D the sheet is shown.
      model = {
        file = "robot.glb",
        scale = 34.06,
        turn = -40,
        tilt = 10,
        animations = { stand = "idle", attack = "punch", hurt = "ouch" },
      },
      face = { file = "face.png", width = 24, height = 24 },
    },
  },
}
