-- Who stands where, asks for what and fights when. What the player has done so far is asked for in `needs`: flags of
-- the game's story (mod.flags), and quests and bosses of this mod.
local mod = ...
local F, here = mod.flags, mod.games.lostevo
local STRENGTH = mod.option("bosses") == "hard" and 1.6 or 1

local COAST, FOREST, JUNGLE, DEEP_JUNGLE, GLACIER = 2020, 2063, 2202, 2205, 2391 -- places

-- Finn, who walks along the coast -------------------------------------------------------------------------------------
-- One person for the player, but one entry for each thing he says: exactly one of them is there at a time. A quest
-- giver with stays = false goes when the quest is done, and the next Finn takes the spot.

local function finn(more)
  local who = {
    place = COAST,
    x = 200,
    y = 330,
    facing = "down",
    look = here.npc_sprite(302), -- tools/modlists.lua draws all of them with their numbers
    face = here.npc_portrait(1908),
    name = "Finn",
    stays = false,
  }
  for k, v in pairs(more or {}) do
    who[k] = v
  end
  return who
end

-- Between two chapters: `after` is done, `flag` is not there yet
local function waits(after, flag, words)
  mod.npc(finn({ needs = { { quest = after }, { flag = flag, is = false } }, words = words }))
end

-- 1 Washed Ashore -----------------------------------------------------------------------------------------------------

mod.quest({
  id = "ashore",
  title = { en = "1 Washed Ashore", de = "1 Angespült" },
  text = {
    en = "The Digimon of Packet Coast collect pieces of a picture that the sea brings.",
    de = "Die Digimon von Packet Coast sammeln Stücke eines Bilds, die das Meer bringt.",
  },
  giver = finn(),
  needs = { { flag = F.QUESTS_OPEN } },
  goals = { { bring = "piece", count = 3 } },
  reward = { money = 600, points = 5, items = { "bottle", { "Medicine", count = 3 } } },
  words = {
    ask = {
      en = "I pick up what the sea brings. Today it was a bottle, and bits of a picture. Help me find the rest?",
      de = "Ich sammle, was das Meer bringt. Heute eine Flasche, und Teile von einem Bild. Hilfst du mir suchen?",
    },
    accept = {
      en = "The Digimon here swap them like cards. Three pieces should do.",
      de = "Die Digimon hier tauschen sie wie Karten. Drei Stücke sollten reichen.",
    },
    busy = { en = "Blue ones are the best.", de = "Die blauen sind die besten." },
    done = {
      en = "An island! I know every map, and it is on none of them. Take the bottle. It wants to be answered.",
      de = "Eine Insel! Ich kenne jede Karte, und sie ist auf keiner. Nimm die Flasche. Sie will eine Antwort.",
    },
  },
})

waits("ashore", F.HOLE_FOUND, {
  { en = "Wet footprints lead inland. Very small ones.", de = "Nasse Spuren führen ins Land. Sehr kleine." },
  {
    en = "They end in Chip Forest. When you have a look around there, look down, too.",
    de = "Sie enden in Chip Forest. Wenn du dich dort umsiehst, schau auch nach unten.",
  },
})

-- 2 The Stranded One --------------------------------------------------------------------------------------------------
-- A quest inside a quest: whoever left the footprints needs help, too.

mod.quest({
  id = "stranded",
  title = { en = "2 The Stranded One", de = "2 Gestrandet" },
  text = {
    en = "Somebody walked from the sea into Chip Forest.",
    de = "Jemand ist vom Meer nach Chip Forest gelaufen.",
  },
  giver = finn(),
  needs = { { quest = "ashore" }, { flag = F.HOLE_FOUND } },
  goals = {
    { quest = "hidden", text = { en = "Follow the footprints", de = "Folge den Spuren" } },
  },
  reward = { money = 1200, points = 10, items = { { "sea_salt", count = 3 } } },
  words = {
    ask = {
      en = "The footprints are still wet, after days. Who walks through a forest and never gets dry?",
      de = "Die Spuren sind noch nass, nach Tagen. Wer läuft durch einen Wald und wird nicht trocken?",
    },
    accept = { en = "Chip Forest, in the upper left corner.", de = "Chip Forest, in der Ecke oben links." },
    busy = { en = "Follow the puddles.", de = "Immer den Pfützen nach." },
    done = {
      en = "So you wrote the letter! And that island is your home. Was? What do you mean, was?",
      de = "Du hast also den Brief geschrieben! Und die Insel ist dein Zuhause. War? Was heißt hier: war?",
    },
  },
})

