-- The Last Letter: a side story for Dawn and Dusk that goes on as the game's own story does.
--
--   chapter              opens after            where
--   1 Return to Sender   FIRST_MISSION_DONE     Chip Forest
--   2 The Courier        LIMIT_VALLEY_DONE      Limit Valley
--   3 Three Readers      UNION_ATTACK_DONE      Resistor Jungle
--   4 The Blank Page     THRILLER_RUINS_DONE    Thriller Ruins
--   and after it         STORY_DONE             the other city
--
-- Each also needs the chapter before it. Both games have the same places outside the cities, and the flags of what
-- happens in both have the same name (data/games/dawn/flags.lua), though not the same number. So one mod does for both:
-- in Dawn one starts with Ida in the city of light, in Dusk with Juno in the city of darkness, and the letter goes to
-- the other one. What differs stands in `side` at the top of story.lua.
local mod = ...

mod.include("battle.lua") -- effects, skills, items and equipment
mod.include("digimon.lua") -- who is new
mod.include("story.lua") -- people, quests and bosses
