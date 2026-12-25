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
`tools/web/build.py`) pack every `.txt` of this folder.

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

Without a translation the engine shows what the ROM says. Files named `dwds.txt`, `dawn.txt`, `dusk.txt` (or `dwds-quests.txt` and so on) replace those texts; a name that begins
with several games, `dawn-dusk-texts.txt`, counts for each of them. Files are read in the order of their names and the last one counts, so
a small `dwds.txt` in the save folder corrects single lines of `dwds-texts.txt`. The ids are the places in the ROM:

    species/12/name = ...        entry 12 of the table with the names; so also item/, skill/, trait/, place/, good/, training/
    msg/3/17 = ...               text 17 of message file 3; in Digimon World DS the files have names, msg/stxt_bronz/22

`{player}` is the name of the player, `{digimon}` that of the first Digimon of the team, `{0}` to `{7}` are what the game puts in there
(an item, a number). `{FFEE}` and the like are other control codes. Their place in the sentence is up to you.

## Names of Digimon

Write them as the English texts of the game do (Gallantmon), also within sentences. With the setting "Digimon names: official" the
engine puts the official ones there (Dukemon), in every language. Which text names whom stands in `data/names/official/` by id; the names
themselves are in its `words.txt`. After a change there, or when a translation names a Digimon in another text than the ROM does, make the
lists anew with `tools/official_names.lua`.

`luajit tests/test_lang.lua` tells what is missing or does not fit.