mod.quest({
  id = "hidden",
  title = { en = "Driftmon Is Hiding", de = "Driftmon versteckt sich" },
  text = {
    en = "Pink crumbs lie all over the lower end of the forest.",
    de = "Am unteren Ende des Waldes liegen überall rosa Krümel.",
  },
  giver = { place = FOREST, x = 110, y = 100, facing = "right", look = "driftmon", stays = false },
  needs = { { accepted = "stranded" } },
  goals = { { boss = "crumbs", text = { en = "Sweep up the Crumbmon", de = "Kehr die Crumbmon zusammen" } } },
  reward = { digimon = { "driftmon", level = 14 } },
  words = {
    ask = {
      en = "Not so loud! They rub out everything. First my reef, then the sea around it. Now they are here!",
      de = "Nicht so laut! Die radieren alles aus. Erst mein Riff, dann das Meer darum. Jetzt sind sie hier!",
    },
    accept = { en = "Down there. I guard the bottle.", de = "Da unten. Ich bewache die Flasche." },
    busy = { en = "I am a bottle. Just a bottle.", de = "Ich bin eine Flasche. Nur eine Flasche." },
    done = {
      en = "You read my message? Then somebody was there! May I drift along with you?",
      de = "Du hast meine Post gelesen? Dann war ja doch wer da! Darf ich mit dir treiben?",
    },
  },
})

mod.boss({
  id = "crumbs",
  members = {
    { "crumbmon", level = 14, strength = STRENGTH, place = 2 },
    { "crumbmon", level = 16, strength = 1.4 * STRENGTH, place = 3 },
    { "crumbmon", level = 14, strength = STRENGTH, place = 4 },
  },
  look = "crumbmon",
  place = FOREST,
  x = 100,
  y = 300,
  distance = 8,
  needs = { { accepted = "hidden" } },
  reward = { money = 300, items = { { "piece", count = 2 } } },
  words = {
    hello = { en = "Rub. Rub. What is this? Is it on a list?", de = "Rubbel. Was ist das? Steht das auf einer Liste?" },
    won = { en = "Not on the list... tell the big one...", de = "Nicht auf der Liste ... dem Großen sagen ..." },
  },
})

waits("stranded", F.REGISTER_JUNGLE_CLEARED, {
  {
    en = "A place that nobody remembers gets wiped away. That is what the crumbs do, says Driftmon.",
    de = "Ein Ort, an den sich keiner erinnert, wird ausgewischt. Das machen die Krümel, sagt Driftmon.",
  },
  {
    en = "But some went away from there long ago, to Register Jungle. When it is safe there, we ask them.",
    de = "Aber manche sind vor langer Zeit weggezogen, nach Register Jungle. Wenn es da sicher ist, fragen wir sie.",
  },
})

-- 3 What Is Left ------------------------------------------------------------------------------------------------------
-- A goal with a function: all three who remember have to be asked. Who was is kept in mod.data.

local WITNESSES = {
  {
    look = "Kamemon",
    place = JUNGLE,
    x = 126,
    y = 72,
    words = {
      {
        en = "Bottle Reef? The light there was green, all day.",
        de = "Flaschenriff? Das Licht war grün, den ganzen Tag.",
      },
      { en = "Green like a glass that you look through.", de = "Grün wie Glas, durch das man schaut." },
    },
  },
  {
    look = "Lalamon",
    place = DEEP_JUNGLE,
    x = 360,
    y = 668,
    words = {
      { en = "When the wind blew, the whole reef played.", de = "Wenn der Wind blies, spielte das ganze Riff." },
      { en = "Every bottle had its own note. Mine was a G.", de = "Jede Flasche hatte ihren Ton. Meine war ein G." },
    },
  },
  {
    look = "Palmon",
    place = DEEP_JUNGLE,
    x = 88,
    y = 344,
    words = {
      { en = "It smelled of salt and warm stones.", de = "Es roch nach Salz und warmen Steinen." },
      { en = "I had forgotten that. How could I forget that?", de = "Das hatte ich vergessen. Wie konnte ich nur?" },
    },
  },
}
local function allAsked(state)
  local asked = mod.data(state).asked or {}
  for i = 1, #WITNESSES do
    if not asked[i] then return false end
  end
  return true
end

