-- Who stands where, asks for what and fights when. What the player has done so far is asked for in `needs`: flags of
-- the game's story (mod.flags), and quests and bosses of this mod.
local mod = ...
local dwds, F = mod.games.dwds, mod.flags
local STRENGTH = mod.option("bosses") == "hard" and 1.6 or 1

local PEAK, JUNGLE, FACTORY, PALACE = 22, 37, 87, 113 -- places
local PEAK_TOP, CENTRAL = 23, 4

-- Nera, the radio operator --------------------------------------------------------------------------------------------
-- She is one person for the player, but one entry for each thing she says: exactly one of them is there at a time.
-- A quest giver with stays = false goes when the quest is done, and the next Nera takes the spot.

local function nera(more)
  local who = {
    place = CENTRAL,
    x = 206,
    y = 106,
    facing = "down",
    look = { file = "nera.png", width = 16, height = 24 },
    face = { file = "nera_face.png", width = 24, height = 24 },
    name = "Nera",
    stays = false,
  }
  for k, v in pairs(more or {}) do
    who[k] = v
  end
  return who
end

-- Between two chapters: `after` is done, `flag` is not there yet
local function waits(after, flag, words)
  mod.npc(nera({ needs = { { quest = after }, { flag = flag, is = false } }, words = words }))
end

-- Her set. What it says depends on how far everything is, so it is a function.
local STATIONS = {
  {
    "epilogue",
    {
      en = '"...and now the weather in Tropical Isles: loud!"',
      de = '"... und nun das Wetter in Tropical Isles: laut!"',
    },
  },
  {
    "silence",
    { en = '"This is Radio Digi-Central. We are back!"', de = '"Hier ist Radio Digi-Central. Wir sind zurück!"' },
  },
  {
    "jammer",
    { en = "Clear reception. Far above, somebody breathes in.", de = "Klarer Empfang. Weit oben holt jemand Luft." },
  },
  {
    "voices",
    { en = "Every channel is silent. Not empty: silent.", de = "Alle Kanäle schweigen. Nicht leer: still." },
  },
  {
    "small_voice",
    { en = "Purrs. Sometimes it answers itself.", de = "Es schnurrt. Manchmal antwortet es sich selbst." },
  },
  { "static", { en = "Krrrk... beep... krrrk.", de = "Krrrk ... piep ... krrrk." } },
}
mod.npc({
  place = CENTRAL,
  x = 232,
  y = 112,
  look = dwds.npc_sprite(1070),
  name = { en = "Radio", de = "Funkgerät" },
  needs = { { flag = F.GABUMON_FOUND } },
  talk = function(state)
    for _, station in ipairs(STATIONS) do
      if mod.quest_state(state, station[1]) == "done" then return station[2] end
    end
    return { en = "Krrrrrrrk.", de = "Krrrrrrrk." }
  end,
})

-- 1 Static ------------------------------------------------------------------------------------------------------------

mod.quest({
  id = "static",
  title = { en = "1 Static", de = "1 Rauschen" },
  text = {
    en = "Nera's radio picks up nothing but noise. The small Digimon of Data Forest carry splinters that hum.",
    de = "Neras Funkgerät empfängt nur Rauschen. Die kleinen Digimon in Data Forest tragen Splitter, die summen.",
  },
  giver = nera(),
  needs = { { flag = F.GABUMON_FOUND } },
  goals = { { bring = "shard", count = 3 } },
  reward = { money = 400, points = 5, items = { "radio" } },
  words = {
    ask = {
      en = "Hear that? No? Exactly! My radio has been dead for days. Will you help me find out why?",
      de = "Hörst du das? Nein? Eben! Mein Funk ist seit Tagen tot. Hilfst du mir herauszufinden, warum?",
    },
    accept = {
      en = "The little ones in Data Forest play with splinters that hum. Bring me three!",
      de = "Die Kleinen in Data Forest spielen mit Splittern, die summen. Bring mir drei!",
    },
    busy = { en = "Still nothing but krrrk.", de = "Immer noch nur Krrrk." },
    done = {
      en = "They are pieces of a voice! Somebody broke a signal apart. Take this radio, so I can reach you.",
      de = "Das sind Stücke einer Stimme! Jemand hat ein Signal zerbrochen. Nimm das Radio, damit ich dich erreiche.",
    },
  },
})

