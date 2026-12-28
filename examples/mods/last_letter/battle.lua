-- What fights are made of: ink against paper.
local mod = ...

-- Effects -------------------------------------------------------------------------------------------------------------

-- Cannot see well: does less and sometimes nothing at all. Adds up to three blots.
mod.status({
  id = "blotted",
  name = { en = "Blotted", de = "Bekleckst" },
  message = { en = "{1} is covered in ink!", de = "{1} ist voller Tinte!" },
  turns = 3,
  stacks = 3,
  stops = 10,
  stats = { attack = "-8%", spirit = "-8%" },
})

mod.status({
  id = "sealed",
  name = { en = "Sealed", de = "Versiegelt" },
  kind = "buff",
  turns = 3,
  takes = -25,
})

-- Skills --------------------------------------------------------------------------------------------------------------

mod.skill({
  id = "express",
  name = { en = "Express", de = "Eilpost" },
  text = { en = "Three letters, thrown fast.", de = "Drei Briefe, schnell geworfen." },
  element = "Wind",
  power = 34,
  mp = 6,
  reach = 2,
  look = "Tiny Twister",
})

mod.skill({
  id = "wax_seal",
  name = { en = "Wax Seal", de = "Wachssiegel" },
  text = { en = "Shields the team and wipes ink off.", de = "Schützt das Team und wischt Tinte ab." },
  kind = "support",
  target = "team",
  reach = "all",
  mp = 18,
  gives = { "sealed" },
  cures = { "blotted" },
})

mod.skill({
  id = "ink_shot",
  name = { en = "Ink Shot", de = "Tintenspritzer" },
  text = { en = "Leaves a blot, sometimes.", de = "Hinterlässt manchmal einen Klecks." },
  element = "Water",
  power = 30,
  mp = 8,
  gives = { { "blotted", chance = 35 } },
  look = "Water Shot",
})

-- The last boss: dips its quill for a turn, writes twice across the whole page, and has to dip again
mod.skill({
  id = "crossed_out",
  name = { en = "Crossed Out", de = "Durchgestrichen" },
  text = { en = "A thick line through everything.", de = "Ein dicker Strich durch alles." },
  element = "Dark",
  power = 48,
  mp = 40,
  reach = "all",
  rounds = { charge = 1, times = 2, rest = 1, grows = 15 },
  gives = { { "blotted", chance = 40 } },
  look = "DarknessWave",
})

-- Items ---------------------------------------------------------------------------------------------------------------

local function icon(file) return { file = file, width = 16, height = 16 } end

mod.item({
  id = "scrap",
  name = { en = "Paper Scrap", de = "Papierfetzen" },
  text = { en = '"Dear" is all that can be read.', de = 'Nur "Liebe" ist zu lesen.' },
  effect = "none",
  sell = 40,
  icon = icon("scrap.png"),
})

mod.item({
  id = "letter",
  name = { en = "Blank Letter", de = "Leerer Brief" },
  text = { en = "Pieced together, but the ink is gone.", de = "Zusammengesetzt, aber die Tinte fehlt." },
  kind = "key",
  icon = icon("letter.png"),
})

mod.item({
  id = "mail_bag",
  name = { en = "Mail Bag", de = "Posttasche" },
  text = { en = "A small courier grows up with it.", de = "Damit wird ein kleiner Bote groß." },
  kind = "key",
  icon = icon("bag.png"),
})

mod.item({
  id = "blotting_paper",
  name = { en = "BlottngPaper", de = "Löschpapier" },
  text = { en = "Restores 200 HP and takes ink away.", de = "Gibt 200 HP und nimmt Tinte weg." },
  effect = "hp",
  value = 200,
  price = 300,
  cures = { "blotted" },
  icon = icon("scrap.png"),
})
mod.sell({ item = "blotting_paper" })

mod.equipment({
  id = "courier_cap",
  slot = "armor",
  name = { en = "Courier Cap", de = "Botenmütze" },
  text = { en = "The brim keeps ink out of the eyes.", de = "Der Schirm hält Tinte aus den Augen." },
  level = 30,
  stats = { defense = 45, speed = 20 },
  guards = { blotted = 75 },
})
