-- The story flags of Digimon World Dawn and Dusk by name. Mods get them as mod.flags.NAME (docs/modding.md); the games
-- themselves set and ask them in their scripts. Both use the same numbers and tell the same story from two sides, so
-- one name stands for the same moment in both: `dawn` and `dusk` below. The other city's half never happens in a game.
-- A flag stays set for good unless it says otherwise.
-- Not here: flags 0xE74 to 0x1186 that no script asks for.
local both = {
  -- The beginning -----------------------------------------------------------------------------------------------------
  -- Dawn: the tournament from its first match on. Dusk: a training first, then the final.
  TRAINING_BEGUN = { dusk = 0x17E }, -- Thriller Ruins, before the tournament
  TRAINING_ASKED = { dusk = 0x17F },
  TRAINING_FIRST_PLACE = { dusk = 0x180 }, -- the way to the place to train
  TRAINING_SECOND_PLACE = { dusk = 0x181 },
  TRAINING_WARMED_UP = { dusk = 0x182 },
  TRAINING_NEWTON_BEATEN = { dusk = 0x183 },
  TRAINING_NEWTON_HURT = { dusk = 0x184 }, -- twisted a leg, and the others call for help
  TRAINING_VILEMON_BEATEN = { dusk = 0x185 },
  TRAINING_REPORT_ASKED = { dusk = 0x186 }, -- the chief has to hear about it
  TRAINING_REPORTED = { dusk = 0x187 },
  TRAINING_DONE = { dusk = 0x188 }, -- and back to the city
  TOURNAMENT_QUEST = { dawn = 0xD34, dusk = 0xD36 }, -- the very first quest of the list, taken by itself
  TOURNAMENT_ENTERED = { dawn = 0x64, dusk = 0x189 }, -- came to the DigiColiseum
  TOURNAMENT_LOBBY = { dawn = 0x65, dusk = 0x18A },
  TOURNAMENT_CHEERED = 0x51, -- watched a friend in the other group
  TOURNAMENT_WAIT_ROOM = { dawn = 0x66, dusk = 0x18B }, -- the whole union waits there
  TOURNAMENT_MATCH_1 = { dawn = 0x67 }, -- the matches of the own group
  TOURNAMENT_MATCH_2 = { dawn = 0x68 },
  TOURNAMENT_MATCH_3 = { dawn = 0x69 },
  TOURNAMENT_GROUP_WON = { dawn = 0x6A },
  TOURNAMENT_CHIEF_MET = { dawn = 0x6B, dusk = 0x18C }, -- the chief of the other union
  TOURNAMENT_FINAL_CALLED = { dawn = 0x6C, dusk = 0x18D },
  TOURNAMENT_FINAL_BEGUN = { dawn = 0x6D, dusk = 0x18E },
  TOURNAMENT_FINAL_FOUGHT = { dawn = 0x6E, dusk = 0x18F },
  TOURNAMENT_WON = { dawn = 0x6F, dusk = 0x190 }, -- the first one, for beginners
  TOURNAMENT_PRAISED = { dawn = 0x70, dusk = 0x191 },
  TOURNAMENT_LEFT = { dawn = 0x71, dusk = 0x192 },
  GIFT_PROMISED = { dawn = 0x72, dusk = 0x193 }, -- something waits at home
  FRIENDS_WAVED = { dawn = 0x73, dusk = 0x194 },
  FARM_CARD_RECEIVED = { dawn = 0x74, dusk = 0x195 }, -- the card for the first farm island
  FIRST_NIGHT = { dawn = 0x75, dusk = 0x196 }, -- went to bed; scenes without the player follow
  NIGHT_PLAZA = { dawn = 0x76, dusk = 0x197 },
  NIGHT_GATE = { dawn = 0x77, dusk = 0x198 },
  NIGHT_TERMINAL = { dawn = 0x78, dusk = 0x199 },
  NIGHT_STRANGER = { dawn = 0x79, dusk = 0x19A },
  NIGHT_GUARDS = { dawn = 0x7A, dusk = 0x19B }, -- cannot stop who comes
  NIGHT_ATTACK = { dawn = 0x7B, dusk = 0x19C },
  CITY_LOCKED = 0xC9D, -- the way to the other city is shut; cleared with CHAPTER_6
  FIRST_NIGHT_OVER = { dawn = 0x7C, dusk = 0x19D }, -- somebody wakes the player
  CHIEFS_PARTNER_FOUGHT = { dawn = 0x7D, dusk = 0x19E }, -- the Digimon of the chief was controlled by somebody
  CHIEFS_PARTNER_FREED = { dawn = 0x7E, dusk = 0x19F },

  -- The chapters ------------------------------------------------------------------------------------------------------
  -- Only one of these is set at a time. A mod asks for the one it wants, or for a flag below that stays.
  CHAPTER_1 = { dawn = 0xBD6, dusk = 0xBEA }, -- from the start to the end of the first mission
  CHAPTER_2 = { dawn = 0xBD7, dusk = 0xBEB }, -- Limit Valley and Loop Swamp
  CHAPTER_3 = { dawn = 0xBD8, dusk = 0xBEC }, -- the attack of the other union and Palette Amazon
  CHAPTER_4 = { dawn = 0xBD9, dusk = 0xBED }, -- Thriller Ruins and the search for the DigiArea
  CHAPTER_5 = { dawn = 0xBDA, dusk = 0xBEE }, -- the merchant and the final battle
  CHAPTER_6 = { dawn = 0xBDB, dusk = 0xBEF }, -- the story is over; both cities are open
  STAGE_1 = 0xCA3, -- these stay: a new game has the first one
  STAGE_2 = 0xCA4, -- with CHAPTER_3
  STAGE_3 = 0xCA5, -- with CHAPTER_4
  STAGE_4 = 0xCA6, -- with CHAPTER_5

  -- The first mission -------------------------------------------------------------------------------------------------
  -- Dawn: Login Mountain. Dusk: Sunken Tunnel.
  FIRST_MISSION_ASKED = { dawn = 0x8C, dusk = 0x1A6 },
  FIRST_MISSION_ACCEPTED = { dawn = 0xD35, dusk = 0xD37 },
  FIRST_MISSION_GATE = { dawn = 0x8D, dusk = 0x1A7 }, -- somebody at the gate worries about three tamers
  FIRST_MISSION_TERMINAL = { dawn = 0x8E, dusk = 0x1A8 },
  FIRST_MISSION_TEAM_FOUND = { dawn = 0x8F, dusk = 0x1A9 },
  FIRST_MISSION_BOSS_BEATEN = { dawn = 0x90, dusk = 0x1AA }, -- Aquilamon, or Raremon in Dusk
  FIRST_MISSION_BOSS_FREED = { dawn = 0x91, dusk = 0x1AB },
  FIRST_MISSION_REPORTED = { dawn = 0x92, dusk = 0x1AD },
  FIRST_MISSION_SCOLDED = { dawn = 0x93, dusk = 0x1AE },
  FIRST_MISSION_FORGIVEN = { dawn = 0x94 },
  FIRST_MISSION_DONE = { dawn = 0x95, dusk = 0x1AF },

  -- Limit Valley ------------------------------------------------------------------------------------------------------
  LIMIT_VALLEY_KNOWN = { dawn = 0xA0, dusk = 0x1BA }, -- the mission can be taken
  QUEST_COUNTER_ASKED = { dawn = 0xA1, dusk = 0x1BB }, -- somebody in the office says to take quests
  QUEST_COUNTER_SEEN = { dawn = 0xA2, dusk = 0x1BC },
  LIMIT_VALLEY_ASKED = { dawn = 0xA3, dusk = 0x1BD },
  LIMIT_VALLEY_BATTLE_1 = { dawn = 0xA4, dusk = 0x1BE },
  LIMIT_VALLEY_BATTLE_2 = { dawn = 0xA5, dusk = 0x1BF },
  LIMIT_VALLEY_CLEARED = { dawn = 0xA6, dusk = 0x1C0 },
  LIMIT_VALLEY_REPORTED = { dawn = 0xAA, dusk = 0x1C4 },
  LIMIT_VALLEY_DONE = { dawn = 0xAB, dusk = 0x1C5 },

  -- Loop Swamp --------------------------------------------------------------------------------------------------------
  LOOP_SWAMP_KNOWN = { dawn = 0xB6, dusk = 0x1CE },
  LOOP_SWAMP_ASKED = { dawn = 0xB7, dusk = 0x1CF },
  LOOP_SWAMP_BOSS_BEATEN = { dawn = 0xB8, dusk = 0x1D0 }, -- who waited for goods
  LOOP_SWAMP_CLEARED = { dawn = 0xB9, dusk = 0x1D1 },
  LOOP_SWAMP_HEARD = { dawn = 0xBA, dusk = 0x1D2 }, -- the chief has heard everything
  LOOP_SWAMP_REPORTED = { dawn = 0xBE, dusk = 0x1D6 },
  LOOP_SWAMP_DONE = { dawn = 0xBF, dusk = 0x1D7 },

  -- The attack of the other union -------------------------------------------------------------------------------------
  -- In Resistor Jungle. Its tamers are controlled by somebody.
  UNION_ATTACK_KNOWN = { dawn = 0xCA, dusk = 0x1E2 },
  UNION_ATTACK_ASKED = { dawn = 0xCB, dusk = 0x1E3 },
  UNION_ATTACK_GUARD_BEATEN = { dawn = 0xCC, dusk = 0x1E4 },
  UNION_ATTACK_GUARD_PASSED = { dawn = 0xCD, dusk = 0x1E5 },
  UNION_ATTACK_SECOND_BEATEN = { dawn = 0xCE, dusk = 0x1E6 },
  UNION_ATTACK_SECOND_PASSED = { dawn = 0xCF, dusk = 0x1E7 },
  UNION_ATTACK_RIVAL_BEATEN = { dawn = 0xD0, dusk = 0x1E8 }, -- Sayo, or Koh in Dusk
  UNION_ATTACK_CLEARED = { dawn = 0xD1, dusk = 0x1E9 },
  UNION_ATTACK_REPORTED = { dawn = 0xD2, dusk = 0x1EA },
  UNION_ATTACK_DONE = { dawn = 0xD3, dusk = 0x1EB },

  -- Palette Amazon ----------------------------------------------------------------------------------------------------
  PALETTE_AMAZON_KNOWN = { dawn = 0xDE, dusk = 0x1F6 },
  PALETTE_AMAZON_ASKED = { dawn = 0xDF, dusk = 0x1F7 },
  PALETTE_AMAZON_GATE = { dawn = 0xE0, dusk = 0x1F8 }, -- the way is open
  PALETTE_AMAZON_BATTLE_1 = { dawn = 0xE1, dusk = 0x1F9 },
  PALETTE_AMAZON_BATTLE_2 = { dawn = 0xE2, dusk = 0x1FA },
  PALETTE_AMAZON_CLEARED = { dawn = 0xE3, dusk = 0x1FB },
  PALETTE_AMAZON_REPORTED = { dawn = 0xE6, dusk = 0x1FE },
  PALETTE_AMAZON_DONE = { dawn = 0xE7, dusk = 0x1FF },

  -- Thriller Ruins ----------------------------------------------------------------------------------------------------
  THRILLER_RUINS_KNOWN = { dawn = 0xF2, dusk = 0x20A },
  THRILLER_RUINS_ASKED = { dawn = 0xF3, dusk = 0x20B },
  THRILLER_RUINS_BATTLE_1 = { dawn = 0xF4, dusk = 0x20C },
  THRILLER_RUINS_BATTLE_2 = { dawn = 0xF5, dusk = 0x20D },
  THRILLER_RUINS_BATTLES_WON = { dawn = 0xF6, dusk = 0x20E },
  THRILLER_RUINS_CLEARED = { dawn = 0xF7, dusk = 0x20F },
  THRILLER_RUINS_REPORTED = { dawn = 0xFA, dusk = 0x212 },
  THRILLER_RUINS_DONE = { dawn = 0xFB, dusk = 0x213 },

  -- The search for the DigiArea ---------------------------------------------------------------------------------------
  -- In Access Glacier.
  DIGI_AREA_KNOWN = { dawn = 0x106, dusk = 0x21E },
  DIGI_AREA_ASKED = { dawn = 0x107, dusk = 0x21F },
  DIGI_AREA_TALKED = { dawn = 0x108, dusk = 0x220 }, -- in the office
  DIGI_AREA_VISITORS = { dawn = 0x109, dusk = 0x221 }, -- they come to the home of the player
  DIGI_AREA_AGREED = { dawn = 0x10A, dusk = 0x222 }, -- the call at home
  DIGI_AREA_BOSS_FOUGHT = { dawn = 0x10B, dusk = 0x223 },
  DIGI_AREA_BOSS_BEATEN = { dawn = 0x10C, dusk = 0x224 },
  DIGI_AREA_CLEARED = { dawn = 0x10D, dusk = 0x225 },
  DIGI_AREA_REPORTED = { dawn = 0x10E, dusk = 0x226 },
  DIGI_AREA_DONE = { dawn = 0x10F, dusk = 0x227 },

  -- The merchant ------------------------------------------------------------------------------------------------------
  -- On Proxy Island.
  MERCHANT_KNOWN = { dawn = 0x11A, dusk = 0x232 },
  MERCHANT_ASKED = { dawn = 0x11B, dusk = 0x233 },
  MERCHANT_OVERHEARD = { dawn = 0x11C, dusk = 0x234 },
  MERCHANT_GUARD_FOUGHT = { dawn = 0x11D, dusk = 0x235 }, -- Gaiomon
  MERCHANT_GUARD_BEATEN = { dawn = 0x11E, dusk = 0x236 },
  MERCHANT_BEATEN = { dawn = 0x11F, dusk = 0x237 },
  MERCHANT_REPORTED = { dawn = 0x122, dusk = 0x23A },
  MERCHANT_DONE = { dawn = 0x123, dusk = 0x23B },

  -- The final battle --------------------------------------------------------------------------------------------------
  -- Through the other city, whose chief is controlled, to Chaos Brain.
  FINAL_BATTLE_KNOWN = { dawn = 0x12E, dusk = 0x246 },
  FINAL_BATTLE_ASKED = { dawn = 0x12F, dusk = 0x247 },
  FINAL_BATTLE_OFFICE = { dawn = 0x130, dusk = 0x248 },
  FINAL_BATTLE_BRIDGE = { dawn = 0x131, dusk = 0x249 }, -- on Center Bridge
  FINAL_BATTLE_BRIDGE_SEEN = { dawn = 0xD28, dusk = 0xD29 }, -- what blocks the bridge
  FINAL_BATTLE_CROSSED = { dawn = 0x132, dusk = 0x24A },
  RIVAL_CITY_GUARD_1 = { dawn = 0xCA7, dusk = 0xCAA }, -- the guards of the other city that were beaten
  RIVAL_CITY_GUARD_2 = { dawn = 0xCA8, dusk = 0xCAB },
  RIVAL_CITY_GUARD_3 = { dawn = 0xCA9, dusk = 0xCAC },
  RIVAL_CITY_KEY_RECEIVED = { dawn = 0x133, dusk = 0x24B }, -- opens the Union Room of the other city
  RIVAL_CHIEF_BEATEN = { dawn = 0xCAD, dusk = 0xCAF },
  CHAOS_BRAIN_KNOWN = { dawn = 0x134, dusk = 0x24C },
  FINAL_BOSS_BEATEN = { dawn = 0x135, dusk = 0x24D },
  FINAL_BATTLE_REPORTED = { dawn = 0x136, dusk = 0x24E },
  STORY_DONE = { dawn = 0x137, dusk = 0x24F }, -- the credits have been seen
  CREDITS_BEGIN = 0xC3C, -- gone after "Continue"
  FIRST_EVENING = { dawn = 0xD24, dusk = 0xD25 }, -- came home after the story
  DIGI_JUICE_FRUIT_GONE = { dusk = 0x429 }, -- Dusk marks the fruit of QUEST_DIGI_JUICE with it, too

  -- After the story ---------------------------------------------------------------------------------------------------
  GAIA_ORIGIN_KNOWN = { dawn = 0x142, dusk = 0x25A },
  GAIA_ORIGIN_ASKED = { dawn = 0x143, dusk = 0x25B },
  GAIA_ORIGIN_CLEARED = { dawn = 0x144, dusk = 0x25C }, -- the last of its strong Digimon was beaten in Transfield
  GAIA_ORIGIN_REPORTED = { dawn = 0x14A, dusk = 0x262 },
  GAIA_ORIGIN_DONE = { dawn = 0x14B, dusk = 0x263 },
  LEGENDARY_TAMER_KNOWN = { dawn = 0x156, dusk = 0x26E },
  LEGENDARY_TAMER_ASKED = { dawn = 0x157, dusk = 0x26F },
  LEGENDARY_TAMER_BEATEN = { dawn = 0x158, dusk = 0x270 }, -- Kogure, in the DigiColiseum
  LEGENDARY_TAMER_REPORTED = { dawn = 0x15E, dusk = 0x276 },
  LEGENDARY_TAMER_DONE = { dawn = 0x15F, dusk = 0x277 },
  CALUMON_SCAN_RECEIVED = 0xD2A, -- on Center Bridge

  -- The player --------------------------------------------------------------------------------------------------------
  GIRL = 0xBBF, -- the player is a girl
  RANK_BRONZE = 0xC98, -- the exams in the DigiColiseum that were passed
  RANK_SILVER = 0xC99,
  RANK_GOLD = 0xC9A,
  RANK_PLATINUM = 0xC9B,
  KOGURE_BEATEN = 0xC9C,
  FARM_RECEIVED = 0xCB1, -- the first farm island is there; it opens the shops too
  GIFT_BRONZE = 0xD53, -- what the lobby gives for a rank was taken
  GIFT_SILVER = 0xD54,
  GIFT_GOLD = 0xD55,
  GIFT_PLATINUM = 0xD56,
  TAMER_REWARD_1 = 0xD49, -- a reward for tamer points was taken
  TAMER_REWARD_2 = 0xD4A,
  TAMER_REWARD_3 = 0xD4B,
  TAMER_REWARD_4 = 0xD4C,
  TAMER_REWARD_5 = 0xD4D,
  TAMER_REWARD_6 = 0xD4E,
  TAMER_REWARD_7 = 0xD4F,
  PASSWORD_1_ENTERED = 0xE61,
  PASSWORD_2_ENTERED = 0xE62,
  PASSWORD_3_ENTERED = 0xE63,
  PASSWORD_4_ENTERED = 0xE64,
  PASSWORD_1_REWARD = 0xD66, -- has what the password brings
  PASSWORD_2_REWARD = 0xD67,
  PASSWORD_3_REWARD = 0xD68,
  PASSWORD_4_REWARD = 0xD69,

  -- Exams -------------------------------------------------------------------------------------------------------------
  -- They come and go with every exam in the DigiColiseum.
  EXAM_ENTERED = 0xC8E, -- may go to the waiting room
  EXAM_BRONZE = 0xC8F,
  EXAM_SILVER = 0xC90,
  EXAM_GOLD = 0xC91,
  EXAM_PLATINUM = 0xC92,
  EXAM_WON = 0xD26,
  EXAM_LOST = 0xD27,

  -- Small talk --------------------------------------------------------------------------------------------------------
  -- Whether somebody says the first or the second thing.
  TALK_FAN_1 = 0xC8C, -- in the waiting room of Light Fang
  TALK_FAN_2 = 0xC8D,
  TALK_FAN_3 = 0xC9E, -- in the one of Night Crow
  TALK_FAN_4 = 0xC9F,
  TALK_GLARE = 0xD1C,
  TALK_JULIA = 0xD1E,
  TALK_SHINE_OFFICE_1 = 0xD20,
  TALK_SHINE_OFFICE_2 = 0xD21,
  TALK_DARK_OFFICE_1 = 0xD22,
  TALK_DARK_OFFICE_2 = 0xD23,

  -- Switches ----------------------------------------------------------------------------------------------------------
  -- They stay as they are.
  CHIP_FOREST_SWITCH = 0x117D, -- a card key opened the door
  SUNKEN_TUNNEL_SWITCH = 0x117E,
  THRILLER_RUINS_SWITCH = 0x117F,
  RESISTOR_JUNGLE_SWITCH = 0x1180,
  PALETTE_AMAZON_SWITCH = 0x1182,
  ACCESS_GLACIER_SWITCH_1 = 0x1183,
  PROCESS_FACTORY_SWITCH_1 = 0x1184,
  PROCESS_FACTORY_SWITCH_2 = 0x1185,
  PROCESS_FACTORY_SWITCH_3 = 0x1186,
  SUNKEN_TUNNEL_VALVE_1 = 0xCA0, -- closed
  SUNKEN_TUNNEL_VALVE_2 = 0xCA1,
  SUNKEN_TUNNEL_VALVE_3 = 0xCA2,

  -- What the program needs for itself ---------------------------------------------------------------------------------
  -- They change all the time. Mods should leave them alone.
  SYS_BOX = 0x5, -- a box is being opened
  SYS_FARM = 0xBBE,
  SYS_QUIET = 0xC1E, -- nobody attacks
  SYS_DEFEATED = 0xC25, -- lost a battle and wakes up at home
  SYS_SCENE_1 = 0xC2C,
  SYS_SCENE_2 = 0xC2D,
  SYS_BATTLE = 0xC38, -- a battle of the story comes
  SYS_BATTLE_WORDS = 0xC81,
  SYS_FILM_1 = 0xC39,
  SYS_FILM_2 = 0xC3A,
  SYS_DUSK = 0xC3E, -- always set in Dusk, never in Dawn
  SYS_STAY = 0xC3F,
  SYS_ARRIVED = 0xC41,
  SYS_LINKED = 0xC4C,
}