waits("static", F.RANK_BRONZE, {
  { en = "I am putting the splinters together.", de = "Ich setze die Splitter zusammen." },
  {
    en = "The rest came from higher up, but that is no place for a beginner. Come back as a Bronze Tamer.",
    de = "Der Rest kam von weiter oben, aber das ist nichts für Anfänger. Komm als Bronze-Tamer wieder.",
  },
})

-- 2 A Small Voice -----------------------------------------------------------------------------------------------------
-- A quest inside a quest: somebody at the other end needs help, too.

mod.quest({
  id = "small_voice",
  title = { en = "2 A Small Voice", de = "2 Eine kleine Stimme" },
  text = {
    en = "Somebody on Training Peak answers Nera's call, very quietly.",
    de = "Jemand auf Training Peak antwortet auf Neras Ruf, sehr leise.",
  },
  giver = nera(),
  needs = { { quest = "static" }, { flag = F.RANK_BRONZE } },
  goals = {
    { quest = "scared", text = { en = "Find the voice on Training Peak", de = "Finde die Stimme auf Training Peak" } },
  },
  reward = { money = 800, points = 10, items = { { "throat_drops", count = 3 } } },
  words = {
    ask = {
      en = 'I sent "Hello?" and something said "Beep!" It came from Training Peak. Will you look?',
      de = 'Ich habe "Hallo?" gefunkt, und etwas hat "Piep!" gesagt. Von Training Peak. Siehst du nach?',
    },
    accept = { en = "Go slowly. It sounds frightened.", de = "Geh langsam. Es klingt verängstigt." },
    busy = { en = "It is still beeping up there.", de = "Es piept noch immer da oben." },
    done = {
      en = "So you are the voice! A signal with feet. And whoever broke it is still out there.",
      de = "Du bist also die Stimme! Ein Signal mit Füßen. Und wer es zerbrochen hat, ist noch irgendwo.",
    },
  },
})

mod.quest({
  id = "scared",
  title = { en = "Beepmon Is Scared", de = "Beepmon hat Angst" },
  text = {
    en = "Something crackles further up on Training Peak.",
    de = "Weiter oben auf Training Peak knistert etwas.",
  },
  giver = { place = PEAK, x = 294, y = 306, facing = "left", look = "beepmon", stays = false },
  needs = { { accepted = "small_voice" } },
  goals = { { boss = "swarm", text = { en = "Chase the Staticmon away", de = "Vertreibe die Staticmon" } } },
  reward = { digimon = { "beepmon", level = 9 } },
  words = {
    ask = {
      en = "Beep?! You can hear me? The crackling ones ate my friends' songs. Make them go away?",
      de = "Piep?! Du hörst mich? Die Knisternden haben die Lieder meiner Freunde gefressen. Jagst du sie fort?",
    },
    accept = { en = "Beep! Further up! I hide here.", de = "Piep! Weiter oben! Ich verstecke mich." },
    busy = { en = "Krrk... I still hear them. Beep.", de = "Krrk ... Ich höre sie noch. Piep." },
    done = {
      en = "It is quiet. The good kind! I am coming with you. Beep!",
      de = "Es ist ruhig. Die gute Art Ruhe! Ich komme mit dir. Piep!",
    },
  },
})

mod.boss({
  id = "swarm",
  members = {
    { "staticmon", level = 7, strength = STRENGTH, place = 2 },
    { "staticmon", level = 9, strength = 1.2 * STRENGTH, place = 3 },
    { "staticmon", level = 7, strength = STRENGTH, place = 4 },
  },
  look = "staticmon",
  place = PEAK_TOP,
  x = 390,
  y = 110,
  distance = 8,
  needs = { { accepted = "scared" } },
  reward = { money = 200, items = { { "shard", count = 2 } } },
  words = {
    hello = { en = "Krrrk! Songs! Give us songs!", de = "Krrrk! Lieder! Gib uns Lieder!" },
    won = { en = "Krk... The Silence will hear of this...", de = "Krk ... Die Stille wird davon hören ..." },
  },
})

waits("small_voice", F.RANK_SILVER, {
  { en = '"The Silence"? I do not like that name.', de = '"Die Stille"? Der Name gefällt mir nicht.' },
  {
    en = "I will listen into Steamy Jungle. You become a Silver Tamer, all right?",
    de = "Ich lausche mal in Steamy Jungle. Und du wirst Silber-Tamer, ja?",
  },
})

