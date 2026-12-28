-- Who stands where, asks for what and fights when. What the player has done so far is asked for in `needs`: flags of
-- the game's story (mod.flags), and quests and bosses of this mod.
local mod = ...
local F, here = mod.flags, mod.games[mod.game]
local STRENGTH = mod.option("bosses") == "hard" and 1.6 or 1

-- The two sides -------------------------------------------------------------------------------------------------------
-- Both cities have a plaza of the same shape, so only its number differs.

local ida = { place = 4, x = 440, y = 258, look = here.npc_sprite(21), face = here.npc_portrait(1543), name = "Ida" }
local juno = { place = 26, x = 440, y = 258, look = here.npc_sprite(64), face = here.npc_portrait(1586), name = "Juno" }
local dawn = mod.game == "dawn"
local sender, reader = dawn and ida or juno, dawn and juno or ida
local ME, YOU = sender.name, reader.name

local FOREST, VALLEY, LEDGE, JUNGLE, RUINS = "Chip Forest", 103, 107, 98, 254

-- The one at home is one person for the player, but one entry for each thing she says: exactly one of them is there at
-- a time. A quest giver with stays = false goes when the quest is done, and the next one takes the spot.
local function person(who, more)
  local out = { facing = "down", stays = false }
  for k, v in pairs(who) do
    out[k] = v
  end
  for k, v in pairs(more or {}) do
    out[k] = v
  end
  return out
end

-- Between two chapters: `after` is done, `flag` is not there yet
local function waits(after, flag, words)
  mod.npc(person(sender, { needs = { { quest = after }, { flag = flag, is = false } }, words = words }))
end

-- 1 Return to Sender --------------------------------------------------------------------------------------------------

mod.quest({
  id = "sender",
  title = { en = "1 Return to Sender", de = "1 Zurück an Absender" },
  text = {
    en = "The small Digimon of " .. FOREST .. " play with scraps of a letter that never arrived.",
    de = "Die kleinen Digimon in " .. FOREST .. " spielen mit Fetzen eines Briefs, der nie ankam.",
  },
  giver = person(sender),
  needs = { { flag = F.FIRST_MISSION_DONE } },
  goals = { { bring = "scrap", count = 3 } },
  reward = { money = 500, points = 5, items = { "letter", { "Digiar150S", count = 3 } } },
  words = {
    ask = {
      en = "Before the unions stopped talking, I wrote to a friend in the other city. It never arrived. Help me?",
      de = "Bevor die Unionen verstummten, schrieb ich einer Freundin drüben. Es kam nie an. Hilfst du mir?",
    },
    accept = {
      en = "The little ones in " .. FOREST .. " make hats of my writing paper. Bring me three scraps!",
      de = "Die Kleinen in " .. FOREST .. " falten Hüte aus meinem Briefpapier. Bring mir drei Fetzen!",
    },
    busy = { en = "I would know my own paper anywhere.", de = "Mein Papier erkenne ich überall." },
    done = {
      en = 'It is my letter. But where are the words? Only "Dear ' .. YOU .. '" is left. Keep it safe for me.',
      de = 'Mein Brief. Aber wo sind die Worte? Nur "Liebe ' .. YOU .. '" steht noch da. Heb ihn für mich auf.',
    },
  },
})

waits("sender", F.LIMIT_VALLEY_DONE, {
  { en = "Letters do not lose their words by themselves.", de = "Briefe verlieren ihre Worte nicht von allein." },
  {
    en = "The old courier road went through Limit Valley. Ask me again when your union has been there.",
    de = "Der alte Botenweg führte durch Limit Valley. Frag mich wieder, wenn deine Union dort war.",
  },
})

-- 2 The Courier -------------------------------------------------------------------------------------------------------
-- A quest inside a quest: somebody on the way needs help, too.

mod.quest({
  id = "courier",
  title = { en = "2 The Courier", de = "2 Der Bote" },
  text = { en = "Somebody still walks the old courier road.", de = "Jemand geht noch immer den alten Botenweg." },
  giver = person(sender),
  needs = { { quest = "sender" }, { flag = F.LIMIT_VALLEY_DONE } },
  goals = {
    { quest = "lost", text = { en = "Find the courier in Limit Valley", de = "Finde den Boten in Limit Valley" } },
  },
  reward = { money = 1000, points = 10, items = { { "blotting_paper", count = 3 } } },
  words = {
    ask = {
      en = "My letter was sent with a very small courier. Will you look for it in Limit Valley?",
      de = "Mein Brief ging mit einem sehr kleinen Boten auf die Reise. Suchst du ihn in Limit Valley?",
    },
    accept = { en = "It wears a cap. It is mostly cap.", de = "Es trägt eine Mütze. Es besteht fast nur daraus." },
    busy = { en = "Lost on the old road, for all these years?", de = "All die Jahre auf dem alten Weg verirrt?" },
    done = {
      en = "You kept walking all this time? With an empty letter? Oh, you good little thing.",
      de = "Du bist die ganze Zeit weitergelaufen? Mit einem leeren Brief? Ach, du gutes kleines Ding.",
    },
  },
})

