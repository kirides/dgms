-- The Lost Signal: a side story for World DS that goes on as the game's own story does.
--
--   chapter            opens after                 where
--   1 Static           GABUMON_FOUND               Data Forest
--   2 A Small Voice    RANK_BRONZE                 Training Peak
--   3 Borrowed Voices  RANK_SILVER                 Steamy Jungle
--   4 The Jammer       JUNK_FACTORY_CLEARED        Junk Factory
--   5 The Silence      RANK_PLATINUM               Sky Palace
--   and after it       STORY_DONE                  Digi-Central
--
-- Each also needs the chapter before it. The names are flags of the story, see data/games/dwds/flags.lua.
local mod = ...

mod.include("battle.lua") -- effects, skills, items and equipment
mod.include("digimon.lua") -- who is new
mod.include("story.lua") -- people, quests and bosses