-- 3 Borrowed Voices ---------------------------------------------------------------------------------------------------
-- A goal with a function: all three who lost their voice have to be spoken to. What was seen is kept in mod.data.

local SILENT = {
  { look = "Floramon", place = JUNGLE, x = 166, y = 330 },
  { look = "Terriermon", place = JUNGLE, x = 240, y = 344 },
  { look = "Palmon", place = JUNGLE, x = 336, y = 296 },
}
local function allSeen(state)
  local seen = mod.data(state).seen or {}
  for i = 1, #SILENT do
    if not seen[i] then return false end
  end
  return true
end

mod.quest({
  id = "voices",
  title = { en = "3 Borrowed Voices", de = "3 Geliehene Stimmen" },
  text = {
    en = "Digimon in Steamy Jungle open their mouths and nothing comes out.",
    de = "In Steamy Jungle machen Digimon den Mund auf, und nichts kommt heraus.",
  },
  giver = nera(),
  needs = { { quest = "small_voice" }, { flag = F.RANK_SILVER } },
  goals = {
    { test = allSeen, text = { en = "Look after the three silent ones", de = "Sieh nach den drei Verstummten" } },
    { boss = "copycat", text = { en = "Get the voices back", de = "Hol die Stimmen zurück" } },
  },
  reward = { money = 2000, points = 20, items = { "tuning_fork", "headphones" } },
  words = {
    ask = {
      en = "Steamy Jungle sounds wrong. One voice, many mouths. Go and see who lost theirs?",
      de = "Steamy Jungle klingt falsch. Eine Stimme, viele Münder. Siehst du nach, wer seine verloren hat?",
    },
    accept = {
      en = "Take throat drops, the shops have them now. And do not answer if you hear yourself.",
      de = "Nimm Halsbonbons mit, die Läden haben jetzt welche. Und antworte nicht, wenn du dich selbst hörst.",
    },
    done = {
      en = "I hear them all again! This tuning fork is for Beepmon. A voice that is in tune can grow.",
      de = "Ich höre sie alle wieder! Die Stimmgabel ist für Beepmon. Eine Stimme, die stimmt, kann wachsen.",
    },
  },
})

for i, one in ipairs(SILENT) do
  mod.npc({
    place = one.place,
    x = one.x,
    y = one.y,
    look = one.look,
    needs = { { accepted = "voices" }, { boss = "copycat", is = false } },
    talk = function(state)
      local mine = mod.data(state)
      mine.seen = mine.seen or {}
      mine.seen[i] = true
      if allSeen(state) then
        return {
          { en = "...!", de = "...!" },
          { en = "(It points up the path. Somebody is there!)", de = "(Es zeigt den Weg hinauf. Da ist jemand!)" },
        }
      end
      return {
        { en = "...", de = "..." },
        { en = "(It moves its mouth, but there is no sound.)", de = "(Es bewegt den Mund, aber kein Ton kommt.)" },
      }
    end,
  })
  mod.npc({
    place = one.place,
    x = one.x,
    y = one.y,
    look = one.look,
    needs = { { boss = "copycat" }, { quest = "jammer", is = false } },
    words = { en = "La la la! I can hear myself!", de = "La la la! Ich kann mich hören!" },
  })
end

mod.boss({
  id = "copycat",
  members = {
    { "staticmon", level = 19, strength = STRENGTH, place = 2 },
    { "copycatmon", strength = STRENGTH, place = 3 },
    { "staticmon", level = 19, strength = STRENGTH, place = 4 },
  },
  look = "copycatmon",
  place = JUNGLE,
  x = 420,
  y = 260,
  distance = 8,
  needs = { { accepted = "voices" }, { test = allSeen } },
  reward = { items = { { "throat_drops", count = 2 } } },
  words = {
    hello = {
      en = '"Who is there?" "Who is there?" Ha! That one is yours now. No, wait: mine.',
      de = '"Wer ist da?" "Wer ist da?" Ha! Die gehört jetzt dir. Nein, warte: mir.',
    },
    won = {
      en = "Take them, take them! I only collect them for the one up in the sky...",
      de = "Nimm sie, nimm sie! Ich sammle sie doch nur für den da oben im Himmel ...",
    },
  },
})