-- Quests of the Tamer Unions ------------------------------------------------------------------------------------------
-- The same 36 in both games, for other people. Ten flags each from the number for Dawn or Dusk on.
-- QUEST_<name>_ACCEPTED: taken at the counter, _MET: has talked to who asked for it, _GOAL: did it, _READY: told who
-- asked for it, _DONE: got the reward. More for what happens on the way. Taking a quest once more clears all ten.
local QUESTS = {
  FIND_FRIEND = { dawn = 0x296, dusk = 0x426 }, -- Tapirmon; Tsukaimon
  DIGGERS = { dawn = 0x2A0, dusk = 0x4F8, BEATEN_1 = 2, BEATEN_2 = 3 }, -- Dorugamon; Drimogemon
  DIGI_JUICE = { dawn = 0x2AA, dusk = 0x43A, MAKER_ASKED = 2, FRUIT_TAKEN = 3 },
  STOLEN_AWARDS = { dawn = 0x2B4, dusk = 0x570, MEDAL_TAKEN = 2 },
  LOST_RING = { dawn = 0x2BE, dusk = 0x57A, GIVEN = 2, FAKE_MET = 3, TAKEN_BACK = 4 }, -- Penguinmon's
  HAUNTED_HOUSE = { dawn = 0x2C8, dusk = 0x458, MYOTISMON_ASKED = 2 },
  STOP_DUEL = { dawn = 0x2D2, dusk = 0x462, FIRST_CALMED = 2, SECOND_CALMED = 3, SIGN_TAKEN = 4 },
  FLOWER_BULB = {
    dawn = 0x2DC,
    dusk = 0x534,
    LILLYMON_MISSED = 2,
    WOODMON_ASKED = 3,
    RED_VEGIEMON_ASKED = 4,
    CHERRYMON_ASKED = 5,
  },
  THREE_MASTERS = { dawn = 0x2E6, dusk = 0x5A2, BATTLE_1_WON = 2, BATTLE_2_WON = 3 }, -- the archangels; the demons
  L_MUSHROOM = { dawn = 0x2FA, dusk = 0x4EE },
  DIGI_COMIC = { dawn = 0x304, dusk = 0x55C, KYUBIMON_ASKED = 6 },
  SAVE_SHELLMON = { dawn = 0x30E, dusk = 0x502, FED = 2, SECOND_FRUIT_TAKEN = 3 },
  BOMBER = { dawn = 0x318, dusk = 0x444, FOUND = 2 },
  BALANCER = { dawn = 0x322, dusk = 0x44E, HOLDER_ASKED = 2, CIRCUIT_TAKEN = 3 },
  CHESS_MEMORY = { dawn = 0x32C, dusk = 0x4BC, WHITE_MET = 2, BOARD_TAKEN = 3, BOARD_GIVEN = 4, CHIP_TAKEN = 5 },
  MINERVAMON = { dawn = 0x336, dusk = 0x52A, CHALLENGED = 2, DERAMON_BEATEN = 3 },
  LOVE_GIFT = { dawn = 0x340, dusk = 0x4D0, MAKER_ASKED = 2, STONE_TAKEN = 3 }, -- a ring; a pendant
  STOLEN_GOODS = { dawn = 0x34A, dusk = 0x53E, TAKEN_BACK = 2, DELIVERED = 3, PART_TAKEN = 4 }, -- a microphone; cards
  RED_SHOES = { dawn = 0x35E, dusk = 0x552, OIL_TAKEN = 2 },
  PINK_LIPSTICK = { dawn = 0x368, dusk = 0x430 },
  GOLDEN_HAIR = { dawn = 0x372, dusk = 0x566, APEMON_ASKED = 2, TRADE_ASKED = 3, BONE_TAKEN = 4, TRADE_DONE = 5 },
  EXCAVATION = { dawn = 0x37C, dusk = 0x4A8, JOINED = 2, KEY_TIP = 3, KEY_FOUND = 4 }, -- in Task Canyon; in Magnet Mine
  STOP_BEETLES = { dawn = 0x386, dusk = 0x516, FIRST_BEATEN = 2 }, -- Kabuterimon; MetalKabuterimon
  SECRET_LETTER = { dawn = 0x390, dusk = 0x584 },
  LOST_WEAPON = { dawn = 0x39A, dusk = 0x58E, FIRST_BEATEN = 2, SECOND_BEATEN = 3, THIRD_BEATEN = 4 }, -- sword; knuckle
  GORGEOUS_NUTS = { dawn = 0x3A4, dusk = 0x46C, ASKED = 2, TORTOMON_ASKED = 3, TAKEN_BACK = 4 },
  AIRDRAMON_DATA = { dawn = 0x3AE, dusk = 0x4DA, FEATHER_TAKEN = 2, FEATHER_REAL = 3 },
  PILLOW = { dawn = 0x3C2, dusk = 0x48A }, -- of water; of iron
  WATER_GOGGLES = { dawn = 0x3CC, dusk = 0x494, TIP = 2 },
  DIGIDELI_CAKE = { dawn = 0x3D6, dusk = 0x49E, BAKER_ASKED = 2, MILK_TAKEN = 3 },
  SWAMP_RUMOR = { dawn = 0x3E0, dusk = 0x50C, KATANA_FOUND = 2, WRONG_OWNER_BEATEN = 3 },
  BATTLE_TOURNEY = { dawn = 0x3EA, dusk = 0x4B2, PRIZE_1 = 2, PRIZE_2 = 3, PRIZE_3 = 4 }, -- at sea; in the factory
  TASTY_WATER = { dawn = 0x3F4, dusk = 0x520, MAKER_ASKED = 2, BRANCH_TAKEN = 3 },
  COMBAT_GAME = { dawn = 0x3FE, dusk = 0x4C6, JOINED = 2, STONE_1 = 3, STONE_2 = 4, STONE_3 = 5 },
  ULTIMATE_CUISINE = { dawn = 0x408, dusk = 0x598, FIRST_LEG = 2 },
  CANCEL_DUEL = {
    dawn = 0x412,
    dusk = 0x476,
    MESSENGER_MET = 2,
    RIVAL_MET = 3,
    DARK_LIZARDMON_BEATEN = 4,
    LADY_DEVIMON_BEATEN = 5,
  },
}
local STEPS = { ACCEPTED = 0, MET = 1, GOAL = 7, READY = 8, DONE = 9 }