mod.quest({
  id = "lost",
  title = { en = "Stampmon Is Lost", de = "Stampmon hat sich verlaufen" },
  text = { en = "Drops of ink bar the road further on.", de = "Weiter vorn versperren Tintentropfen den Weg." },
  giver = { place = VALLEY, x = 92, y = 278, facing = "right", look = "stampmon", stays = false },
  needs = { { accepted = "courier" } },
  goals = { { boss = "blots", text = { en = "Clear the road of Blotmon", de = "Räum die Blotmon aus dem Weg" } } },
  reward = { digimon = { "stampmon", level = 20 } },
  words = {
    ask = {
      en = "Post! I mean: help! The wet ones wait on the road. One drop, and all my letters are empty!",
      de = "Post! Ich meine: Hilfe! Die Nassen lauern am Weg. Ein Tropfen, und alle meine Briefe sind leer!",
    },
    accept = { en = "Keep them dry! The letters, not the wet ones.", de = "Trocken halten! Die Briefe, nicht die da." },
    busy = { en = "Is it dry yet?", de = "Ist es schon trocken?" },
    done = {
      en = "The road is dry! From now on I deliver with you. You know the way, I know the address!",
      de = "Der Weg ist trocken! Ab jetzt trage ich mit dir aus. Du kennst den Weg, ich die Adresse!",
    },
  },
})

mod.boss({
  id = "blots",
  members = {
    { "blotmon", level = 24, strength = STRENGTH, place = 2 },
    { "blotmon", level = 27, strength = 1.3 * STRENGTH, place = 3 },
    { "blotmon", level = 24, strength = STRENGTH, place = 4 },
  },
  look = "blotmon",
  place = LEDGE,
  x = 510,
  y = 318,
  distance = 8,
  needs = { { accepted = "lost" } },
  reward = { money = 400, items = { { "scrap", count = 2 } } },
  words = {
    hello = { en = "Plop. Words? Tasty words?", de = "Plopp. Worte? Leckere Worte?" },
    won = { en = "Plip... back to the glass...", de = "Plipp ... zurück ins Glas ..." },
  },
})

waits("courier", F.UNION_ATTACK_DONE, {
  { en = '"Back to the glass"? Ink that goes home?', de = '"Zurück ins Glas"? Tinte, die nach Hause geht?' },
  {
    en = "Stampmon says more letters went to Resistor Jungle. But the unions fight there. Wait until it is over.",
    de = "Stampmon sagt, mehr Briefe gingen nach Resistor Jungle. Dort kämpfen die Unionen. Warte, bis es vorbei ist.",
  },
})

-- 3 Three Readers -----------------------------------------------------------------------------------------------------
-- A goal with a function: all three who got an empty letter have to be asked. Who was is kept in mod.data.

local READERS = {
  {
    look = "Floramon",
    x = 64,
    y = 206,
    words = {
      { en = "Mine was empty. Before, it was not a nice one.", de = "Meiner war leer. Vorher war es kein netter." },
      { en = "It said: your union cheats. I cried.", de = "Da stand: Deine Union betrügt. Ich habe geweint." },
    },
  },
  {
    look = "Gargomon",
    x = 126,
    y = 72,
    words = {
      { en = "I had written: never talk to me again.", de = "Ich hatte geschrieben: Sprich nie wieder mit mir." },
      { en = "It came back blank. I was glad, really.", de = "Er kam leer zurück. Eigentlich war ich froh." },
    },
  },
  {
    look = "Wormmon",
    x = 160,
    y = 234,
    words = {
      { en = "Every letter was angrier than the last one.", de = "Jeder Brief war böser als der davor." },
      { en = "Then somebody drank the words. All of them.", de = "Dann hat jemand die Worte getrunken. Alle." },
    },
  },
}
local function allAsked(state)
  local asked = mod.data(state).asked or {}
  for i = 1, #READERS do
    if not asked[i] then return false end
  end
  return true
end