waits("voices", F.JUNK_FACTORY_CLEARED, {
  { en = '"The one up in the sky." Hm.', de = '"Der da oben im Himmel." Hm.' },
  {
    en = "There is a hum below everything. It comes from Junk Factory, but the Bad Tamers are there. They come first.",
    de = "Unter allem liegt ein Brummen. Es kommt aus Junk Factory, aber da sind die Bad Tamers. Erst die.",
  },
})

-- 4 The Jammer --------------------------------------------------------------------------------------------------------

mod.quest({
  id = "jammer",
  title = { en = "4 The Jammer", de = "4 Der Störsender" },
  text = {
    en = "Something in Junk Factory sends silence on all channels.",
    de = "Etwas in Junk Factory sendet Stille auf allen Kanälen.",
  },
  giver = nera(),
  needs = { { quest = "voices" }, { flag = F.JUNK_FACTORY_CLEARED } },
  goals = {
    { boss = "jammer", text = { en = "Switch the jammer off", de = "Schalte den Störsender ab" } },
    { bring = "shard", count = 4 },
  },
  reward = { money = 6000, points = 40, items = { { "studio_headphones", count = 3 } } },
  words = {
    ask = {
      en = "Now I hear nothing at all, not even noise. A jammer, in Junk Factory. Will you switch it off?",
      de = "Jetzt höre ich gar nichts mehr, nicht mal Rauschen. Ein Störsender, in Junk Factory. Schaltest du ihn ab?",
    },
    accept = {
      en = "And bring four more splinters. I am building something that nobody can mute.",
      de = "Und bring noch vier Splitter mit. Ich baue etwas, das niemand stumm schalten kann.",
    },
    done = {
      en = "Three sets of headphones, made of a real voice. You will need them. Look up.",
      de = "Drei Kopfhörer, aus einer echten Stimme gemacht. Du wirst sie brauchen. Schau nach oben.",
    },
  },
})

mod.boss({
  id = "jammer",
  members = {
    { "staticmon", level = 38, strength = STRENGTH, place = 2 },
    { "jammermon", strength = STRENGTH, place = 3 },
    { "staticmon", level = 38, strength = STRENGTH, place = 4 },
  },
  look = "jammermon",
  place = FACTORY,
  x = 356,
  y = 356,
  distance = 8,
  needs = { { accepted = "jammer" } },
  reward = { items = { { "shard", count = 2 } } },
  words = {
    hello = {
      en = "THIS CHANNEL IS CLOSED. ALL CHANNELS ARE CLOSED.",
      de = "DIESER KANAL IST ZU. ALLE KANÄLE SIND ZU.",
    },
    won = { en = "SIGNAL... FOUND... SKY PALACE... SORRY.", de = "SIGNAL ... GEFUNDEN ... SKY PALACE ... VERZEIHUNG." },
  },
})

waits("jammer", F.RANK_PLATINUM, {
  {
    en = "It sits in Sky Palace, above all of us, and holds its breath.",
    de = "Es sitzt in Sky Palace, über uns allen, und hält den Atem an.",
  },
  {
    en = "Only a Platinum Tamer should go up there. Hurry a little?",
    de = "Da sollte nur ein Platin-Tamer hinauf. Beeilst du dich ein bisschen?",
  },
})

-- 5 The Silence -------------------------------------------------------------------------------------------------------

mod.quest({
  id = "silence",
  title = { en = "5 The Silence", de = "5 Die Stille" },
  text = {
    en = "Hushmon waits in Sky Palace. When it breathes in, the whole team has to be ready.",
    de = "Hushmon wartet in Sky Palace. Wenn es Luft holt, muss das ganze Team bereit sein.",
  },
  giver = nera(),
  needs = { { quest = "jammer" }, { flag = F.RANK_PLATINUM } },
  goals = {
    { boss = "hushmon", text = { en = "Break the silence in Sky Palace", de = "Brich die Stille in Sky Palace" } },
  },
  reward = { money = 15000, points = 80, items = { "EXP Ring β", { "HP Full T", count = 3 } } },
  words = {
    ask = {
      en = "This is it. Every signal that ever got lost ended up there. Are you ready?",
      de = "Das ist es. Jedes Signal, das je verloren ging, ist dort gelandet. Bist du bereit?",
    },
    accept = {
      en = "Wear the headphones! It breathes in, screams twice without a sound, and then it has to rest.",
      de = "Setzt die Kopfhörer auf! Es holt Luft, schreit zweimal ohne einen Ton, und dann muss es ruhen.",
    },
    done = {
      en = "I heard everything. It was lonely, was it not? Then that is what Radio Digi-Central is for.",
      de = "Ich habe alles gehört. Es war einsam, oder? Genau dafür ist Radio Digi-Central da.",
    },
  },
})

