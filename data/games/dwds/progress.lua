-- What a tamer earns in Digimon World DS and what a defeat costs.
return {
  ranks = { [0] = "Normal Tamer", "Bronze Tamer", "Silver Tamer", "Gold Tamer", "Platinum Tamer", "Tamer King" },
  rankFlags = { 0x92, 0x97, 0xDE, 0xEC, 0x109 },            -- story flags set together with each promotion (map script 7)
  tiers = { [0] = 0, 50, 200, 600, 1200, 2300, 4400, 6400 },  -- tamer points of each reward (0x022950F8, script opcode 0x162)
  -- A lost battle, wild or not, ends the running script: back to Digi-Central, where a scene heals the party and clears the
  -- flag. It costs nothing (0x020818EC, script 0 at 2544).
  defeat = { map = 2, trigger = 0, flag = 0x3F1 },
}
