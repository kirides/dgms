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

## Values

`{1}`, `{2}` ... stand for names and numbers and may change places. `{1:+d}` writes the number with its sign, `{1:.1f}` with one
decimal. `{1|day|days}` takes the first word for 1 and the second for every other number.

## Texts of the games

The engine ships no text of the games. Without a translation it shows what the ROM says. Files named `dwds.txt`, `dawn.txt`, `dusk.txt`
(or `dwds-quests.txt` and so on) replace those texts. Their ids are the places in the ROM:

    species/12/name = ...        entry 12 of the table with the names; so also item/, skill/, trait/, place/, good/, training/
    msg/3/17 = ...               text 17 of message file 3; in Digimon World DS the files have names, msg/stxt_bronz/22

`{player}` is the name of the player, `{digimon}` that of the first Digimon of the team, `{0}` to `{7}` are what the game puts in there
(an item, a number). `{FFEE}` and the like are other control codes. Their place in the sentence is up to you.

`luajit tests/test_lang.lua` tells what is missing or does not fit.
