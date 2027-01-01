# Languages

Every folder here is a language: `en`, `de`, ... Its `.txt` files (UTF-8) hold one text per line:

    id = text

* `\n` is a new line, `#` at the start of a line makes it a comment.
* The **id** says where a text belongs. It never changes when the English text is reworded.
* What is missing is shown in English, so a language can be begun small.
* `language.name` is the name of the language in the settings.

A new language needs no change to the engine: copy `en/ui.txt` to `<code>/ui.txt` and translate what is right of the `=`. The same
folder can also lie in the save folder of the engine (`lang/<code>/`); files with other names add to those of the engine, a file with
the same name replaces it.

To save space a file can be packed with gzip: `dwds.txt.gz`. Plain files count more: where a text is in both, the one of the plain file
is shown. So a packed language can be corrected with a small `dwds.txt` that only has the changed lines.

Here all files are plain, so that they can be read and corrected. The scripts that make the versions for players (`tools/release.py`,
`tools/web/build.py`) pack every `.txt` of this folder. Those with what is said in a game (`msg/<file>/<number>`) become a
`.txt.parts` with an index: every `<file>` is packed on its own and is only unpacked when the first text of it is needed.

The notes of the versions, which the launcher shows, are files of their own: `en/history/<id>.txt`, see `data/versions.lua`. A language without them
shows the English ones.

## Letters

The font of the engine has the letters of all European languages (Latin, Cyrillic, Greek), of Vietnamese and the kana. A language that needs
others, or wants to look different, brings its own font in its folder, as `.ttf` or `.otf`:

    font.ttf         for everything. If it has no Latin letters and digits, it only adds what the font of the engine lacks
    font-bold.ttf    headings and names in some themes; without it they are written with one that has the letters
    font-pixel.ttf   for the setting with pixels, instead of the letters of the game; made for sizes from 8 to 24

All of them are optional, and a file that cannot be read is passed over. Lines are always as high as with the font of the engine. Please keep the
files small: take only the letters that are needed, `pyftsubset big.ttf --text-file=ui.txt --unicodes=20-7E --output-file=font.ttf` (from
fontTools) does that. The licence of the font has to allow passing it on. Languages written from right to left or with joined letters
(Arabic, Thai) are not arranged by the engine.

## Values

`{1}`, `{2}` ... stand for names and numbers and may change places. `{1:+d}` writes the number with its sign, `{1:.1f}` with one
decimal. `{1|day|days}` takes the first word for 1 and the second for every other number.

## Texts of the games

The German of Digimon World DS, Dawn and Dusk comes with the engine: `de/dwds-texts.txt` and `de/dawn-dusk-texts.txt`.

The English of Digimon Story: Lost Evolution comes with the engine, since its ROM is Japanese: `en/lostevo-texts.txt`, and
`en/lostevo.pictures` with its letters and the pictures that have words in them, both taken from the fan translation "Operation
Decoded"; Digimon names are written out in full there. The German of that game (`de/lostevo-texts.txt`) is a machine translation of it that
nobody has read through; corrections are welcome. A language shows the English where it has nothing of its own. `lovec tools lang_rom <ROM> <file>` writes the texts of
that game to begin a translation with.

Digimon Story: Super Xros Wars Blue and Red are Japanese as well, and their texts are the same. `en/xrosblue-xrosred-texts.txt` and
`de/xrosblue-xrosred-texts.txt` are machine translations that nobody has proofread; corrections are welcome. Lines that Lost Evolution has as
well were taken from its texts. Names of Digimon, attacks and places are English in the German, too: that file leaves them out.

Without a translation the engine shows what the ROM says. Files named `dwds.txt`, `dawn.txt`, `dusk.txt` (or `dwds-quests.txt` and so on) replace those texts; a name that begins
with several games, `dawn-dusk-texts.txt`, counts for each of them. Files are read in the order of their names and the last one counts, so
a small `dwds.txt` in the save folder corrects single lines of `dwds-texts.txt`. The ids are the places in the ROM:

    species/12/name = ...        entry 12 of the table with the names; so also item/, skill/, trait/, place/, good/, training/
    msg/3/17 = ...               text 17 of message file 3; in Digimon World DS the files have names, msg/stxt_bronz/22

`{player}` is the name of the player, `{digimon}` that of the first Digimon of the team, `{0}` to `{7}` are what the game puts in there
(an item, a number). `{FFEE}` and the like are other control codes. Their place in the sentence is up to you.

## A language from a ROM

The launcher can take a language over from a ROM that somebody has translated: Language, "Take over from a ROM ...". It writes these files into
`lang/<code>/` in the save folder. The game itself does not have to be imported from that ROM.

    dawn-zz-rom.txt    all texts of the ROM. The next import writes it anew, so put corrections into dawn.txt
    dawn.letters       which letter the ROM means by which code: 0041 = Ж
    name.txt           the name of the language, if it is new

A font (see "Letters") can be put beside them; the import leaves it alone.

Translations often draw their own letters over those of the font. The engine compares the pictures: what looks like a letter of the original font is
that letter. It shows the others, and one types what one sees. It takes them from `<game>.letters` if that file is there, so the list
can also be written by hand or passed on. A picture with two letters can only be given there (`0041 = ll`).

Words that are drawn into pictures stay as they are in the imported game. Texts a patch has added, or moved to another number, end up in the wrong place.

## Names of Digimon

Write them as the English texts of the game do (Gallantmon), also within sentences. With the setting "Digimon names: official" the
engine puts the official ones there (Dukemon), in every language. Which text names whom stands in `data/names/official/` by id; the names
themselves are in its `words.txt`. After a change there, or when a translation names a Digimon in another text than the ROM does, make the
lists anew with `tools/official_names.lua`.

`luajit tests/test_lang.lua` tells what is missing or does not fit.
