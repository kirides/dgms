-- Digimon World Dusk (USA): Dawn with the differences below. All files are the same; only the programs differ.
local function copy(t, changes)
  local out = {}
  for k, v in pairs(t) do
    out[k] = v
  end
  for k, v in pairs(changes) do
    out[k] = v
  end
  return out
end
local dawn = require("data.games.dawn.game")
local Sprites = require("data.games.dusk.sprites")
local actors = Sprites.field.actors
local e = dawn.evolve
return copy(dawn, {
  id = "dusk",
  fixes = {
    { id = "wild", species = { 86, 100 } },
    { id = "gates", species = { 149, 493 } },
    dawn.fixes[3],
    dawn.fixes[4],
    dawn.fixes[5],
    dawn.fixes[6],
  },
  title = "Digimon World Dusk",
  tint = { 0.47, 0.50, 0.55 },
  codes = { "A6RE" },
  arm9 = {
    nameTable = 0x021067B0,
    menuSprites = 0x021194E8,
    menuTwins = 0x02119440, -- numbers of menu sprites that Dusk shows with the next number (0x0207D5EC)
    skillTable = 0x020F5578,
    skillCount = 517,
    skillNames = 0x02109CD8,
    gainTable = 0x0211E458,
    expTable = 0x0211E600,
    lift = 0x0211C544, -- the towns of Dusk; those of Dawn follow behind (0x020E0264 names this one)
    areas = 0x0211BFE8,
    questFlags = 0x0211CE7C,
    byName = { 0x020F0874, 397 },
    placeNames = 0x020F0EA8,
    placeOfMap = 0x02101048,
    peopleNames = 0x02112A94,
    walkers = 0x020F8E08,
    bossParts = { 0x0211E4AC, 17 },
    bossRewards = 0x0211EAA4,
    fieldSprites = 0x020FEED4,
    itemNames = { { 0, 0x02102B54 }, { 0x56, 0x020EFD98 }, { 0x8F, 0x020F2408 }, { 0x121, 0x020F1718 } },
  },
  credits = copy(dawn.credits, { title = "ec_bg01_m", back = "ec_bg02_m", parade = copy(dawn.credits.parade, actors) }),
  writer = { flag = 0x46, set = true },
  defeat = { map = 33, flag = 0xC25 },
  flags = require("data.games.dawn.flags").dusk,
  gate = dawn.gate,
  wildWhen = 0xA, -- groups of wild ones have conditions of their own for each game (0x02054390)
  maps = copy(dawn.maps, {
    overlay = 5,
    hero = { girlFlag = 0xBBF, boy = Sprites.field.boy, girl = Sprites.field.girl, actors = actors },
    gates = { screen = copy(dawn.maps.gates.screen, { home = 1 }) },
    start = { map = 28, trigger = 3 },
    -- "this is Dusk": the program always says yes here and no in Dawn (0x0202EB1C there)
    constants = { [0xC3E] = true },
    story = { map = 249, trigger = 1, money = 100, flags = { [0xBEA] = true, [0xCA3] = true } },
    keeps = 157,
  }),
  shops = copy(
    dawn.shops,
    { useTable = 0x020EF4A4, tables = { items = 0x02290A70, gear = 0x02290A90, goods = 0x02290AB0 } }
  ),
  farm = copy(dawn.farm, {
    goods = { address = 0x0212DC4C, count = 0x56 },
    trainings = { address = 0x0212D70C, count = 47, names = 0x021022A4 },
    terrains = { address = 0x0212D0A8, count = 17 },
    music = { address = 0x0212D060, count = 9, tunes = 0x0212ED04 },
    boards = { names = 0x02102058, music = 17 },
    needs = 0x0211C1E8,
    shop = {
      overlay = 9,
      island = 0x0228F280,
      dpu = 0x0228F290,
      memory = 0x0228F244,
      music = { 0x0228F2B4, 8, 0x0228F2D4 },
      terrain = { 0x0228F2F8, 16, 0x0228F338 },
    },
    chat = copy(dawn.farm.chat, { address = 0x0229681C }),
  }),
  union = copy(dawn.union, { address = 0x02207BAC, kinds = { 5, 9 } }),
  packs = copy(dawn.packs, { address = 0x022A7E10, names = 18, words = 34 }),
  skin = require("data.games.dusk.skin"),
  menu = require("data.games.dawn.menu")({
    mtm_st00 = { "mtm_st_m" },
    mu_fl_en = { "m_win_01", "mu_fl_en_m" },
    m_win = { "m_win_01", "m_win_01" },
    m_win_hc = { "m_win_01", "m_win_hc_m" },
    m_bg02 = { "m_bg02_01" },
    md_flame00 = { "md_flame01" },
    m_win02 = { "m_win02_01" },
    m_win03 = { "m_win03_m" },
    m_listbg00 = { "m_listbg00_m" },
    fmap_bg = { "fmap_bg_m" },
  }),
  talk = require("data.games.dawn.talk"), -- speech balloons
  classic = require("data.games.dusk.classic"),
  skillFx = true,
  bareFarm = true,
  eggs = copy(dawn.eggs, { table = 0x02101440 }),
  lab = copy(dawn.lab, { dna = { 0x0228D040, 1119 }, armor = { 0x0228CD80, 16 } }),
  evolve = copy(e, {
    up = { address = 0x020EF2AC },
    down = { address = 0x020EF300 },
    aptitude = { address = 0x020EF290 },
    scan = { address = 0x020EF3B4 },
    traits = copy(e.traits, { address = 0x020F02EC, names = 0x020F4384 }),
  }),
})