mod.quest({
  id = "left",
  title = { en = "3 What Is Left", de = "3 Was übrig ist" },
  text = {
    en = "Three in Register Jungle once lived on Bottle Reef.",
    de = "Drei in Register Jungle haben einmal auf dem Flaschenriff gewohnt.",
  },
  giver = finn(),
  needs = { { quest = "stranded" }, { flag = F.REGISTER_JUNGLE_CLEARED } },
  goals = {
    { test = allAsked, text = { en = "Ask the three who remember", de = "Frag die drei, die sich erinnern" } },
    { boss = "wiper", text = { en = "Stop the one with the bucket", de = "Halt den mit dem Eimer auf" } },
  },
  reward = { money = 3000, points = 20, items = { "picture", "life_belt" } },
  words = {
    ask = {
      en = "We have a picture with holes in it. Three in Register Jungle can fill them. Will you ask?",
      de = "Wir haben ein Bild mit Löchern. Drei in Register Jungle können sie füllen. Fragst du sie?",
    },
    accept = {
      en = "Let them tell you how it was. Nothing else keeps a place alive.",
      de = "Lass dir erzählen, wie es war. Etwas anderes hält einen Ort nicht am Leben.",
    },
    done = {
      en = "Green light, a note in G, warm stones. Look, the picture has colours again! Keep it safe.",
      de = "Grünes Licht, ein G, warme Steine. Sieh nur, das Bild hat wieder Farben! Pass gut darauf auf.",
    },
  },
})

for i, one in ipairs(WITNESSES) do
  mod.npc({
    place = one.place,
    x = one.x,
    y = one.y,
    look = one.look,
    needs = { { accepted = "left" }, { boss = "wiper", is = false } },
    talk = function(state)
      local mine = mod.data(state)
      mine.asked = mine.asked or {}
      mine.asked[i] = true
      if not allAsked(state) then return one.words end
      return {
        one.words[1],
        one.words[2],
        {
          en = "Somebody with a bucket asked, too. Near Tamer Town, up on the ledge.",
          de = "Jemand mit einem Eimer hat auch gefragt. Bei Tamer Town, oben auf dem Vorsprung.",
        },
      }
    end,
  })
end

mod.boss({
  id = "wiper",
  members = {
    { "crumbmon", level = 25, strength = 1.5 * STRENGTH, place = 2 },
    { "wipemon", strength = STRENGTH, place = 3 },
    { "crumbmon", level = 25, strength = 1.5 * STRENGTH, place = 4 },
  },
  look = "wipemon",
  place = JUNGLE,
  x = 676,
  y = 190,
  distance = 8,
  needs = { { accepted = "left" }, { test = allAsked } },
  reward = { items = { { "sea_salt", count = 2 } } },
  words = {
    hello = {
      en = "THREE MEMORIES LEFT. PLEASE HOLD STILL, THIS WILL ONLY TAKE A MOMENT.",
      de = "NOCH DREI ERINNERUNGEN. BITTE STILLHALTEN, ES DAUERT NUR EINEN MOMENT.",
    },
    won = {
      en = "BUCKET EMPTY. REPORT TO: ACCESS GLACIER.",
      de = "EIMER LEER. MELDUNG AN: ACCESS GLACIER.",
    },
  },
})

waits("left", F.BANCHO_LEOMON_BEATEN, {
  { en = "Access Glacier. White as far as one can see.", de = "Access Glacier. Weiß, so weit man sieht." },
  {
    en = "But BanchoLeomon lets nobody pass there. Prove yourself to him first, then we go for the big one.",
    de = "Aber da lässt BanchoLeomon keinen durch. Beweis dich erst bei ihm, dann holen wir uns den Großen.",
  },
})

-- 4 No Entry Found ----------------------------------------------------------------------------------------------------

mod.quest({
  id = "entry",
  title = { en = "4 No Entry Found", de = "4 Kein Eintrag" },
  text = {
    en = "Blankmon waits in Access Glacier. When it searches, the whole team has to be ready.",
    de = "Blankmon wartet in Access Glacier. Wenn es sucht, muss das ganze Team bereit sein.",
  },
  giver = finn(),
  needs = { { quest = "left" }, { flag = F.BANCHO_LEOMON_BEATEN } },
  goals = {
    { boss = "blankmon", text = { en = "Show Blankmon the picture", de = "Zeig Blankmon das Bild" } },
  },
  reward = { money = 15000, points = 60, items = { { "Full Restore", count = 3 }, { "Revive", count = 2 } } },
  words = {
    ask = {
      en = "The glacier is not made of ice. It is what is left of places. Will you go and put an end to it?",
      de = "Der Gletscher ist nicht aus Eis. Er ist, was von Orten übrig blieb. Gehst du hin und beendest das?",
    },
    accept = {
      en = "It searches, wipes twice, and has to search again. That is when you catch your breath.",
      de = "Es sucht, wischt zweimal und muss wieder suchen. Dann könnt ihr Luft holen.",
    },
    done = {
      en = "It only did what it was told. For all those years, and nobody ever said: enough. Look out at the sea!",
      de = "Es tat nur, was man ihm gesagt hat. All die Jahre, und keiner sagte je: genug. Schau aufs Meer hinaus!",
    },
  },
})

