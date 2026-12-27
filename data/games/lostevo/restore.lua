-- Repairing a Bug Plate (src/restore.lua): where the plates are, and the tools by their numbers as things; steps are
-- 60ths of a second. kind: 0 laser, 1 pick, 2 hammer, 3 putty, 4 file, 5 cleaner; every, rest: steps between two
-- blows, wait: until putty goes all around, cells: how far it can be drawn; still, moving: { near, further around }
return {
  data = "BPDATA.BIN",
  marks = "BPLAYER.BIN",
  pictures = "P2D_DATA",
  common = { holes = 2 }, -- pictures that all plates share; those of dust and putty are with them and with the tools
  tools = {
    [884] = { kind = 0, power = 12, every = 4 },
    [885] = { kind = 1, power = 20, ring = 20, every = 20, rest = 16 },
    [886] = { kind = 2, power = 100, rest = 16 },
    [887] = { kind = 3, power = 36, wait = 40, cells = 4, picture = 0 },
    [888] = { kind = 3, power = 24, wait = 40, cells = 15, picture = 1 },
    [889] = { kind = 4, power = 4, every = 4 },
    [890] = { kind = 5, still = { 2, 4 }, moving = { 4, 8 } },
    [891] = { kind = 5, still = { 8, 16 }, moving = { 24, 32 }, deep = true },
  },
  -- stylua: ignore
  virus = { -- x, y in 8 px of the 60 that cover the screen while time passes (0x02262AAC)
    2, 5, 2, 7, 2, 9, 2, 11, 2, 13, 2, 15, 2, 17, 5, 4, 5, 18, 8, 3, 8, 19, 11, 2,
    11, 20, 14, 1, 14, 21, 17, 2, 17, 20, 20, 3, 20, 19, 23, 4, 23, 18, 26, 5, 26, 7, 26, 9,
    26, 11, 26, 13, 26, 15, 26, 17, 5, 6, 5, 8, 5, 10, 5, 12, 5, 14, 5, 16, 8, 5, 8, 17,
    11, 4, 11, 18, 14, 3, 14, 19, 17, 4, 17, 18, 20, 5, 20, 17, 23, 6, 23, 8, 23, 10, 23, 12,
    23, 14, 23, 16, 8, 7, 8, 15, 11, 6, 11, 16, 14, 5, 14, 17, 17, 6, 17, 16, 20, 7, 20, 15,
  },
  -- Texts, 1000 x archive + file: `lab` the DigiLab and the list of plates, `view` one plate, `menu` words that several
  -- pages share, `says` what Terriermon and Lopmon say (4000 + its number is what the program calls it)
  texts = { lab = 1008, view = 1013, menu = 1007, group = 1006, own = 1001, places = 1003, says = 3020 },
  -- Sprites; for the panel of the tools and those that hold them see `buttons`
  sprites = {
    door = 2475,
    whole = 2477, -- sparks when all is repaired
    points = 2483, -- digits of the Tamer Rating
    missed = 2484, -- digits of what was missed
    ring = 2485,
    panel = 2486,
    virus = 2487,
    digits = 2488,
    explosion = 2489,
    hearts = 2491,
    heart = 2492,
    time = 2493,
    seconds = 2494,
    stars = 2496,
    burst = 2497,
    terriermon = 2498,
    working = 2499, -- signs: "Lopmon is working..." and so on
    saved = 2500,
    results = 2501,
    start = 2502,
    finish = 2503,
    late = 2504,
    touch = 2505,
    lopmon = 2506,
    success = 2507,
    failed = 2508,
    pictures = { 2509, 2510, 2511, 2512 }, -- Lopmon at work
    complete = 2513,
    foam = 2482,
    chips = 2514,
  },
  -- Pictures of 256 x 256 px in the archive of the plates: Terriermon laughs, Terriermon lies there, Lopmon
  large = { success = 5, failed = 6, complete = 7 },
  held = { [0] = 2467, 2495, 2478, 2473, 2474, 2469 }, -- what is seen under the stylus, by the kind of the tool
  -- Pictures of the size of a screen: what is behind the plate and its frame, the doors, the upper screen, the results
  -- and the Tamer Rating
  sheets = { ground = 98, frame = 99, doors = 100, upper = 101, results = 118, rating = 109 },
  -- How Terriermon or Lopmon looks with each sentence, the first is number 54 (0x02262D74)
  -- stylua: ignore
  poses = {
    1, 4, 2, 2, 4, 3, 7, 5, 5, 5, 4, 6, 3, 9, 4, 5, 6, 7, 3, 8, 4, 1, 10, 2, 7, 8, 11, 11, 12, 4, 8, 1, 2, 3, 8,
    3, 1, 4, 4, 4, 4, 3, 12, 12, 1, 2, 4, 12, 12, 1, 2, 1, 2, 1, 6, 1, 3,
  },
  -- Which of them may interrupt which while one plays: the first the others (0x02262770)
  -- stylua: ignore
  order = { 73, 74, 75, 76, 77, 78, 72, 70, 71, 69, 57, 61, 62, 63 },
  -- What is said when so many seconds are left, by the seconds of the plate
  warnings = {
    [120] = { [80] = 73, [40] = 75, [10] = 78 },
    [90] = { [60] = 74, [30] = 76, [10] = 78 },
    [60] = { [40] = 75, [20] = 77, [10] = 78 },
    [30] = { [20] = 77, [10] = 78 },
  },
  -- Tunes and effects of the pages
  tunes = { list = 0, play = 42 },
  sounds = {
    ok = 1,
    back = 2,
    box = 4,
    sign = 9,
    count = 20,
    doors = 208,
    open = 209,
    closed = 210,
    heart = 212,
    explosion = 214,
    tool = 215,
    gone = 216,
    late = 217,
    finish = 223,
    laser = 244,
    hammer = 218,
    putty = 225,
    file = 226,
    filed = 245,
    done = 230,
    success = 233,
    failed = 234,
    out = 240,
    into = 241,
    says = 243,
    stamp = 258,
    stamped = 259,
    arrives = 262,
    counted = 265,
    vanish = 266,
    shines = 268,
    wipe = 270,
  },
  -- Which movement of the panel shows a tool: chosen, and not
  buttons = {
    [884] = { 2, 3 },
    [885] = { 4, 5 },
    [886] = { 6, 7 },
    [887] = { 8, 9 },
    [889] = { 10, 11 },
    [890] = { 12, 13 },
    [888] = { 18, 19 },
    [891] = { 20, 21 },
  },
  bits = { [0] = 2479, 2480, 2481, 2514 }, -- splinters of crystals, by how hard the plate is
  -- How things move, one value for each step (melonDS): `leaves` a picture of Lopmon's work, x; `comes` and `goes` the
  -- rows of the results, and `comes` the Tamer Rating, px beside their place; `opening` and `closing` the left edge of the
  -- doors, the right one is at 255 - x
  -- stylua: ignore
  moves = {
    leaves = {
      112, 97, 82, 68, 54, 41, 28, 16, 4, -7, -17, -28, -37, -47, -55, -64, -71, -79, -85, -92, -97, -103, -107, -112,
      -115, -119, -121, -124, -125, -127, -127, -128,
    },
    comes = {
      243, 230, 218, 207, 195, 184, 173, 162, 152, 142, 132, 122, 113, 104, 95, 87, 79, 71, 64, 56, 49, 43, 36, 30, 24,
      19, 14, 9, 4, 0, -4, -7, -11, -14, -17, -20, -22, -25, -26, -28, -29, -30, -31, -31, -32, -31, -31, -30, -29, -28,
      -26, -25, -22, -20, -17, -14, -11, -7, -4, 0,
    },
    goes = {
      4, 7, 11, 14, 17, 20, 22, 25, 26, 28, 29, 30, 31, 31, 32, 31, 31, 30, 29, 28, 26, 25, 22, 20, 17, 14, 11, 7, 4, 0,
      -4, -9, -14, -19, -24, -30, -36, -43, -49, -56, -64, -71, -79, -87, -95, -104, -113, -122, -132, -142, -152, -162,
      -173, -184, -195, -207, -218, -230, -243, -256,
    },
    -- { from this step on, x }, ... ; heard: when the effect comes that they are open or closed
    opening = {
      heard = 32,
      { 10, 121 }, { 13, 113 }, { 16, 105 }, { 18, 97 }, { 20, 89 }, { 22, 81 }, { 23, 73 }, { 24, 65 }, { 26, 57 },
      { 27, 49 }, { 28, 41 }, { 29, 33 }, { 30, 25 }, { 32, 17 }, { 33, 9 }, { 34, -7 },
    },
    closing = {
      heard = 16,
      { 6, 9 }, { 8, 17 }, { 9, 25 }, { 10, 33 }, { 11, 41 }, { 12, 49 }, { 13, 65 }, { 14, 73 }, { 15, 89 }, { 16, 105 },
      { 17, 113 }, { 18, 129 },
    },
  },
  -- What src/restore.lua hears -> the effect; every: again after so many steps as long as the tool is held, the numbers
  -- in turn
  effects = {
    ["laser.nothing"] = { 0xF8, every = 20 },
    ["laser.crystals"] = { 0xF4, every = 20 },
    ["laser.plate"] = { 0xF6, every = 20 },
    ["laser.hurt"] = { 0xF6, every = 20 },
    hammer = { 0xF7 },
    ["hammer.crystals"] = { 0xDA },
    ["hammer.plate"] = { 0xDB },
    ["hammer.hurt"] = { 0xDB },
    pick = { 0x108 },
    ["pick.crystals"] = { 0x107 },
    ["pick.plate"] = { 0x10D },
    ["pick.hurt"] = { 0x10D },
    hurt = { 0xDE },
    crystal = { 0xDD },
    putty = { 0xE1 },
    file = { 0xE2, 0xF5, every = 17 },
    beside = { 0xF9, every = 20 },
    wipe = { 0xE4, 0xE5, every = 17 },
    ["wipe.nothing"] = { 0xE4, 0xE5, every = 17 },
    ["wipe.deep"] = { 0x10E, 0x10F, every = 17 },
    ["wipe.deep.nothing"] = { 0x10E, 0x10F, every = 17 },
    virus = { 0x26 },
    hurry = { 0xD3 },
  },
}