mod.quest({
  id = "readers",
  title = { en = "3 Three Readers", de = "3 Drei Leser" },
  text = {
    en = "Digimon in Resistor Jungle got letters without a word, too.",
    de = "Auch Digimon in Resistor Jungle bekamen Briefe ohne ein Wort.",
  },
  giver = person(sender),
  needs = { { quest = "courier" }, { flag = F.UNION_ATTACK_DONE } },
  goals = {
    { test = allAsked, text = { en = "Ask the three readers", de = "Frag die drei Leser" } },
    { boss = "smudge", text = { en = "Catch who steals the words", de = "Fass, wer die Worte stiehlt" } },
  },
  reward = { money = 2500, points = 20, items = { "mail_bag", "courier_cap" } },
  words = {
    ask = {
      en = "Three more letters went to Resistor Jungle. Will you ask what was in them?",
      de = "Drei weitere Briefe gingen nach Resistor Jungle. Fragst du nach, was darin stand?",
    },
    accept = {
      en = "Take blotting paper, the shops have it now.",
      de = "Nimm Löschpapier mit, die Läden haben jetzt welches.",
    },
    done = {
      en = "So it only drinks angry words? But mine was not... Was it? The bag is for Stampmon. It has earned it.",
      de = "Es trinkt nur böse Worte? Aber meiner war doch nicht ... Oder? Die Tasche ist für Stampmon. Verdient.",
    },
  },
})

for i, one in ipairs(READERS) do
  mod.npc({
    place = JUNGLE,
    x = one.x,
    y = one.y,
    look = one.look,
    needs = { { accepted = "readers" }, { boss = "smudge", is = false } },
    talk = function(state)
      local mine = mod.data(state)
      mine.asked = mine.asked or {}
      mine.asked[i] = true
      if not allAsked(state) then return one.words end
      return {
        one.words[1],
        one.words[2],
        { en = "There, across the gorge! It is still dripping!", de = "Da, über der Schlucht! Es tropft noch!" },
      }
    end,
  })
end

mod.boss({
  id = "smudge",
  members = {
    { "blotmon", level = 33, strength = STRENGTH, place = 2 },
    { "smudgemon", strength = STRENGTH, place = 3 },
    { "blotmon", level = 33, strength = STRENGTH, place = 4 },
  },
  look = "smudgemon",
  place = JUNGLE,
  x = 676,
  y = 190,
  distance = 8,
  needs = { { accepted = "readers" }, { test = allAsked } },
  reward = { items = { { "blotting_paper", count = 2 } } },
  words = {
    hello = {
      en = "LIAR. CHEAT. NEVER AGAIN. I have read them all, and I am full of it!",
      de = "LÜGNER. BETRÜGER. NIE WIEDER. Ich habe alle gelesen, und ich habe es satt!",
    },
    won = {
      en = "Tell the glass in Thriller Ruins... I cannot hold one more word...",
      de = "Sag dem Glas in Thriller Ruins ... ich fasse kein Wort mehr ...",
    },
  },
})

waits("readers", F.THRILLER_RUINS_DONE, {
  { en = "Thriller Ruins. Of course it is Thriller Ruins.", de = "Thriller Ruins. Natürlich Thriller Ruins." },
  {
    en = "Do not go there on my account. But when your union sends you, look for a glass.",
    de = "Geh nicht meinetwegen hin. Aber wenn deine Union dich schickt, such nach einem Glas.",
  },
})

-- 4 The Blank Page ----------------------------------------------------------------------------------------------------

mod.quest({
  id = "blank",
  title = { en = "4 The Blank Page", de = "4 Das leere Blatt" },
  text = {
    en = "Inkwellmon waits in Thriller Ruins. When it dips its quill, the whole team has to be ready.",
    de = "Inkwellmon wartet in Thriller Ruins. Taucht es die Feder ein, muss das ganze Team bereit sein.",
  },
  giver = person(sender),
  needs = { { quest = "readers" }, { flag = F.THRILLER_RUINS_DONE } },
  goals = {
    {
      boss = "inkwell",
      text = { en = "Get the words back in Thriller Ruins", de = "Hol die Worte aus Thriller Ruins" },
    },
  },
  reward = { money = 12000, points = 60, items = { { "Digiar600T", count = 3 }, { "Digimin200T", count = 2 } } },
  words = {
    ask = {
      en = "I have to know what I wrote. Will you bring my words back?",
      de = "Ich muss wissen, was ich geschrieben habe. Bringst du mir meine Worte zurück?",
    },
    accept = {
      en = "It dips the quill, strikes twice, and has to dip again. That is when you catch your breath.",
      de = "Es taucht die Feder ein, streicht zweimal und muss wieder eintauchen. Dann könnt ihr Luft holen.",
    },
    done = {
      en = '"Dear '
        .. YOU
        .. ', I never want to see you again." I wrote that. And something was kind enough to drink it.',
      de = '"Liebe ' .. YOU .. ', ich will dich nie wieder sehen." Von mir! Und jemand war so gut, es zu trinken.',
    },
  },
})

