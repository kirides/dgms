-- Battle screen layout. Anchors are fractions of the view (0..1) plus pixel offsets, so the
-- layout follows any width from 4:3 to 21:9. Rearrange freely; the battle scene reads only this.
return {
  wheel = {
    anchor = { 0, 1 },
    offset = { 95, -88 }, -- centre of the command wheel (bottom-left)
    -- its look (src/ui/battle/wheel.lua), px: the glass in the middle, the ring farthest out, how far from the middle
    -- the plates stand (sideways, up and down); size of a plate, its cut corners, how far it comes out when it is
    -- chosen and in how many seconds
    radius = 36,
    outer = 55,
    reach = { 61, 56 },
    plate = {
      w = 54,
      h = 28,
      cut = 8,
      nick = 3,
      out = 4,
      time = 0.08,
      letters = { 13, 11.5, 10, 8.5, classic = { "small", "tiny" } },
    },
    letters = { 24, 21, 18, 15, 12, classic = { "talk", "normal", "small" } },
    font = "assets/fonts/Oxanium-Bold.ttf",
    turn = { 0.25, -0.4 },
    pulse = 5,
    asleep = 0.35, -- radians a second of the two rings; how the chosen one glows; while nothing can be chosen
    colours = {
      bright = { 0.72, 0.96, 1 },
      glow = { 0.1, 0.6, 1 },
      ring = { 0.12, 0.52, 1 },
      line = { 0.35, 0.8, 1 },
      dark = { 0.01, 0.04, 0.14 },
      shade = { 0, 0.03, 0.12, 0.6 },
      band = { 0.01, 0.09, 0.32, 0.85 },
      glass = { { 0.03, 0.2, 0.46, 0.95 }, { 0.01, 0.04, 0.16, 0.95 } },
      plate = { { 0.13, 0.5, 0.95 }, { 0.03, 0.14, 0.52 } },
      letters = { 1, 1, 1 },
      edge = { 0.01, 0.07, 0.3 },
      hint = { 0.72, 0.92, 1 },
      hot = { { 1, 0.86, 0.36 }, { 1, 0.5, 0.05 } },
      hotPlate = { { 1, 0.66, 0.12 }, { 0.72, 0.25, 0.02 } },
      hotEdge = { 0.36, 0.12, 0 },
    },
    center = { id = "skill", label = "battle.skill" },
    -- dir = the direction that picks the button; angle in degrees (0 = right, -90 = up)
    buttons = {
      { id = "guard", label = "battle.guard", dir = "up", angle = -90 }, -- only in games that have it (game.protect)
      { id = "move", label = "battle.move", dir = "right", angle = 0 },
      { id = "item", label = "battle.item", dir = "left", angle = 180 },
      { id = "run", label = "battle.run", dir = "down", angle = 90 },
    },
    -- over the wheel, in games that have them (game.autoAndChange): how far up their upper edge is from its middle
    more = {
      { id = "change", label = "battle.swap", key = "tab_prev" },
      { id = "auto", label = "battle.auto", key = "tab_next" },
    },
    -- on the page for moving, in games that change there (game.swapOnMove)
    swap = { { id = "swap", label = "battle.swap", key = "menu" } },
    -- w: the least width, a plate grows with its key and word; room: for one plate, for two together, clear of the one who
    -- stands there; edge: from the edge of the view; pad: beside the words, between key and word
    small = { w = 62, h = 20, gap = 4, up = 98, left = 27, room = { 95, 150 }, edge = 4, pad = { 6, 4 } },
  },
  -- skill list; touch: height of a row for a finger; the offset is its lower left corner;
  -- range: what is kept free at the right for the places a skill reaches, its effect and its MP; mp: how much of it
  -- the MP take; head: the line above the skills that names those two
  -- larger: how much more the list and that part of it get for the larger letters on a touch screen
  -- pad: from the frame to the chosen row, sideways and up or down; less, and it covers the cut corners of the frame
  skills = {
    anchor = { 0, 1 },
    offset = { 183, -52 },
    width = 214,
    row = 17,
    touch = 28,
    range = 95,
    mp = 26,
    head = 9,
    larger = { 16, 7 },
    pad = { 5, 7 },
  },
  -- the button A for a finger, px: what counts as it; its size; its place in the looks of the original
  thumb = { r = 42, shown = 27, right = 46, bottom = 74 },
  -- fast forward there, its middle from the lower right corner
  fast = { x = 114, y = 98, r = 24, shown = 19 },
  -- for a finger: A, B and fast forward, their middles from the lower right corner; the cross of directions, which
  -- stands in the place of the wheel once a command is chosen; r: what counts as each; how much of the width is kept
  -- free for A and B, and the least width of a card then
  touch = {
    a = { x = 42, y = 44, r = 30 },
    b = { x = 82, y = 25, r = 21, shown = 17 },
    fast = { x = 86, y = 65, r = 18, shown = 15 },
    cross = { r = 58, shown = 46 },
    corner = 100,
    team = 100, -- the least width of the team where the cards stand beside A
    least = 110,
  },
  -- row along the bottom; stacked at the right when they would be narrower than `least`
  party = { anchor = { 0, 1 }, offset = { 196, -44 }, width = 136, height = 38, gap = 6, least = 120 },
  -- the cards, the turn order and the other frames of "classic" (src/ui/battle/pieces.lua), which go with the colours
  -- of the wheel: each from the colour above to that below
  pieces = {
    card = { { 0.05, 0.19, 0.46, 0.92 }, { 0.01, 0.06, 0.22, 0.95 } },
    empty = { { 0.02, 0.08, 0.2, 0.8 }, { 0.01, 0.03, 0.1, 0.8 } },
    active = { { 0.5, 0.26, 0.03, 0.95 }, { 0.2, 0.08, 0.02, 0.95 } },
    list = { { 0.03, 0.12, 0.32, 0.95 }, { 0.01, 0.05, 0.17, 0.97 } },
    row = { { 0.72, 0.36, 0.02, 0.95 }, { 0.72, 0.36, 0.02, 0.15 } },
    tile = { { 0.1, 0.4, 0.8, 0.95 }, { 0.02, 0.1, 0.36, 0.95 } },
    foe = {
      edge = { 1, 0.55, 0.6 },
      glow = { 1, 0.1, 0.2 },
      plate = { { 0.62, 0.08, 0.18, 0.95 }, { 0.24, 0.01, 0.08, 0.95 } },
    },
    hp = { 0.3, 0.92, 0.45 },
    danger = { 1, 0.45, 0.25 },
    low = 0.25,
    sp = { 0.35, 0.68, 1 },
    enemy = { 1, 0.32, 0.5 }, -- low: "danger" from this share of the HP on
  },
  -- the page "Relief Digimon": the largest width of a plate and its height, between them, inside the frame, from the edges of
  -- the view, between the rows (what each gives to its neighbours), a button; what the turn order and the button A need at the
  -- right; seconds two cards need to trade places; how faint the light on the chosen one gets
  change = {
    width = 84,
    height = 74,
    gap = 4,
    pad = 8,
    edge = 8,
    support = 15,
    button = 22,
    rail = 46,
    touch = 100,
    time = 0.25,
    pulse = 0.55,
    title = { 1, 1, 1 },
    lends = { 1, 0.8, 0.4 },
  },
  turnRail = { anchor = { 1, 0 }, offset = { -34, 8 }, size = 26, count = 7 },
  enemyBar = { anchor = { 0, 0 }, offset = { 0, 8 }, width = 240 }, -- above the only enemy
  enemyHpWidth = 46, -- small bars over each enemy's head
  -- The bars run to the new HP and MP, in every look (src/ui/battle/gauge.lua): in how many seconds, and after which
  -- share of them they are fastest: `soft` for next to no damage, `hard` for a blow of `heavy` or more of all the HP
  drain = { time = 0.3, soft = 0.5, hard = 0.05, heavy = 0.5 },
  -- The end of a won battle (src/ui/battle/summary.lua). Seconds: until the battle is gone, when the rows begin to come,
  -- how much later each one, how long one slides, when the bars begin to run and how long they do; then how long a bar
  -- flashes, a level is larger and "LEVEL UP!" stands. Px: height of a row at most, of a bar and its width at most,
  -- letters of the level and room for them, what was won, and from which width of the view on that stands at the right.
  summary = {
    out = 0.35,
    rows = 0.25,
    step = 0.05,
    slide = 0.22,
    fill = 0.65,
    run = 1.5,
    flash = 0.35,
    pop = 0.25,
    shout = 0.8,
    row = 47,
    bar = 7,
    barWidth = 300,
    level = 26,
    levelWidth = 104,
    won = 150,
    wide = 590,
    -- "classic": like the page RESULT of the originals. wash: over the background, `far` as strong at the right; ink:
    -- around letters; had, hot: of a bar what was there and what is new, hot is also for new levels; top: of one that
    -- cannot grow; lines: how strong the fine lines are; shout: "LEVEL UP!"
    look = {
      wash = { 0.2, 0.59, 0.84 },
      far = 0.35,
      lines = 0.12,
      ink = { 0.035, 0.21, 0.43 },
      trough = { 0.035, 0.21, 0.43 },
      plate = { { 0.48, 0.83, 0.95 }, { 0.27, 0.69, 0.91 } },
      edge = { 1, 0.83, 0.18 },
      rim = { 0.82, 0.42, 0 },
      hot = { 1, 0.94, 0.29 },
      had = { 0.55, 0.94, 0.48 },
      top = { 1, 0.75, 0.1 },
      hint = { 0.92, 0.98, 1 },
      dim = { 0.72, 0.77, 0.84 },
      shout = { 1, 0.5, 0.2 },
    },
  },
  message = { anchor = { 0, 0 }, offset = { 10, 8 }, width = 290 }, -- top left, where nobody stands
  -- The team stands at the bottom left and looks at the enemies at the top right. Each side has five places on a line;
  -- x and y of the feet as fractions of the view, left to right, because skills reach the neighbours of their target.
  -- minX keeps clear of the wheel, right of the turn order, in px from the edges.
  partyLine = { from = { 0.23, 0.62 }, to = { 0.62, 0.85 }, minX = 140 },
  enemyLine = { from = { 0.49, 0.41 }, to = { 0.88, 0.57 }, right = 84 },
  partyDir = "upright", -- the team is seen from behind, with its walking sprites
  enemyDir = "downleft", -- enemies with walking sprites (a setting) look at the team
  walkerZoom = 2, -- one of their pixels on the screen
  backdropZoom = 2, -- battle picture, aligned at the bottom so that the ground reaches up to the enemies
  -- behind: how far behind them the second row stands, in games that have one (law.rear)
  step = { far = 26, time = 0.25, behind = 46 }, -- the one whose turn it is steps forward this many px, in this many seconds
  -- the player directs the team from behind while a command is chosen: place from the middle of the team in px, seconds
  -- to come and to go
  tamer = { at = { -34, 42 }, minX = 204, come = 0.25, go = 0.7 },
  -- where a skill or an item will reach while its target is chosen: places on the ground { half width, half height }
  -- and everyone it hits. glow: how strong, around and on them, and how much it goes up and down; `around` in px.
  -- Of a giant only the parts that are hit glow, `part` times as strong and with edges `soft` px wide
  aim = {
    color = { 0.16, 0.56, 1 },
    place = { 34, 10 },
    ground = 0.5,
    around = { 2, 4 },
    edge = 0.37,
    soft = 16,
    part = 1.2,
    body = 0.46,
    pulse = 0.8,
    speed = 6,
  },
  spriteSize = 96, -- enemies of up to half of it are shown twice as large, the others pixel by pixel
  besideWalkers = 48, -- the same for enemies without a walking sprite, when the others are shown with theirs
  -- Several enemies: where they are too wide for enemyLine it begins further to the left, up to `left` of the view, and
  -- `lower` of it further down; what is still too large is made smaller, all of them alike and at most to `least`.
  -- overlap: how much wider than the way to its neighbour one may be, since few pictures are full up to their edges.
  -- Px: at the top with the HP over them, the same where the message is, and what stays free at the left
  crowd = { left = 0.36, lower = 0.04, overlap = 1.4, least = 0.4, top = 18, message = 46, edge = 150 },
  lowest = 0.64, -- how far down the feet of the only enemy may be when it is tall
  -- The only enemy of a story battle in its battle art: zoom times as large as others, as far as there is room between
  -- top (px, below its bar) and lowest (its feet, like the one above: the taller, the nearer to the team). In whole px
  -- of the screen if it is at least `least` times as large then
  boss = { zoom = 1.5, top = 40, lowest = 0.8, least = 1.1 },
  fxZoom = 1.5, -- pictures of skills; a DS sprite is 64 pixels high
  -- How a battle begins (src/ui/battle/opening.lua), in seconds; taken from a recording of the original, which waits
  -- longer in white.
  opening = {
    -- The map turns white, stays white, and the battle comes out of it. On the original it stands still for half a
    -- second first and turns white in 0.15 s, while the upper screen fades to black; without that screen it looked as
    -- if the game was stuck.
    still = 0,
    flash = 0.5,
    white = 0.1,
    clear = 0.3,
    hush = { 0.3, 0.5 }, -- the tune of the place fades out: from when on and how long; that of the battle
    -- begins once the white is gone
    spin = 0.65,
    turns = 2.5,
    far = 6, -- the words come spinning, from so many times their size
    stand = 0.5,
    leave = 0.7, -- they stand (where the scan needs the same screen), and spin out
    open = 0.2,
    clears = 0.5, -- the frame unfolds, and the light in it goes
    away = 1.1, -- where the words have a screen of their own, they spin out so long after the scan has begun
    -- the scan of each enemy in sixtieths of a second (game.scanning, measured in melonDS): from the frame to the first
    -- sight, then from each sight on: a white shape, its scan data stand, it has its colours, the sight goes; the next
    -- one comes after `each`, the cards so long after the last sight
    scanning = { ready = 36, shape = 15, found = 36, colour = 84, gone = 96, each = 138, cards = 159 },
    roll = 0.06, -- how long one of the rolling numbers is shown
  },
}
