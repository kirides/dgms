---
name: compare-originals
description: Find out what Digimon World DS, Dawn, Dusk, Lost Evolution or Super Xros Wars really do, and whether this engine does the same - damage, EXP, turn order, timing, sounds, pictures, texts - by looking it up, by reading the program or by measuring in melonDS. Use when somebody asks how the original does it, reports that something differs from it, or after a change to rules, readers, sprites or scripts.
---

# Comparing with the originals

The engine is meant to play like the originals. Conveniences are mods or settings. What the original does is therefore a question with an answer, not a matter of taste: find it in this order.

1. **`OPEN_QUESTIONS.md`.** Search it for the subject and for the address. Much is measured already, with the way it was done. "Changed on purpose" and "Ours" mark differences that are wanted.
2. **The code.** Comments beside a rule name the routine of the original (`0x0224D8D4`), and `data/games/<id>/` has the addresses. `data/rules.lua`, `src/combat.lua` and `src/lecombat.lua`, `src/sxcombat.lua` are the rules.
3. **The program of the game**, in a disassembler or decompiler. It tells the rule with all its cases, and nothing of how it looks.
4. **Measuring in melonDS.** It tells what happens, in the cases that were tried.

Code alone misleads about timing and pictures, a few observations mislead about rules. For a rule, read it and then measure it with many random cases.

## The instrumented melonDS

It is melonDS as a library inside LÖVE, driven by Lua scripts, in one process with this engine. **melonDS is under the GPL, so neither it nor its scripts are in this repository, and nothing of it may be copied into it.** It lies in a folder of its own on the owner's PC. Ask for that folder when it is not known, and read its `README.md` and `HOWTO.md`, or the skill `melonds-automation` where it is installed: how scripts press buttons, read memory, call routines and take pictures is described there. Without it, use an ordinary melonDS with a copy of a save, or say that it was not measured.

It compares the checkout in which it is started. With `MELON` as its folder:

    ALSOFT_DRIVERS=null timeout 90 lovec $MELON/run $MELON/lua/order.lua ds 200 1

Most take seconds with small numbers (`fxlepic.lua` minutes), so run them after every change to what they compare:

| After a change to | Script and arguments |
|---|---|
| damage, effects, status | `fuzz.lua ds\|dawn\|dusk ROUNDS SEED`; `lefuzz.lua le ROUNDS SEED` |
| turn order | `order.lua ds FIGHTS SEED`; `leturn.lua le FIGHTS SEED`, also running and choices |
| choices of wild Digimon | `choices.lua ds CASES SEED` |
| EXP, growth | `levels.lua ds CASES SEED`; `leend.lua le CASES SEED` |
| digivolving, items | `forms.lua`, `items.lua ds CASES SEED`; `leitems.lua le` |
| farm | `farm.lua ds`, `islands.lua dawn\|dusk`, `lefarm.lua le` |
| maps | `maps.lua ds PART PARTS`; `lemaps.lua le PART PARTS` |
| people on maps | `people.lua ds\|dawn\|dusk\|le PART PARTS` |
| battle sprites | `figures.lua ds PART PARTS`; `lefigures.lua le PART PARTS`; `ROW=attack` or `ROW=hurt` for the other pictures |
| skill effects | `fx.lua`, `fxpic.lua ds PART PARTS`; `fxle.lua`, `fxlepic.lua le PART PARTS` |

Its `README.md` lists the differences that are expected. `check.sh` runs everything, in hours, for a checkout named in `run.sh`: start it only when asked. Super Xros Wars is not part of it; its damage was compared by a script of its own (`OPEN_QUESTIONS.md`).

- The last line says how many were compared and how many differ. **No last line means that it crashed or ran out of time, not that nothing differs.**
- `FAIL` with a line of `src/` is often no mistake of ours: the script hands in an invented state, and the engine has learned to ask for something that it lacks. Add that to the script, in your copy.
- A seed repeats a case. Use several: rare effects do not show in one.
- Before trusting "0 different" for something new, put a small mistake into our code and see that it is found.

## A question of its own

1. Work in a copy of the folder, other runs may be using it. ROMs are only read, saves are copies.
2. Give both sides the same: the same fighters or state written into the memory of the original and built in ours, and the same random numbers.
3. Let the original act by its own routine or by button presses, and compare every value or pixel.
4. Print the first differences with what led to them, then the counts.

What is easily taken for a difference and is none:

- The screen shows the memory one or more frames later, and a tick may take longer than a frame. Compare at the same step, not at the same time.
- After a jump to a place by script, things and colours of the place before stay.
- The console has 5 bits for each colour. Where layers are mixed, 1 of them is rounding.
- Moving colours and tiles have to be compared at the same phase.
- A state that can't happen in the game: wild Digimon without HP, flags of the story that contradict each other. The original may hang on those. Begin with a real save.
- Addresses differ between games, also between Dawn and Dusk, and between USA, Japanese and translated ROMs.

## When it differs

1. **Suspect the test first.** Most first differences are in how the case was set up.
2. Reduce it to one case, and find the routine or the table that explains it. Do not fit a number until it looks right.
3. Change ours for every game that has the rule, and only for those: World DS, Dawn and Dusk share much, Lost Evolution and Super Xros Wars share another program. What is done both in Lua and in C++ is changed in both.
4. Add a unit test with the measured numbers, which runs without a ROM. Run the comparison again.
5. A mistake of the original that players would want corrected becomes an entry of `fixes`, which can be switched off, not a silent change.
6. Write it down in `OPEN_QUESTIONS.md` under "Settled": the answer, how it was found (read or measured, how many cases), the address, and what was not looked at. What stays open goes to its section with what is assumed.

Report it the same way: how much was compared, what differs, what was not compared. "Looks the same" is not a measurement.

**Nothing of the games goes into the repository or a pull request**: no ROM, memory dump, save state, recording or picture, and no listing of their code. Addresses, numbers and a description in our own words are fine. Pictures can also show the player's name.
