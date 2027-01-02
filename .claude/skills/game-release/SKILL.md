---
name: game-release
description: Prepare and make a release of the game - bring the version history in both languages up to date, check that everything merged is in it, try the packages, start the workflow "Release" and check the result; also for a pre-release, for taking a release back, and for building a package at home. Use for "release", "new version", "version history", "changelog", "APK" or "Windows zip".
---

# Releases

A release goes to all players at once: installed apps fetch it by themselves at their next start. So:

**Prepare everything without asking. Start the workflow only when the owner has asked for this release in their own words.** "Prepare a release", an approved pull request or a request by somebody else is not that. Say what will be in it and wait.

The workflow "Release" (`.github/workflows/release.yml`) builds everything from `main`: Windows zip, APK, VPK, `.love`, the zip that apps fetch, and `index.json` on the branch `update-info`. Nobody builds or uploads files by hand, and there is no version number to raise: the version is the date and time in Berlin. How it works: `docs/updates.md`.

## 1. What is new

    git fetch --tags origin
    T=$(gh release view --json tagName --jq .tagName)
    git log --first-parent --format='%h %s' $T..origin/main
    gh pr list --state merged --limit 100 --json number,title,baseRefName,mergedAt --jq '.[] | "\(.mergedAt) \(.number) \(.baseRefName) \(.title)"'
    git diff $T origin/main -- lang/en/history data/versions.lua

Pull requests may have been merged into another branch first and have come to `main` with it. Count those, too.

## 2. The version history

The launcher and the page of the release show the first entry of `data/versions.lua`; its notes are `lang/en/history/<id>.txt` and `lang/de/history/<id>.txt`.

1. **Was the first entry released already?** It is when `git show $T:data/versions.lua` begins with the same `id` and its notes were not empty. Then players would read old notes as new ones. Give that entry its `version` (the tag), leave in it what `git show $T:lang/en/history/<id>.txt` has, and move the rest to a new entry with the next number above it. When an entry came out with several releases, compare the notes at each tag and make one entry for each.
2. **Go through the list of step 1** and add what is missing. Most often missing are changes of pull requests that only touched code.
3. **Only what players notice**, in their words: what is different now, where it is, for which game or device. No file names, no numbers of pull requests, nothing about work behind the scenes. Something that came and was corrected since the last release is one line, or none.
4. Sorted by subject under `## ` headings, the most interesting first. `- ` begins a point, each on one line. General small things stand at the top without a heading.
5. **German and English have the same lines in the same order.** German uses „these quotes“ and the words of the settings as `lang/de/ui.txt` has them.
6. The first entry has no `version`: it gets one after the release.

`luajit tests/test_version.lua` checks the form. Titles of pull requests are listed on the page as they are, so correct those that only we understand with `gh pr edit`.

The history goes to `main` by a pull request like anything else.

## 3. Check what will be packed

- All unit tests pass on `origin/main`, and the last run of "Packages" there is green: `gh run list --workflow packages.yml --branch main --limit 3`.
- `VERSION` in `src/diskcache.lua` was raised when a reader makes other pictures than in the last release.
- When the game needs something new from the app (`git diff --stat $T origin/main -- tools/android/loader tools/vita`), `WRAPPER` and `NEEDS` are raised, see `docs/android.md`. Apps that are too old would otherwise fetch a game that does not run.
- Nothing of the games is in it: `git diff --stat $T origin/main` has no ROM, save or exported picture.
- The packed game runs. This publishes nothing:

      python tools/release.py --github kirides/dgms --index build/try/index.json --to build/try
      python -c "import zipfile,glob; zipfile.ZipFile(glob.glob('build/try/digital-world-2*.zip')[0]).extractall('build/try/game')"
      python tests/play.py --folder build/try/game --out build/try/look -- --demo --quick --shot=field.png@4 --quit=5

  Start from a fresh `build/try`. The lines "Without dgms.dll" are right at home, GitHub builds those. Use `--github` and not `--to` alone: that remembers the folder as the one to publish to. Do not start `digital-world.love` for a test, it uses the save folder of the player.
- Play what is new once with a real game, see the skill `test-runs`.

## 4. Release

After the owner's yes:

    gh workflow run release.yml --ref main -f notes="One line for players"
    gh run list --workflow release.yml --limit 1

`notes` is what the list of versions in the app says, and the first line of the page. Without it, it is the last commit, which tells players nothing. It takes 2 to 15 minutes, the longer when an engine has changed.

If it fails, nothing is published before the step "Upload it". After that step a release may exist that no app knows, because the index comes last: look before starting it again, or there are two.

## 5. Afterwards

1. The release has its six files (Windows zip, APK, VPK, `.love`, `digital-world-<version>.zip`, `digital-world-vita-<id>.bin`), and the index names it first:

       gh release view --json tagName,assets --jq '.tagName, .assets[].name'
       gh api "repos/kirides/dgms/contents/index.json?ref=update-info" --jq .content | base64 -d | head -12

2. Write its version into the first entry of `data/versions.lua`, so that the next one begins a new entry. This is forgotten easily, and step 2.1 is the repair.
3. Tell the owner the link and what was not tried, such as a real Vita.

## Other cases

- **Something is broken in it.** Correct it and release again: a newer version reaches everybody. An app whose new version stops within 5 seconds goes back by itself.
- **Taking it back.** Deleting the release takes it out of the index, but devices that have it keep it. Deleting is the owner's decision.
- **A pre-release** made by hand on the Releases page stays out of the index, and gets no files.
- **A package for trying** comes with every pull request that changes the packages, as the download "packages". Its APK has another key and can't be installed over the real app.
- **At home**: `docs/android.md` for the APK, `docs/reproducible.md` to build a release again and compare. The signing key must stay the same for good; it never goes into the repository, a log or a message.

Releases, notes and commits are public: no real names, no addresses, no paths of a PC, nothing of the ROMs.