mod.boss({
  id = "blankmon",
  digimon = "blankmon",
  strength = STRENGTH,
  place = GLACIER,
  x = 600,
  y = 130,
  distance = 8,
  needs = { { accepted = "entry" } },
  reward = { items = { { "sea_salt", count = 5 } } },
  words = {
    hello = {
      en = "BOTTLE REEF: NO ENTRY FOUND. YOU: NO ENTRY FOUND. I AM SORRY. IT WILL BE VERY CLEAN.",
      de = "FLASCHENRIFF: KEIN EINTRAG. DU: KEIN EINTRAG. ES TUT MIR LEID. ES WIRD SEHR SAUBER.",
    },
    won = {
      en = "GREEN LIGHT. A NOTE IN G. WARM STONES. ENTRY... FOUND. OH. OH NO. I WILL PUT IT BACK.",
      de = "GRÜNES LICHT. EIN G. WARME STEINE. EINTRAG ... GEFUNDEN. OH. OH NEIN. ICH LEGE ES ZURÜCK.",
    },
  },
})

waits("entry", F.STORY_DONE, {
  {
    en = "There! No, now it is gone. It grows a little every day.",
    de = "Da! Nein, weg. Es wächst jeden Tag ein Stück.",
  },
  {
    en = "See your friends home first. Then come back, and we will see who moves in.",
    de = "Bring erst deine Freunde nach Hause. Dann komm wieder, und wir sehen, wer einzieht.",
  },
})

-- Afterwards ----------------------------------------------------------------------------------------------------------

-- Is one of these with the player, wherever? Digimon of a mod get other numbers from one start to the next, so they are
-- asked for by name each time.
local function owns(state, ...)
  for _, name in ipairs({ ... }) do
    for _, list in ipairs({ state.party, state.reserve or {}, state.farm or {} }) do
      for _, digimon in ipairs(list) do
        if digimon.id == mod.number("digimon", name) then return true end
      end
    end
  end
  return false
end

mod.quest({
  id = "ferry",
  title = { en = "The First Ferry", de = "Die erste Fähre" },
  text = { en = "Bottle Reef is on the map again.", de = "Das Flaschenriff steht wieder auf der Karte." },
  giver = finn(),
  needs = { { quest = "entry" }, { flag = F.STORY_DONE } },
  goals = {
    {
      test = function(state) return owns(state, "driftmon", "harbormon") end,
      text = { en = "Bring Driftmon to the coast", de = "Bring Driftmon an die Küste" },
    },
    { bring = "piece", count = 5 },
  },
  reward = { money = 5000, points = 50, items = { { "Full Restore", count = 2 }, { "sea_salt", count = 5 } } },
  words = {
    ask = {
      en = "The reef is back, and the first ferry leaves today. Will Driftmon cut the ribbon?",
      de = "Das Riff ist wieder da, und heute fährt die erste Fähre. Schneidet Driftmon das Band durch?",
    },
    accept = {
      en = "And five more pieces! There is still a hole where the lighthouse was.",
      de = "Und noch fünf Stücke! Wo der Leuchtturm war, ist noch ein Loch.",
    },
    busy = {
      en = "The ferry waits. It is a bathtub, but it waits.",
      de = "Die Fähre wartet. Eine Wanne, aber sie wartet.",
    },
    done = {
      en = "Did you hear that? The whole reef, in G! And Blankmon only dusts there now.",
      de = "Hast du das gehört? Das ganze Riff, in G! Und Blankmon wischt dort nur noch Staub.",
    },
  },
})
mod.npc(finn({
  needs = { { quest = "ferry" } },
  words = {
    en = 'Today the sea brought a postcard. "All is well. It is very clean."',
    de = 'Heute brachte das Meer eine Karte. "Alles gut. Es ist sehr sauber."',
  },
}))

-- Fights again whenever somebody asks: `returns` and a much higher level
mod.boss({
  id = "practice",
  members = { { "blankmon", level = 78, strength = STRENGTH } },
  look = "blankmon",
  place = COAST,
  x = 238,
  y = 350,
  returns = true,
  needs = { { quest = "ferry" } },
  reward = { points = 5, items = { "sea_salt" } },
  words = {
    hello = {
      en = "I AM ON HOLIDAY. FINN SAYS THAT ONE DOES SOMETHING FOR FUN THEN. IS THIS FUN?",
      de = "ICH HABE URLAUB. FINN SAGT, DA MACHT MAN ETWAS ZUM SPASS. IST DAS SPASS?",
    },
    won = { en = "ENTRY SAVED: FUN.", de = "EINTRAG GESPEICHERT: SPASS." },
  },
})
