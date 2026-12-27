-- What the game shows about this mod before any of it runs. Only values here, no code.
return {
  id = "frost_pack",
  api = 1,
  version = "1.0",
  author = "dgms",
  title = { en = "Frost Pack", de = "Frostpaket" },
  description = {
    en = "An example for authors: a Digimon, skills, a status, items, a boss, a quest and a rule, all with a chill.",
    de = "Ein Beispiel für Mod-Autoren: ein Digimon, Fähigkeiten, ein Zustand, Items, ein Boss, eine Aufgabe und eine Regel.",
  },
  game = { "dwds" },
  options = {
    {
      id = "wild",
      on = true,
      title = { en = "Frostgabumon live in the wild", de = "Frostgabumon leben in der Wildnis" },
    },
    {
      id = "boss",
      choices = {
        { id = "usual", title = { en = "usual", de = "normal" } },
        { id = "hard", title = { en = "hard", de = "schwer" } },
      },
      title = { en = "The boss", de = "Der Boss" },
    },
  },
}