mod.boss({
  id = "hushmon",
  digimon = "hushmon",
  strength = STRENGTH,
  place = PALACE,
  x = 249,
  y = 140,
  distance = 8,
  needs = { { accepted = "silence" } },
  reward = { items = { { "throat_drops", count = 5 } } },
  words = {
    hello = {
      en = "I called for a hundred years. Nobody answered. Now nobody will call. Pst.",
      de = "Hundert Jahre habe ich gerufen. Niemand hat geantwortet. Jetzt ruft niemand mehr. Pst.",
    },
    won = {
      en = "You... heard me? Say that again. Please. Say anything.",
      de = "Du ... hast mich gehört? Sag das noch mal. Bitte. Sag irgendwas.",
    },
  },
})

waits("silence", F.STORY_DONE, {
  { en = "Shh, we are on air!", de = "Pst, wir sind auf Sendung!" },
  {
    en = "Hushmon writes to me every day. The letters are very short. Finish what you have to do, then visit us.",
    de = "Hushmon schreibt mir jeden Tag. Die Briefe sind sehr kurz. Bring zu Ende, was du tun musst, dann besuch uns.",
  },
})

-- Afterwards ----------------------------------------------------------------------------------------------------------

mod.quest({
  id = "epilogue",
  title = { en = "On Air", de = "Auf Sendung" },
  text = { en = "Hushmon's first show needs a guest.", de = "Hushmons erste Sendung braucht einen Gast." },
  giver = nera(),
  needs = { { quest = "silence" }, { flag = F.STORY_DONE } },
  goals = { { have = "tunemon" } },
  reward = { points = 50, items = { { "shard", count = 5 }, "Spirit Ring δ" } },
  words = {
    ask = {
      en = "The Tamer King! Hushmon has its first show today and needs music. Would your Tunemon play?",
      de = "Der Tamer King! Hushmon hat heute seine erste Sendung und braucht Musik. Spielt dein Tunemon?",
    },
    accept = {
      en = "Beepmon becomes one with the tuning fork, once it is strong enough and trusts you.",
      de = "Beepmon wird eins mit der Stimmgabel, wenn es stark genug ist und dir vertraut.",
    },
    busy = {
      en = "No Tunemon yet? We play records until then.",
      de = "Noch kein Tunemon? Dann legen wir so lange Platten auf.",
    },
    done = {
      en = "What a show! Three listeners! Hushmon cried. Without a sound, but still.",
      de = "Was für eine Sendung! Drei Zuhörer! Hushmon hat geweint. Ohne einen Ton, aber immerhin.",
    },
  },
})
mod.npc(nera({
  needs = { { quest = "epilogue" } },
  words = { { en = "You are listening to Radio Digi-Central!", de = "Sie hören Radio Digi-Central!" } },
}))

-- It moved to Digi-Central, and fights again whenever somebody asks: `returns` and a much higher level
mod.boss({
  id = "practice",
  members = { { "hushmon", level = 70, strength = STRENGTH } },
  look = "hushmon",
  place = CENTRAL,
  x = 176,
  y = 118,
  facing = "down",
  distance = 8,
  returns = true,
  needs = { { quest = "silence" }, { flag = F.STORY_DONE } },
  reward = { points = 20, items = { "shard" } },
  words = {
    hello = {
      en = "I practise being loud. Do you want to hear it?",
      de = "Ich übe, laut zu sein. Willst du es hören?",
    },
    won = { en = "Was that loud? I think that was loud!", de = "War das laut? Ich glaube, das war laut!" },
  },
})

-- The radio is good for something: once in a while Nera sends a parcel
mod.on("day", function(state)
  if mod.has(state, "radio") == 0 then return end
  local mine = mod.data(state)
  mine.days = (mine.days or 0) + 1
  if mine.days % 5 == 0 and mod.give(state, "throat_drops", 2) > 0 then
    mod.say({
      en = 'Radio: "Nera here! I sent you throat drops."',
      de = 'Radio: "Nera hier! Halsbonbons sind unterwegs."',
    })
  end
end)
