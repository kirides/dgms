-- The story flags of Digimon World DS by name. Mods get them as mod.flags.NAME (docs/modding.md); the game itself sets
-- and asks them in its scripts. The story comes in the order in which it sets them, as tests/story.lua plays it.
-- A flag that says somebody was beaten, found or told something stays set for good unless it says otherwise.
-- Not here: from 0x640 on, one flag for each species says whether the player has had it.
local F = {
  -- The beginning -------------------------------------------------------------------------------------------------------
  STORY_BEGUN = 0x279, -- pulled out of the computer room into the Digital World
  GIRL = 0x68, -- the player is a girl
  DATA_FOREST_AWAKE = 0x6B, -- woke up in Data Forest and follows the Digimon seen there
  UNION_SHOWN = 0x6C, -- was told the way to the union
  DIGI_FARM_SEEN = 0xA6, -- somebody showed their farm
  REGISTRATION_ASKED = 0x6D, -- has to register as a tamer
  TAMER_REGISTERED = 0x8F,
  PARTNER_OFFERED = 0xA5, -- may choose the first partner
  PARTNER_KOROMON = 0xA2, -- which one it is; they also pick wild groups in Data Forest
  PARTNER_TANEMON = 0xA3,
  PARTNER_TSUNOMON = 0xA4,
  DIGIVICE_RECEIVED = 0x6E,
  TRAINING_BEGUN = 0x6F, -- the observer has explained how to be a tamer
  TRAVEL_GATE_EXPLAINED = 0x70, -- on the way to Data Forest for the first time
  DATA_FOREST_DONE = 0x71, -- done with the first task there, and off to the own farm
  FARM_GATE_EXPLAINED = 0x72,
  GABUMON_SEARCH = 0x73, -- Calumon asks for Gabumon, who is in Data Forest; the farm has a name
  FARM_NAMED = 0x91,
  GABUMON_ERRAND = 0x74, -- Gabumon wants something from deeper in the forest
  OGREMON_BEATEN = 0x75, -- Data Forest
  GABUMON_FOUND = 0x76, -- has what it wanted; opens a shop later
  NOBLE_TAMER_ASKED = 0x77, -- Calumon says what the farm needs a noble tamer for
  DIGI_CAKE_ASKED = 0x78, -- Calumon wants a Digi-Cake from Training Peak

  -- Training Peak, Steamy Jungle, Sheer Valley, Drain Tunnel, Chrome Mine --------------------------------------------------
  YUJI_MET = 0x7A,
  DIGI_CAKE_FOUND = 0x79,
  BLACK_AGUMON_ASKED = 0x7B, -- off to the one on Training Peak who calls everybody weak
  CARD_KEY_FOUND = 0x85, -- Training Peak
  CARD_KEY_USED = 0x86,
  BLACK_AGUMON_LOST = 0x7C, -- lost against it the first time
  BLACK_AGUMON_BEATEN = 0x7D,
  BLACK_AGUMON_LOST_AGAIN = 0x7E, -- lost against it the second time
  BLACK_AGUMON_BEATEN_AGAIN = 0x7F, -- it tells where Pandamon is
  RANK_BRONZE = 0x92, -- Bronze Tamer, and looks for Phil
  ELLIE_ASKED = 0x93, -- somebody has seen Biyomon, the partner of Ellie
  STEAMY_JUNGLE_KNOWN = 0x90, -- Ellie went there
  ELLIE_RESCUE = 0x96, -- the observer sends the player after her
  STEAMY_JUNGLE_SCREAM = 0x8B, -- heard somebody scream there; cleared for a moment when Ellie is found
  ELLIE_RESCUED = 0x8C,
  FORBIDDEN_LAND_ASKED = 0x94, -- somebody in Digi-Central has heard of Chrome Mine
  PANDAMON_LOST = 0x8E, -- a wrong answer in the quiz in Sheer Valley
  PANDAMON_QUIZ_WON = 0x8D,
  MIRACLE_EGG_ASKED = 0x95, -- the way to Drain Tunnel
  DRAIN_VALVE_1 = 0x252, -- the valves that turn off the water in Drain Tunnel
  DRAIN_VALVE_2 = 0x253,
  DRAIN_VALVE_3 = 0x254,
  DRAIN_VALVE_4 = 0x255,
  DRAIN_VALVE_5 = 0x256,
  DRAIN_VALVE_6 = 0x257,
  DRAIN_WATER_SEEN = 0x258, -- the water that is in the way
  PLATINUM_SUKAMON_LOST = 0x82, -- lost against it in Drain Tunnel
  PLATINUM_SUKAMON_BEATEN = 0x81, -- has the Miracle DigiEgg, opens Chrome Mine
  CHROME_MINE_ENTERED = 0x83,
  PHIL_FOUND = 0x84, -- end of Chrome Mine; from now on Digimon can degenerate

  -- Pagumon -------------------------------------------------------------------------------------------------------------
  RANK_SILVER = 0x97, -- Silver Tamer, and Pagumon comes to the farm
  PAGUMON_ON_FARM = 0x9B, -- it wants no tamer
  PAGUMON_JUNGLE_WISH = 0x242, -- wants to go to Steamy Jungle
  PAGUMON_RAN_OFF = 0x243, -- in Steamy Jungle
  PAGUMON_HURT = 0x244,
  ANTIDOTE_FOUND = 0x245,
  PAGUMON_HEALED = 0x246,
  PAGUMON_HOME = 0x247,
  ELLIE_GIFT_PLANNED = 0x9C, -- Pagumon wants to give Ellie something from Packet Swamp
  WHIRLPOOLS_EXPLAINED = 0xDA, -- Packet Swamp
  SHOGUN_GEKOMON_LOST = 0xDB,
  SHOGUN_GEKOMON_BEATEN = 0xDC, -- Packet Swamp
  STAR_PIECE_FOUND = 0x9D,
  ELLIE_GIFT_GIVEN = 0x99,
  DEVIMON_MET = 0x9E, -- who hates humans
  ELLIE_KIDNAPPED = 0x89, -- by Devimon, in Drain Tunnel
  DEVIMON_BEATEN = 0x8A,
  PAGUMON_REBIRTH = 0x9F, -- who Pagumon may have been before
  BAIHUMON_CALLS = 0x248,
  BAIHUMON_HEARD = 0x249, -- has said who Pagumon was
  PAGUMON_REMEMBERS = 0x24A,
  PAGUMON_ALONE = 0xA0, -- wants to think
  PAGUMON_LEFT = 0xA1, -- went to Mangrove Woods
  MANGROVE_WOODS_DONE = 0x80, -- knows a place full of fossils from a dream
  ANCIENT_CANYON_KNOWN = 0xDD,
  ANCIENT_CANYON_MEMORY = 0x88, -- Pagumon has been there before
  ANCIENT_CANYON_SHACK = 0x184, -- somebody comes out of it
  ANCIENT_CANYON_DONE = 0x87, -- Jijimon and Babamon have helped
  PAGUMON_TRUSTS = 0xF3, -- calls the player its tamer
  CHROME_MINE_AGAIN = 0x24B, -- with Pagumon
  CHROME_MINE_INVESTIGATED = 0x283, -- others look around there, too
  CORE_PIECE_FOUND = 0x24C,
  CORE_PIECE_CHECKED = 0x24D, -- Calumon says it is safe, but works only once

  -- The Bad Tamers ------------------------------------------------------------------------------------------------------
  JUNK_FACTORY_KNOWN = 0x98,
  JUNK_FACTORY_DONE = 0x284, -- after the first visit
  BAIHUMON_DONE = 0xF4, -- the first observer has nothing more to teach
  RANK_GOLD = 0xDE, -- Gold Tamer, and off to Sky Palace
  SKY_PALACE_ENTERED = 0xF2,
  SKY_PALACE_DONE = 0xF0, -- no more virus
  TROPICAL_ISLES_ASKED = 0xDF,
  TROPICAL_ISLES_DONE = 0xF1,
  UNKNOWN_TAMER_REPORTED = 0xE0,
  TAMER_MEETING_CALLED = 0xF5, -- at Tamer Plaza
  TAMER_MEETING_DONE = 0xE1,
  JUNK_FACTORY_AGAIN = 0xE3, -- the second visit, alone
  JUNK_FACTORY_GUARDS_BEATEN = 0xF6,
  TRAIN_GONE = 0xF7, -- they get away on GranLocomon
  TRAIN_DIRECTION_SEEN = 0xF8,
  CODE_KEYS_ASKED = 0xF9, -- three keys are needed
  CODE_KEY_1 = 0xFB,
  CODE_KEY_2 = 0xFC,
  CODE_KEY_3 = 0xFD,
  CODE_KEYS_USED = 0xFE,
  JUNK_FACTORY_CLEARED = 0xFA,
  HARD_MOUNTAINS_ASKED = 0xE8, -- to find the boss of the Bad Tamers
  HARD_MOUNTAINS_ENTERED = 0xE5,
  HARD_MOUNTAINS_DONE = 0xE4, -- the boss gets away
  UNDERSEA_CHASE = 0xE6,
  UNDERSEA_DRIVE_DONE = 0xE7,
  LAVA_RIVER_ASKED = 0xE2, -- to help Zhuqiaomon
  LAVA_RIVER_DONE = 0xE9, -- the Bad Tamers have given up

  -- To Tamer King -------------------------------------------------------------------------------------------------------
  TAMER_KING_GOAL = 0xEA, -- wants to be Tamer King
  KAIN_DEAL = 0xEB, -- Kain goes with Unknown-D to be number one
  RANK_PLATINUM = 0xEC, -- Platinum Tamer, and three tamers wait in the Digi-Arena
  ARENA_THREE_BEATEN = 0xFF,
  ARENA_THREE_BEATEN_AGAIN = 0x100, -- once more, later
  TAMERS_MISSING_ASKED = 0x102, -- keeps an eye on it for the observers
  TAMERS_MISSING = 0xED, -- Yuji, Kazuya and others are gone
  CALUMON_PANICS = 0x103,
  CORE_FIELD_ASKED = 0xEE, -- after Unknown-D
  ARMAGEDDEMON_BEATEN = 0x107, -- Core Field
  YUJI_BEATEN = 0x106, -- who was controlled by Alphamon
  CORE_FIELD_EXIT = 0x104, -- one friend is free again
  KAZUYA_BEATEN = 0x105,
  CHRONOMON_REVEALED = 0x409, -- who sleeps in the Healing Plant
  HEALING_PLANT_BATTLE = 0x404, -- cleared at the start of the game
  LAST_BATTLE = 0x233, -- against Chronomon; cleared in Digi-Central
  STORY_DONE = 0x108, -- everybody goes home
  RANK_KING = 0x109, -- Tamer King
  HOME_AGAIN = 0x408, -- the scene after the credits

  -- After the story: the 7 demon lords ------------------------------------------------------------------------------------
  DAEMON_BEATEN = 0x27A, -- Hard Mountains; these are cleared when the player gives up the favour
  BEELZEMON_BEATEN = 0x27B, -- Sky Palace
  LEVIAMON_BEATEN = 0x27D, -- Tropical Isles
  BARBAMON_BEATEN = 0x27C, -- Lava River
  LILITHMON_BEATEN = 0x27E, -- Undersea Drive
  LUCEMON_BEATEN = 0x27F, -- Core Field, opens Destroyed Belt
  BELPHEMON_ASKED = 0x280, -- somebody at its door asks for help
  BELPHEMON_READY = 0x285, -- off to fight it
  BELPHEMON_BEATEN = 0x286,
  DEMON_LORDS_REFUSED = 0x287, -- gave up the favour once
  CHRONOMON_REMATCH_LOST = 0x288, -- Core Field
  CHRONOMON_REMATCH_WON = 0x289, -- has its data

  -- Areas ---------------------------------------------------------------------------------------------------------------
  -- Does the travel gate lead there? Set and cleared anew each time the player comes to Digi-Central, so use a flag of the
  -- story to know how far it is. The next ones say whether the player has been there.
  DATA_FOREST_OPEN = 0x20C,
  TRAINING_PEAK_OPEN = 0x20D,
  DRAIN_TUNNEL_OPEN = 0x20E,
  STEAMY_JUNGLE_OPEN = 0x20F,
  SHEER_VALLEY_OPEN = 0x210,
  CHROME_MINE_OPEN = 0x211,
  PACKET_SWAMP_OPEN = 0x212,
  MANGROVE_WOODS_OPEN = 0x213,
  ANCIENT_CANYON_OPEN = 0x214,
  JUNK_FACTORY_OPEN = 0x215,
  HARD_MOUNTAINS_OPEN = 0x216,
  UNDERSEA_DRIVE_OPEN = 0x217,
  SKY_PALACE_OPEN = 0x218,
  TROPICAL_ISLES_OPEN = 0x219,
  LAVA_RIVER_OPEN = 0x21A,
  CORE_FIELD_OPEN = 0x21B,
  DESTROYED_BELT_OPEN = 0x21C,
  DATA_FOREST_VISITED = 0x220,
  TRAINING_PEAK_VISITED = 0x221,
  DRAIN_TUNNEL_VISITED = 0x222,
  STEAMY_JUNGLE_VISITED = 0x223,
  SHEER_VALLEY_VISITED = 0x224,
  CHROME_MINE_VISITED = 0x225,
  PACKET_SWAMP_VISITED = 0x226,
  MANGROVE_WOODS_VISITED = 0x227,
  ANCIENT_CANYON_VISITED = 0x228,
  JUNK_FACTORY_VISITED = 0x229,
  HARD_MOUNTAINS_VISITED = 0x22A,
  UNDERSEA_DRIVE_VISITED = 0x22B,
  SKY_PALACE_VISITED = 0x22C,
  TROPICAL_ISLES_VISITED = 0x22D,
  LAVA_RIVER_VISITED = 0x22E,
  CORE_FIELD_VISITED = 0x22F,
  DESTROYED_BELT_VISITED = 0x230,

  -- Things lying around, taken once ---------------------------------------------------------------------------------------
  ITEM_CENTRAL = 0xB1,
  ITEM_SHOP = 0xB2,
  ITEM_BACK_ROOM = 0xB3,
  ITEM_DATA_FOREST = 0xB4,
  ITEM_TRAINING_PEAK = 0xB5,
  ITEM_DRAIN_TUNNEL_1 = 0xAA,
  ITEM_DRAIN_TUNNEL_2 = 0xAB,
  ITEM_STEAMY_JUNGLE_1 = 0xA8,
  ITEM_STEAMY_JUNGLE_2 = 0xA9,
  ITEM_SHEER_VALLEY_1 = 0xAC,
  ITEM_SHEER_VALLEY_2 = 0xAD,
  ITEM_CHROME_MINE_1 = 0xAE,
  ITEM_CHROME_MINE_2 = 0xAF,
  ITEM_CHROME_MINE_3 = 0xB0,
  ITEM_PACKET_SWAMP_1 = 0xB6,
  ITEM_PACKET_SWAMP_2 = 0xB7,
  ITEM_PACKET_SWAMP_3 = 0xB8,
  ITEM_MANGROVE_WOODS_1 = 0xB9,
  ITEM_MANGROVE_WOODS_2 = 0xBA,
  ITEM_ANCIENT_CANYON_1 = 0xBB,
  ITEM_ANCIENT_CANYON_2 = 0xBC,
  ITEM_JUNK_FACTORY_1 = 0xBD,
  ITEM_JUNK_FACTORY_2 = 0xBE,
  ITEM_JUNK_FACTORY_3 = 0xBF,
  ITEM_SKY_PALACE_1 = 0xC0,
  ITEM_SKY_PALACE_2 = 0xC1,
  ITEM_SKY_PALACE_3 = 0xC2,
  ITEM_TROPICAL_ISLES_1 = 0xC3,
  ITEM_TROPICAL_ISLES_2 = 0xC4,
  ITEM_TROPICAL_ISLES_3 = 0xC5,
  ITEM_HARD_MOUNTAINS_1 = 0xC6,
  ITEM_HARD_MOUNTAINS_2 = 0xC7,
  ITEM_UNDERSEA_DRIVE_1 = 0xC8,
  ITEM_UNDERSEA_DRIVE_2 = 0xC9,
  ITEM_LAVA_RIVER_1 = 0xCA,
  ITEM_LAVA_RIVER_2 = 0xCB,
  ITEM_LAVA_RIVER_3 = 0xCC,
  ITEM_LAVA_RIVER_4 = 0xCD,
  ITEM_CORE_FIELD_1 = 0xCE,
  ITEM_CORE_FIELD_2 = 0xCF,
  ITEM_CORE_FIELD_3 = 0xD0,
  ITEM_DESTROYED_BELT_1 = 0xD1,
  ITEM_DESTROYED_BELT_2 = 0xD2,
  ITEM_DESTROYED_BELT_3 = 0xD3,
  ITEM_DESTROYED_BELT_4 = 0xD4,

  -- Digi-Central --------------------------------------------------------------------------------------------------------
  ANDROMON_MET = 0x241,
  BACK_ROOM_ALLOWED = 0x9A, -- the back room of the shop, from Silver Tamer on
  TAMER_POINTS_EXPLAINED = 0x2A4,
  TAMER_REWARD_1 = 0x2A5, -- a reward for tamer points was taken
  TAMER_REWARD_2 = 0x2A6,
  TAMER_REWARD_3 = 0x2A7,
  TAMER_REWARD_4 = 0x2A8,
  TAMER_REWARD_5 = 0x2A9,
  TAMER_REWARD_6 = 0x2AA,
  TAMER_REWARD_7 = 0x2AB,
  TAMER_REWARD_8 = 0x2AC,
  TAMER_REWARD_9 = 0x2AD,
  TAMER_REWARD_10 = 0x2AE,
  TAMER_REWARD_11 = 0x2AF,
  TAMER_REWARD_12 = 0x2B0,
  TAMER_REWARD_13 = 0x2B1,
  TAMER_REWARD_14 = 0x2B2,
  TAMER_REWARD_LAST = 0x2B3, -- the medal
  PASSWORD_1_ENTERED = 0x302,
  PASSWORD_2_ENTERED = 0x303,
  PASSWORD_3_ENTERED = 0x304,
  PASSWORD_1_REWARD = 0x2FF, -- has what the password brings
  PASSWORD_2_REWARD = 0x300,
  PASSWORD_3_REWARD = 0x301,
  NEW_FARM_TYPE_1 = 0x29E, -- which kinds the observer offers while one chooses another farm
  NEW_FARM_TYPE_2 = 0x29F,
  NEW_FARM_TYPE_3 = 0x2A0,

  -- What the program needs for itself -------------------------------------------------------------------------------------
  -- They change all the time or only while the original starts. Mods should leave them alone.
  SYS_STARTUP_1 = 0x5F,
  SYS_STARTUP_2 = 0x61,
  SYS_STARTUP_3 = 0x62,
  SYS_STARTUP_4 = 0x66,
  SYS_STARTUP_5 = 0x67,
  SYS_NO_ARRIVAL_EFFECT = 0x232, -- the player comes into a place without the light around them
  SYS_FARM_REPORT_SEEN = 0x2B5,
  SYS_EFFECTS = 0x3EB, -- moving things of a scene stop when it is cleared
  SYS_NO_CONTROL = 0x3ED, -- the player cannot walk
  SYS_FARM_HUNGRY = 0x3EE, -- the food of the day was not enough
  SYS_SHOPS_DRAWN = 0x3F0, -- cleared: the shops get other goods
  SYS_DEFEATED = 0x3F1, -- lost a battle and wakes up in Digi-Central
  SYS_SCENE_1 = 0x3F8,
  SYS_SCENE_2 = 0x3F9,
  SYS_OPENING_1 = 0x3FE,
  SYS_OPENING_2 = 0x3FF,
  SYS_OPENING_3 = 0x400,
  SYS_OPENING_4 = 0x401,
  SYS_OPENING_5 = 0x402,
  SYS_OPENING_6 = 0x403,
  SYS_CREDITS_1 = 0x405,
  SYS_CREDITS_2 = 0x406,
}

