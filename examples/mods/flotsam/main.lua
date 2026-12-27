-- Flotsam: a side story for Lost Evolution that goes on as the game's own story does.
--
--   chapter              opens after                 where
--   1 Washed Ashore      QUESTS_OPEN                 Packet Coast
--   2 The Stranded One   HOLE_FOUND                  Chip Forest
--   3 What Is Left       REGISTER_JUNGLE_CLEARED     Register Jungle
--   4 No Entry Found     BANCHO_LEOMON_BEATEN        Access Glacier
--   and after it         STORY_DONE                  Packet Coast
--
-- Each also needs the chapter before it. The names are flags of the story, see data/games/lostevo/flags.lua.
-- The DigiBase has other numbers after the attack and after the story, so nobody of this mod stands there: whoever has
-- to be found at any time should be in a place that stays the same.
local mod = ...

mod.include("battle.lua") -- effects, skills, items and equipment
mod.include("digimon.lua") -- who is new
mod.include("story.lua") -- people, quests and bosses