-- Areas and places ----------------------------------------------------------------------------------------------------
-- <area>_OPEN: the gate leads there. _VISITED: has been there. _FREE: stays open without a quest.
local AREAS = {
  [0] = "SUNSHINE_CITY",
  "DARKMOON_CITY",
  "DIGI_COLISEUM",
  "CHIP_FOREST",
  "SUNKEN_TUNNEL",
  "CHAOS_BRAIN",
  "THRILLER_RUINS",
  "LOGIN_MOUNTAIN",
  "MAGNET_MINE",
  "LIMIT_VALLEY",
  "RESISTOR_JUNGLE",
  "TASK_CANYON",
  "PALETTE_AMAZON",
  "LOOP_SWAMP",
  "PROCESS_FACTORY",
  "PROXY_ISLAND",
  "HIGHLIGHT_HAVEN",
  "ACCESS_GLACIER",
  "MACRO_SEA",
  "SHADOW_ABYSS",
  "TRANSFIELD",
}
-- The first place of each area
local FIRST = {
  { 70, "CHIP_FOREST" },
  { 78, "LOGIN_MOUNTAIN" },
  { 87, "SUNKEN_TUNNEL" },
  { 95, "RESISTOR_JUNGLE" },
  { 103, "LIMIT_VALLEY" },
  { 111, "MAGNET_MINE" },
  { 122, "LOOP_SWAMP" },
  { 131, "PALETTE_AMAZON" },
  { 141, "TASK_CANYON" },
  { 152, "PROCESS_FACTORY" },
  { 163, "ACCESS_GLACIER" },
  { 175, "MACRO_SEA" },
  { 182, "PROXY_ISLAND" },
  { 195, "HIGHLIGHT_HAVEN" },
  { 205, "SHADOW_ABYSS" },
  { 218, "CHAOS_BRAIN" },
  { 232, "TRANSFIELD" },
  { 249, "THRILLER_RUINS" },
}
-- Flag:place. Names have the number of the place: BOX_CHIP_FOREST_71, and _2, _3 where a place has more.
-- A box that was opened
local BOXES = [[
    100C:71 100D:72 1010:76 1013:79 1015:81 1018:84 101D:89 101E:90 101F:91 1020:92 1026:98 1029:101 102A:102
    102B:103 102C:104 1030:108 1032:110 1033:111 1035:113 1036:114 1038:116 1039:117 103D:121 1040:124 1042:126
    1044:128 1045:129 1046:130 1048:132 1049:133 104A:134 104C:136 104E:138 104F:139 1055:145 1058:148 105E:154
    1060:156 1063:159 1064:161 1066:163 1068:165 106C:169 106E:171 106F:172 1074:177 1077:180 107E:187 1081:190
    1083:192 1084:194 1089:199 108B:201 108E:205 108F:206 1090:207 1092:209 1094:211 1097:214 1099:217 109B:219
    109F:223 10A0:224 10A1:225 10A6:230 10A8:233 10AA:235 10AB:236 10AC:237 10AD:238 10AE:239 10B1:242 10B4:245
    10B5:246 10B6:249 10B7:250 10BA:254 10BB:255 10BD:258 10C1:263 10C5:74 10C8:77 10CA:79 10CC:81 10CD:82 10D0:85
    10D1:86 10D2:87 10D4:89 10D6:91 10D8:94 10DD:99 10DE:100 10E5:107 10E7:109 10EB:113 10EF:117 10F1:119 10F3:121
    10F4:122 10F6:124 10FB:129 10FD:131 10FE:132 1100:134 1103:137 1104:138 1106:140 1107:141 1108:142 110D:147
    110F:149 1110:150 1111:151 1112:152 1117:157 1119:159 111B:162 111D:164 111E:165 111F:166 1120:167 1122:169
    1125:172 1127:174 1128:175 112A:177 112C:179 112F:182 1130:183 1132:186 1133:187 1134:188 1139:195 113B:197
    113E:200 113F:201 1141:204 1144:208 1149:215 114D:221 1154:228 1155:230 1158:236 1159:240 115B:242 1163:253
    1168:262 116A:264 116C:74 1170:98 1172:250 1173:253
]]
-- WAY_<place>: a barrier is gone while a quest is on; WAY_<place>_FREE: for good
local WAYS = [[
    E79:73 E7A:73 E7B:73 E7C:75 E7D:80 E7E:80 E7F:81 E80:81 E81:83 E82:83 E83:83 E84:87 E85:87 E86:88 E87:88 E88:89
    E89:90 E8A:92 E8B:92 E8C:93 E8F:250 E90:250 E91:250 E92:250 E93:251 E94:251 E95:251 E96:251 E97:251 E98:252
    E99:254 E9A:104 E9B:104 E9C:105 E9D:105 E9E:107 E9F:108 EA1:109 EA2:124 EA5:125 EA6:125 EA7:128 EA8:128 EAA:123
    EAB:129 EAD:98 EAE:99 EAF:99 EB0:144 EB1:144 EB2:145 EB3:143 EB4:113 EB5:114 EB6:120 EB7:120 EB8:115 EB9:112
    EBA:117 EBC:132 EBD:133 EBE:134 EBF:134 EC0:139 EC1:140 EC2:135 EC5:177 EC6:177 EC7:177 EC8:177 ECA:180 ECB:180
    ECC:154 ECD:155 ECE:152 ECF:258 ED2:261 ED3:261 ED4:262 ED5:263 ED6:263 ED7:264 ED8:164 ED9:164 EDA:164 EDB:165
    EDC:166 EDD:166 EDE:166 EDF:167 EE0:183 EE1:184 EE2:184 EE3:187 EE4:187 EE5:190 EE6:196 EE7:198 EE8:198 EE9:202
    EEA:206 EEB:206 EEC:206 EED:211 EEE:211 EEF:211 EF0:215 EF1:208 EF2:212 EF3:212 F02:130 F05:234
]]
-- WARP_<place>_OFF: a warp point is gone while a quest is on; WARP_<place>_OFF_FREE: for good
local WARPS = [[
    F09:83 F0A:83 F0B:92 F0C:254 F10:145 F11:113 F12:117 F14:155 F15:261 F18:164 F19:166 F1A:183 F1B:202 F1C:208
    F29:130 F31:235 F32:239 F33:242 F34:245 F35:248 F36:248 F37:248 F38:248 F3B:230 F3C:230
]]
local FREE = 0xCB -- so much further is the flag for good