-- Favours --------------------------------------------------------------------------------------------------------------
-- Each has three: QUEST_<name>_KNOWN, _ACCEPTED and _DONE. _READY: the Digimon on the farm can be told, and more for what
-- happens on the way.
local QUESTS = {
  [0] = "AUTOGRAPH",
  "HOT_DOG",
  "REUNION",
  "CONCERT",
  "GUILMON_BUN",
  "DIGIVICE_DELIVERY",
  "MESSAGE",
  "METAL_BRUSH",
  "PAPER",
  "LIGHT_EGG",
  "MEDICINE",
  "PILLOW",
  "GEAR",
  "DIGI_SEED",
  "INARIZUSHI",
  "LOVE_CHARM",
  "THIEF",
  "EXPERIMENTS",
  "COOL_SHIRT",
  "HORN",
  "KIWIMON_FRIEND",
  "KOTEMON_FRIEND",
  "DARTS",
  "CHROME_DIGIZOID",
  "SINCERITY_EGG",
  "SAMBA_CD",
  "PUDDING_RECIPE",
  "MICROPHONE",
  "GARBAGE",
  "TRAINING",
  "GHOST",
  "PANDAMON_QUIZ",
  "SLINGSHOT",
  "NATTO",
  "MAKEUP",
  "YAKITORI",
  "HERB_TEA",
  "IKKAKUMON_HAIR",
  "DIGI_OIL",
  "DENTAL_SET",
  "DIGI_MILK",
  "MUMMY_WRAP",
  "DIGI_CARROT",
  "D1_TICKET",
  "RETURN_CD",
  "DELIVERY",
  "BAD_NEWS",
  "DIGI_CREAM",
  "ODD_FIND",
  "LIE",
  "SNOWBOARD",
  "CHILLY_ICE",
  "DIGI_PEARL",
  "CONTACT_LENS",
  "DIGI_CAVIAR",
  "MAGMA_STONE",
  "JACKET",
  "SWORD",
  "ENERGY_PACK",
  "DEMON_LORDS",
}
local MORE = {
  AUTOGRAPH = { TOUMA_ASKED = 0x206, GAOMON_FOUND = 0x207, TAKEN = 0x208, READY = 0x209 },
  HOT_DOG = { TAKEN = 0x10A, READY = 0x10B },
  REUNION = { MET = 0x10C, READY = 0x10D },
  CONCERT = { HEARD = 0x10E, READY = 0x10F },
  GUILMON_BUN = { BAKER_ASKED = 0x110, FLOUR = 0x111, BUTTER = 0x112, TAKEN = 0x113, READY = 0x114 },
  DIGIVICE_DELIVERY = { DELIVERED = 0x115, READY = 0x116 },
  MESSAGE = { DELIVERED = 0x117, READY = 0x118 },
  METAL_BRUSH = { TAKEN = 0x119, READY = 0x11A },
  PAPER = { TAKEN = 0x11B, READY = 0x11C },
  LIGHT_EGG = { TAKEN = 0x11D, READY = 0x11E },
  MEDICINE = { TAKEN = 0x11F, READY = 0x120 },
  PILLOW = { TAKEN = 0x121, READY = 0x122 },
  GEAR = { TAKEN = 0x123, READY = 0x124 },
  DIGI_SEED = { TAKEN = 0x16D, READY = 0x16E },
  INARIZUSHI = { READY = 0x128 },
  LOVE_CHARM = { READY = 0x24E },
  THIEF = { CAUGHT = 0x129, READY = 0x12A },
  EXPERIMENTS = { SCANNED = 0x295, READY = 0x16C },
  COOL_SHIRT = { TAKEN = 0x16F, READY = 0x170 },
  HORN = { TAKEN = 0x171, READY = 0x172 },
  KIWIMON_FRIEND = { READY = 0x24F },
  KOTEMON_FRIEND = { READY = 0x250 },
  DARTS = { SCANNED = 0x293, READY = 0x174 },
  CHROME_DIGIZOID = { TAKEN = 0x175, UNUSED = 0x176, GIVEN = 0x177, READY = 0x178 },
  SINCERITY_EGG = { TAKEN = 0x179, READY = 0x17A },
  SAMBA_CD = { TAKEN = 0x17B, READY = 0x17C },
  PUDDING_RECIPE = { TAKEN = 0x185, READY = 0x186 },
  MICROPHONE = { TAKEN = 0x17D, LIED = 0x17E, READY = 0x17F },
  GARBAGE = { TAKEN = 0x187, READY = 0x188 },
  TRAINING = { READY = 0x251 },
  GHOST = { VOICE_HEARD = 0x189, MET = 0x18A, READY = 0x18B },
  PANDAMON_QUIZ = { WON = 0x18C, LOST = 0x18D, READY = 0x18E },
  SLINGSHOT = { SCANNED = 0x28D, DEAL = 0x18F, TAKEN = 0x190, READY = 0x191 },
  NATTO = { TAKEN = 0x192, READY = 0x193 },
  MAKEUP = { TAKEN = 0x194, READY = 0x195 },
  YAKITORI = { SCANNED = 0x291, READY = 0x197 },
  HERB_TEA = { TAKEN = 0x198, REFUSED = 0x199, READY = 0x19A },
  IKKAKUMON_HAIR = { SCANNED = 0x290, READY = 0x19C },
  DIGI_OIL = { TAKEN = 0x19D, READY = 0x19E },
  DENTAL_SET = { TAKEN = 0x19F, READY = 0x1A0 },
  DIGI_MILK = { TIP = 0x1A1, TAKEN = 0x1A2, READY = 0x1A3 },
  MUMMY_WRAP = { TAKEN = 0x1A4, READY = 0x1A5 },
  DIGI_CARROT = { TAKEN = 0x1A6, READY = 0x1A7 },
  D1_TICKET = { TAKEN = 0x181, LOST = 0x182, READY = 0x183 },
  RETURN_CD = { RETURNED = 0x1A8, READY = 0x1A9 },
  DELIVERY = { DELIVERED = 0x1AA, READY = 0x1AB },
  BAD_NEWS = { TOLD = 0x1AC, READY = 0x1AD },
  DIGI_CREAM = { TAKEN = 0x1AE, READY = 0x1AF },
  ODD_FIND = { SHOWN = 0x1B0, READY = 0x1B1 },
  LIE = { TOLD = 0x1B2, READY = 0x1B3 },
  SNOWBOARD = { TAKEN = 0x1B4, READY = 0x1B5 },
  CHILLY_ICE = { TAKEN = 0x1B6, READY = 0x1B7 },
  DIGI_PEARL = { TAKEN = 0x1B8, READY = 0x1B9 },
  CONTACT_LENS = { TAKEN = 0x1BA, READY = 0x1BB },
  DIGI_CAVIAR = { TAKEN = 0x1BC, READY = 0x1BD },
  MAGMA_STONE = { TAKEN = 0x1BE, READY = 0x1BF },
  JACKET = { CLEANED = 0x1C0, READY = 0x1C1 },
  SWORD = { SHARPENED = 0x1C2, READY = 0x1C3 },
  ENERGY_PACK = { TAKEN = 0x1C4, READY = 0x1C5 },
}
for n, name in pairs(QUESTS) do
  F["QUEST_" .. name .. "_KNOWN"] = 0x2BC + n
  F["QUEST_" .. name .. "_ACCEPTED"] = 0x12D + n
  F["QUEST_" .. name .. "_DONE"] = 0x1C9 + n
  for what, flag in pairs(MORE[name] or {}) do
    F["QUEST_" .. name .. "_" .. what] = flag
  end
end
return F
