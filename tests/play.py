#!/usr/bin/env python3
"""Plays the game for a look at it: hidden, without sound, and out of reach of the player's saves.

    python tests/play.py --out FOLDER [options] -- SWITCHES OF THE GAME
    python tests/play.py --out ../look -- --demo --quick --auto=wait1.5,menu --shot=menu.png@4 --quit=5
    python tests/play.py --out ../look --library FOLDER --set language=de -- --game=dawn --shot=field.png@6 --quit=7

It plays a copy of this checkout with a save folder of its own, and deletes both afterwards. Pictures, log.txt, the settings and the saves of
that folder are in --out, together with what the game printed (said.txt). The switches are described in docs/development.md. It fails when
the game stops with an error, does not end in time, or a picture is missing. How the window is hidden: tests/hidden.py.
"""
import argparse, glob, os, re, shutil, subprocess, sys, tempfile
import hidden, shots


def love():
    usual = os.path.join(os.environ.get("ProgramFiles", ""), "LOVE", "lovec.exe")
    return shutil.which("lovec") or (usual if os.path.exists(usual) else "love")


def value(text):
    return text if re.fullmatch(r"true|false|-?\d+(\.\d+)?", text) else shots.lua(text)


def main():
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument("--out", required=True, help="folder for what comes out, outside the repository")
    p.add_argument("--folder", default=os.path.dirname(shots.HERE), help="the game, otherwise this checkout")
    p.add_argument("--library", help="a LÖVE save folder that holds library/ with imported games; it is only read")
    p.add_argument("--save", action="append", default=[], metavar="FILE", help="a save-<game>.lua to begin with, copied")
    p.add_argument("--set", action="append", default=[], metavar="KEY=VALUE", help="a setting, as in src/settings.lua")
    p.add_argument("--limit", type=float, default=60, help="seconds after which the game is ended")
    p.add_argument("--love", default=love())
    p.add_argument("game", nargs="*", help="switches of the game, behind --")
    o = p.parse_args()
    home = tempfile.mkdtemp(prefix="play-")
    save, faults = None, []
    try:
        code, save = shots.own_copy(o.folder, home)
        os.makedirs(save)  # fails when it is there already
        with open(os.path.join(save, "settings.lua"), "w", encoding="utf-8") as f:
            f.write("return { %s }\n" % ", ".join(f"{k} = {value(v)}" for k, v in (s.split("=", 1) for s in o.set)))
        if o.library:
            shutil.copytree(os.path.join(o.library, "library"), os.path.join(save, "library"))
        for f in o.save:
            shutil.copy(f, save)
        try:
            done = hidden.run([o.love, code, *o.game], dict(os.environ, XDG_DATA_HOME=home), o.limit)
            said = done.stdout + done.stderr
            if done.returncode:
                faults.append(f"ended with code {done.returncode}")
        except subprocess.TimeoutExpired as late:
            said = late.output if isinstance(late.output, str) else (late.output or b"").decode(errors="replace")
            faults.append(f"ended after {o.limit:g} s; give the game --quit=SECONDS")
        os.makedirs(o.out, exist_ok=True)
        for f in os.scandir(save):
            if f.is_file():
                shutil.copy(f.path, o.out)
        with open(os.path.join(o.out, "said.txt"), "w", encoding="utf-8") as f:
            f.write(said)
        for name in re.findall(r"--shot=([^@\s]+)", " ".join(o.game)):
            if not os.path.exists(os.path.join(save, name)):
                faults.append(f"{name} was not taken; is --quit later than it?")
        if re.search(r"^(ERROR|Error):", said, re.M):
            faults.append("stopped with an error, see said.txt and log.txt")
    finally:
        if save:
            shots.forget(home, save)
        shutil.rmtree(home, ignore_errors=True)
    print(said.strip()[-3000:])
    print("\n".join("FAILED: " + f for f in faults) or f"fine, see {o.out}")
    sys.exit(1 if faults else 0)


if __name__ == "__main__":
    main()