local function places(out, list, before, after, twice)
  local count = {}
  for flag, place in list:gmatch("(%x+):(%d+)") do
    flag, place = tonumber(flag, 16), tonumber(place)
    local area
    for _, a in ipairs(FIRST) do
      if place >= a[1] then area = a[2] end
    end
    count[place] = (count[place] or 0) + 1
    local name = before .. area .. "_" .. place .. (count[place] > 1 and "_" .. count[place] or "") .. after
    out[name] = flag
    if twice then out[name .. "_FREE"] = flag + FREE end
  end
end

local function flags(city)
  local out = {}
  for name, flag in pairs(both) do
    out[name] = type(flag) == "number" and flag or type(flag) == "table" and flag[city] or nil
  end
  for name, q in pairs(QUESTS) do
    for step, n in pairs(q) do
      if step ~= "dawn" and step ~= "dusk" then out["QUEST_" .. name .. "_" .. step] = q[city] + n end
    end
    for step, n in pairs(STEPS) do
      out["QUEST_" .. name .. "_" .. step] = q[city] + n
    end
  end
  for n, area in pairs(AREAS) do
    out[area .. "_OPEN"] = 0xCB2 + n
    out[area .. "_VISITED"] = 0xCC7 + n
    out[area .. "_FREE"] = 0xCF1 + n
  end
  places(out, BOXES, "BOX_", "")
  places(out, WAYS, "WAY_", "", true)
  places(out, WARPS, "WARP_", "_OFF", true)
  return out
end
return { dawn = flags("dawn"), dusk = flags("dusk") }