mod.boss({
  id = "inkwell",
  digimon = "inkwellmon",
  strength = STRENGTH,
  place = RUINS,
  x = 512,
  y = 208,
  distance = 8,
  needs = { { accepted = "blank" } },
  reward = { items = { { "blotting_paper", count = 5 } } },
  words = {
    hello = {
      en = "They wrote with me. Such ugly things! So I took them back, every word. You will not send them again!",
      de = "Mit mir haben sie geschrieben. So Hässliches! Da nahm ich alles zurück. Du schickst es nicht noch mal!",
    },
    won = {
      en = "Then take them. But read them first. Nobody ever read them first.",
      de = "Dann nimm sie. Aber lies sie vorher. Nie hat jemand sie vorher gelesen.",
    },
  },
})

waits("blank", F.STORY_DONE, {
  { en = "I am writing a new one. It is harder than the first.", de = "Ich schreibe einen neuen. Der ist schwerer." },
  {
    en = "But no letter can cross the bridge while the cities are at odds. When that is over, come and see me.",
    de = "Aber über die Brücke kommt kein Brief, solange die Städte streiten. Wenn das vorbei ist, besuch mich.",
  },
})

-- Afterwards: the other city is open, and the letter has to go there --------------------------------------------------

mod.quest({
  id = "delivered",
  title = { en = "Delivered", de = "Zugestellt" },
  text = {
    en = "A letter for " .. YOU .. ", on the plaza of the other city.",
    de = "Ein Brief für " .. YOU .. ", auf dem großen Platz der anderen Stadt.",
  },
  giver = person(sender),
  needs = { { quest = "blank" }, { flag = F.STORY_DONE } },
  goals = {
    {
      test = function(state) return mod.data(state).handed == true end,
      text = { en = "Give " .. YOU .. " the letter", de = "Gib " .. YOU .. " den Brief" },
    },
  },
  reward = { money = 5000, points = 50, items = { { "scrap", count = 5 }, { "Full RepairT", count = 1 } } },
  words = {
    ask = {
      en = "The bridge is open, and my letter is finished. It is only one line. Will you take it across?",
      de = "Die Brücke ist offen, und mein Brief ist fertig. Nur eine Zeile. Bringst du ihn hinüber?",
    },
    accept = { en = "I read it first. Three times.", de = "Ich habe ihn vorher gelesen. Dreimal." },
    busy = { en = "I am not nervous. You are nervous.", de = "Ich bin nicht nervös. Du bist nervös." },
    done = {
      en = "She is coming? Today? I need tea! Thank you. Thank you, little courier!",
      de = "Sie kommt? Heute? Ich brauche Tee! Danke. Danke, kleiner Bote!",
    },
  },
})

mod.npc(person(reader, {
  needs = { { accepted = "delivered" }, { quest = "delivered", is = false } },
  talk = function(state)
    local mine = mod.data(state)
    if mine.handed then return { en = "Go ahead, I am right behind you.", de = "Geh vor, ich komme gleich nach." } end
    mine.handed = true
    return {
      { en = "From " .. ME .. "? After all this time?", de = "Von " .. ME .. "? Nach all der Zeit?" },
      { en = '"I am sorry. Tea?"', de = '"Es tut mir leid. Tee?"' },
      { en = "Hah! Tell her that I bring the cake.", de = "Hah! Sag ihr, ich bringe den Kuchen mit." },
    }
  end,
}))

-- Both have moved to the same table, and a glass of ink stands between them
mod.npc(person(sender, {
  needs = { { quest = "delivered" } },
  words = { { en = "More tea? We have years to talk about.", de = "Noch Tee? Wir haben Jahre nachzuholen." } },
}))
local guest = person(reader, {
  needs = { { quest = "delivered" } },
  words = { { en = "She still puts salt in her tea. Salt!", de = "Sie tut immer noch Salz in den Tee. Salz!" } },
})
guest.place, guest.x, guest.y, guest.facing = sender.place, sender.x + 34, sender.y + 14, "left"
mod.npc(guest)

-- Fights again whenever somebody asks: `returns` and a much higher level
mod.boss({
  id = "practice",
  members = { { "inkwellmon", level = 72, strength = STRENGTH } },
  look = "inkwellmon",
  place = sender.place,
  x = sender.x - 20,
  y = sender.y + 26,
  returns = true,
  needs = { { quest = "delivered" } },
  reward = { points = 5, items = { "blotting_paper" } },
  words = {
    hello = {
      en = "They only write shopping lists now. Lovely! Shall we practise my handwriting?",
      de = "Sie schreiben nur noch Einkaufszettel. Herrlich! Üben wir meine Handschrift?",
    },
    won = { en = "My lines are getting straighter!", de = "Meine Striche werden gerader!" },
  },
})
