---
name: translations
description: Write, correct or extend texts in any language - words of the engine in lang/*/ui.txt, the German or English texts of the games, a new language, official Digimon names, fonts for other letters, or a language taken over from a translated ROM. Use when a text is missing, wrong, too long or still English, when a feature brings new words, and when somebody wants the game in another language.
---

# Texts and languages

`lang/README.md` describes the files, and is what people outside read, too. This is how to work with them.

## Where a text comes from

| What is seen | File |
|---|---|
| Menus, settings, messages of the engine | `lang/<code>/ui.txt` |
| What the engine adds to a game: races, elements, shops | `lang/<code>/<game>-words.txt` |
| What the game itself says | `lang/<code>/<games>-texts.txt`, otherwise the ROM |
| Version history | `lang/<code>/history/<id>.txt`, skill `game-release` |
| Mods | in the mod, `{ en = "...", de = "..." }` |
| Words in pictures | the ROM, for Lost Evolution `lang/en/lostevo.pictures` |

To find a text that somebody saw, search for a few of its words, without a line break between them: `grep -n "Words" lang/de/*.txt`. The id left of the `=` is its place, and the same id in `lang/en` or in the ROM is the original. If nothing is found, it comes from the ROM and has no translation, or is part of a picture.

Files with names later in the alphabet win over earlier ones. So the same id in `dwds-words.txt` hides the one in `dwds-texts.txt`: check both. A player can have files in the save folder that win over all of ours.

## Words for a feature

1. Take a text that is there: search `lang/en/ui.txt` for the word first.
2. Otherwise a new id beside its neighbours, in `en` and `de` in the same commit. The id says where it belongs, not what it says, and never changes later.
3. In the code only `T("id", values)`. No words in Lua, and no sentence put together of pieces: another language has another order. Numbers and names are `{1}`, `{2}`, plurals `{1|day|days}`.
4. Keep it short. Labels are written smaller when they do not fit, down to a size nobody reads on a phone. German is about a third longer.

## Correct or translate the texts of a game

- **Look at the original and at who speaks.** A single line says too little: read its neighbours in the same `msg/<file>/`. For Japanese games compare the Japanese and the English, as the English may be wrong itself.
- **Keep** `{player}`, `{digimon}`, `{0}`, `{FFEE}` and their kind, all of them, at the place where they belong in the sentence. `\n` is a new line.
- **Keep the length of lines and their number** near that of the neighbours: the windows are those of the DS. For Digimon World DS, Dawn and Dusk most texts have two lines, and nearly all lines at most 25 to 30 letters. Look at the long ones in the game.
- **One word for one thing.** Before choosing a word for an item, place or skill, look how `item/`, `place/` and `skill/` of that language name it, and count what the sentences use: `grep -c`. A change of a term is a change in all sentences.
- **Digimon have the names of the English games** (Gallantmon) in every language, in sentences, too. The setting puts the official ones there. After a translation names a Digimon in another text than before, make the lists anew with `tools/official_names.lua`; its first lines say how. New names go into `data/names/official/words.txt`.
- German says "du" and sounds like people talking, not like a manual. Write what a German player would say, not the words of the English one after the other.
- Change lines where they are and leave all others as they are, also their order and line ends: these files have up to 35,000 lines, and a rewritten file cannot be reviewed. No import over a file that people have corrected.
- Files that are machine translations say so in their first line and in `lang/README.md`. That stays until somebody has read all of it.

For many lines at once, write a script that only changes the ids on a list, and read a sample of at least 50 afterwards, in the game if possible. Say in the pull request what was read and what was not.

## A new language

`lang/<code>/ui.txt` is enough, with `language.name` in it; what is missing is shown in English. The engine finds it by itself.

    luajit tests/test_lang.lua fr

lists what is missing. Other letters than Latin, Cyrillic, Greek and kana need a font in the folder, as small as possible and with a licence that allows passing it on. Right-to-left and joined letters do not work.

For the texts of a game, begin with those of the ROM: `lovec tools lang_rom ROM FILE`. They belong to the game: that file, with the original texts, stays out of the repository. From a ROM that somebody else has translated the player can take over the language in the launcher. We do not put the work of others into the repository without their leave.

## Check

    luajit tests/test_lang.lua

finds words that the code asks for and nobody wrote, ids that nothing knows, lines that cannot be read, ids that are there twice, and values that differ from the English ones in `ui.txt`, or that no game knows in the texts of the games. **It does not compare `{player}` and the like in those with the original**: do that yourself for every line you touch.

Then look at it (skill `test-runs`), at the usual size and a small one:

    python tests/play.py --out ../look --set language=de -- --demo --quick --size=640x360 --auto=wait1.5,menu --shot=menu.png@4 --quit=5

and with `--game` and `--library` for texts of a game. A correction that players notice is a line in the version history. Real texts of the games stay out of pull requests and comments, apart from the few lines that are discussed.
