return {
  id = "example_options",
  api = 1,
  version = "1.0",
  author = "dgms",
  title = { en = "Example: options and files", de = "Beispiel: Optionen und Dateien" },
  description = {
    en = "Shows options in the launcher and a mod made of several files.",
    de = "Zeigt Optionen im Launcher und eine Mod aus mehreren Dateien.",
  },
  game = "dwds",
  options = {
    { id = "welcome", on = true, title = { en = "Somebody says hello", de = "Jemand sagt Hallo" } },
    {
      id = "prices",
      title = { en = "Prices", de = "Preise" },
      description = { en = "What a snack costs.", de = "Was eine Wegzehrung kostet." },
      choices = {
        { id = "fair", title = { en = "fair", de = "fair" } },
        { id = "steep", title = { en = "steep", de = "gesalzen" } },
      },
    },
  },
}
