-- The Digimon, digivolutions and skills of Digimon World Dawn and Dusk in Digimon World DS. Numbers of Dawn and Dusk
-- are the same in both, so either ROM will do. What is done with this: src/mods/dawndusk.lua.
return {
  id = "dawndusk",
  game = "dwds",
  from = { "dawn", "dusk" }, -- one of these has to be imported
  run = "src.mods.dawndusk",
  options = {
    { id = "lines", on = false }, -- the lines of Dawn and Dusk replace those of World DS
    { id = "wild", on = true }, -- Digimon that nothing digivolves into live in the wild
  },
  species = require("data.mods.dawndusk.species"),
  skills = require("data.mods.dawndusk.skills"),
  balance = require("data.mods.dawndusk.balance"),

  -- Bosses of World DS whose species only this mod brings, so that they can digivolve like it (src/grown.lua): number in
  -- World DS = number in Dawn and Dusk
  bosses = {
    [216] = 291, -- SkullGreymon
    [219] = 301, -- ShogunGekomon
    [221] = 337, -- Kimeramon
    [224] = 360, -- Lucemon Chaos Mode
    [344] = 435, -- Armageddemon
    [356] = 484, -- Lilithmon
  },

  -- From here on species and items have the numbers of Dawn and Dusk, only areas are those of World DS.

  -- What only two Digimon together become there (DNA digivolution). World DS has none, so the first one digivolves on
  -- the same conditions and needs the other among one's own: { from, to, with }
  joined = {
    { 177, 360, 171 }, -- Angemon to Lucemon Chaos Mode, with Devimon
    { 263, 363, 255 }, -- Nanimon to Vademon, with Red Vegiemon
    { 264, 366, 168 }, -- Golemon to Big Mamemon, with Mekanorimon
    { 177, 392, 195 }, -- Angemon to Shakkoumon, with Ankylomon
    { 195, 392, 177 }, -- and the other way round
    { 430, 435, 327 }, -- Diaboromon to Armageddemon, with Infermon
    { 311, 445, 312 }, -- Garudamon to Anubismon, with Blossomon
    { 474, 458, 349 }, -- Moon=Millenniummon to ZeedMillenniummon, with Gigadramon
    { 384, 470, 341 }, -- Magnamon to Susanoomon, with SuperStarmon
    { 302, 472, 354 }, -- Angewomon to Magnadramon, with Lilamon
    { 337, 473, 414 }, -- Kimeramon to Millenniummon, with Machinedramon
    { 477, 488, 418 }, -- ShineGreymon to Burst Mode, with Imperialdramon Fighter Mode
    { 477, 489, 453 }, -- ShineGreymon to Ruin Mode, with Darkdramon
    { 478, 490, 439 }, -- MirageGaogamon to Burst Mode, with PrinceMamemon
    { 480, 491, 463 }, -- Ravemon to Burst Mode, with Valkyrimon
    { 451, 495, 452 }, -- Beelzemon to Blast Mode, with BanchoLeomon
    { 411, 496, 440 }, -- Rosemon to Burst Mode, with Ophanimon
    { 373, 498, 307 }, -- Knightmon to Minervamon, with BlackWereGarurumon
    { 372, 499, 448 }, -- GrapLeomon to Duftmon, with SlashAngemon
    { 452, 500, 453 }, -- BanchoLeomon to Chaosmon, with Darkdramon
    { 453, 500, 452 }, -- and the other way round
  },

  -- DigiEggs for armor digivolution, there = here. Those of Love and Honesty can't be had in World DS; two others stand
  -- for them that the same Digimon does not use otherwise.
  items = {
    [289] = 480, -- Love: Light
    [290] = 435, -- Miracle
    [291] = 454, -- Purity: Sincerity
    [292] = 444, -- Honesty: Friendship
    [293] = 480, -- Light
    [294] = 482, -- Kindness
    [295] = 481, -- Courage
    [296] = 444, -- Friendship
  },

  -- Where those live that nothing digivolves into. rate: out of 10000 battles; step: only groups with this one
  wild = {
    { species = 83, rate = 400, step = 400, areas = { 1, 2 } }, -- Wanyamon
    { species = 85, rate = 400, step = 400, areas = { 1, 2 } }, -- Botamon
    { species = 65, rate = 400, step = 400, areas = { 3, 4, 5 } }, -- Chicchimon
    { species = 80, rate = 400, step = 400, areas = { 3, 4, 5 } }, -- Kokomon
    { species = 152, rate = 400, step = 400, areas = { 6, 7, 8 } }, -- Solarmon
    { species = 154, rate = 400, step = 400, areas = { 6, 7, 8 } }, -- Kokuwamon
    { species = 79, rate = 300, step = 400, areas = { 9, 10, 11 } }, -- Gummymon
    { species = 82, rate = 300, step = 400, areas = { 9, 10, 11 } }, -- Minomon
    { species = 84, rate = 300, step = 400, areas = { 9, 10, 11 } }, -- Budmon
    { species = 78, rate = 400, step = 400, areas = { 13, 14, 15, 16, 17, 18 } }, -- Gigimon
    { species = 86, rate = 400, step = 400, areas = { 13, 14, 15, 16, 17, 18 } }, -- Sunmon
    { species = 81, rate = 400, step = 400, areas = { 19, 20, 21 } }, -- Tsumemon
    { species = 87, rate = 400, step = 400, areas = { 19, 20, 21 } }, -- Moonmon
    { species = 131, rate = 400, step = 400, areas = { 22, 23, 24 } }, -- Syakomon
    { species = 130, rate = 400, step = 400, areas = { 25, 26, 27 } }, -- Snow Goblimon
  },
}
