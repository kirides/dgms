return {
  id = "example_addon",
  api = 1,
  version = "1.0",
  author = "dgms",
  title = { en = "Example: an addition to another mod", de = "Beispiel: Zusatz zu einer anderen Mod" },
  description = {
    en = "Needs the example with the items and uses what is in it.",
    de = "Braucht das Beispiel mit den Items und benutzt, was darin ist.",
  },
  game = "dwds",
  requires = { example_item = "1.0" },
  after = { "example_digimon" },
}
