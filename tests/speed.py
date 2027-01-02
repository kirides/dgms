#!/usr/bin/env python3
"""How long the processor works on a picture, in the same screens, for one or more versions of the game (tests/speed.lua).

    python tests/speed.py [FOLDER ...] [--game dwds --library FOLDER] [--native FOLDER] [--only WORD]
    python tests/speed.py --make-app digital-world.apk test.apk          once: the app for measuring on Android, made of that of a release
    python tests/speed.py [FOLDER ...] --android [SERIAL] [--cores slow] [--full] ...

Each FOLDER is a checkout, otherwise it is this one. They take turns, there and back (A B B A), so that a computer that gets warmer or busier does
not favour one. Without --game it plays the demo. The numbers are the median of all rounds, in ms. "change" is the difference to the first folder, in
cycles of the processor where the device tells its clock, otherwise in time; what differs by less than the same version does between two rounds ("+-") says nothing.
On this computer the game runs hidden, muted, with a save folder of its own, and without the Lua compiler, as on phones. On Android it runs
in an app of its own beside the real one, which has to be installed once: adb install test.apk. Nothing else may run meanwhile.
--native: a folder with what tools/native/library.sh makes, or the artifact "engine-native" of the workflow "Packages". Without it there is only Lua.
"""
import argparse, importlib.util, io, os, pathlib, re, shutil, statistics, subprocess, sys, tempfile, time, zipfile
import hidden, play, shots

TESTS = pathlib.Path(__file__).resolve().parent
REAL, APP = "io.github.kirides.digitalworld", "io.github.kirides.digitalspeed"  # of the same length: the name is changed in place
STORE = f"/sdcard/Android/data/{APP}/files"
NUMBERS = ["work", "p95", "worst", "longest", "fps", "garbage", "calls", "mhz"]


def module(path, name):
    spec = importlib.util.spec_from_file_location(name, path)
    m = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(m)
    return m


def start(o, path):
    cores = f', cores = "{o.cores}"' if o.cores else ""
    return f'\nrequire("tests.speed")("{path}", {{ frames = {o.frames}, places = {o.places}, full = {"true" if o.full else "false"}{cores} }})\n'


def settings(o):
    return "return { %s }\n" % ", ".join(f"{k} = {play.value(v)}" for k, v in (s.split("=", 1) for s in o.set))


def switches(o):
    return [f"--game={o.game}", "--fresh"] * bool(o.game) + ["--demo"] * (not o.game) + ["--quick", "--seed=1"]


def read(text):
    """The lines of tests/speed.lua -> { scene: { name: number } }, and what it says of the device"""
    scenes, about = {}, []
    for line in text.split("\n"):
        kind, *rest = line.split("\t")
        if kind == "scene":
            scenes[rest[0]] = dict(zip(NUMBERS, map(float, rest[1:])))
        elif kind == "about":
            about += rest
        elif kind == "error":
            raise SystemExit("The game stopped: " + rest[0].replace(" | ", "\n  "))
    if "done" not in text.split("\n"):
        raise SystemExit(f"The game did not come to the end. What it has measured:\n{text or 'nothing'}")
    return scenes, about


# This computer -------------------------------------------------------------------------------------------------------------------

def here(o, folder):
    home, save = tempfile.mkdtemp(prefix="speed-"), None
    try:
        code, save = shots.own_copy(folder, home)
        os.makedirs(save)  # fails when it is there already
        for name in ("speed.lua", "garbage.lua"):
            shutil.copy(TESTS / name, os.path.join(code, "tests"))
        for name in ("dgms.dll", "dgms.so"):
            if o.native and os.path.exists(os.path.join(o.native, name)):
                where = os.path.join(code, "native", "windows-x64" if name.endswith("dll") else "linux-x64")
                os.makedirs(where)
                shutil.copy(os.path.join(o.native, name), where)
        out = os.path.join(home, "speed.txt")
        with open(os.path.join(code, "main.lua"), "a", encoding="utf-8", newline="\n") as f:
            f.write(start(o, out.replace("\\", "/")))
        with open(os.path.join(save, "settings.lua"), "w", encoding="utf-8") as f:
            f.write(settings(o))
        if o.game:
            shutil.copytree(os.path.join(o.library, "library", o.game), os.path.join(save, "library", o.game))
        try:
            done = hidden.run([o.love, code, *switches(o), f"--size={o.size}"], dict(os.environ, XDG_DATA_HOME=home), o.limit)
            said = done.stdout + done.stderr
        except subprocess.TimeoutExpired:
            said = f"still running after {o.limit} s"
        if not os.path.exists(out):
            raise SystemExit("The game did not begin: " + said[-1500:])
        with open(out, encoding="utf-8") as f:
            return read(f.read())
    finally:
        if save:
            shots.forget(home, save)
        shutil.rmtree(home, ignore_errors=True)


# Android -------------------------------------------------------------------------------------------------------------------------

def adb(o, *args, fine=False):
    done = subprocess.run(["adb", *(["-s", o.android] if o.android else []), *args], capture_output=True, text=True, errors="replace",
                          env=dict(os.environ, MSYS_NO_PATHCONV="1"))
    if done.returncode and not fine:
        raise SystemExit(f"adb {' '.join(args)}: {done.stdout}{done.stderr}")
    return done.stdout


def pack(o, folder):
    """The game of a checkout as a release packs it, with its C++ and the tests"""
    release = module(os.path.join(folder, "tools", "release.py"), "release_of_it")
    with tempfile.TemporaryDirectory() as t:
        release.LAST = pathlib.Path(t) / "version.json"
        release.NATIVE = pathlib.Path(o.native or t)
        game = release.pack_game(release.clock())[0]
    out = io.BytesIO()
    with zipfile.ZipFile(io.BytesIO(game)) as old, zipfile.ZipFile(out, "w", zipfile.ZIP_DEFLATED) as new:
        for name in old.namelist():
            data = old.read(name)
            new.writestr(name, data + start(o, STORE + "/speed.txt").encode() if name == "main.lua" else data)
        for name in ("speed.lua", "garbage.lua"):
            new.write(TESTS / name, "tests/" + name)
    return out.getvalue()


def there(o, folder, files):
    """files: folder -> its game.zip"""
    adb(o, "shell", "am", "force-stop", APP)
    adb(o, "push", files[folder], STORE + "/game.zip")
    adb(o, "shell", "rm", "-f", STORE + "/speed.txt")
    adb(o, "shell", "am", "start", "-n", APP + "/org.love2d.android.GameActivity")
    end, text, gone = time.monotonic() + o.limit, "", 0
    while time.monotonic() < end and not re.search(r"^done$", text, re.M) and gone < 5:
        time.sleep(2)
        text = adb(o, "shell", "cat", STORE + "/speed.txt", fine=True).replace("\r", "")
        gone = 0 if adb(o, "shell", "pidof", APP, fine=True).strip() else gone + 1
    adb(o, "shell", "am", "force-stop", APP)
    return read(text if "\t" in text or "done" in text else "")


def prepare(o, work):
    """Looks whether the device can be used, and puts there what stays the same in all runs. Returns folder -> game.zip"""
    if APP not in adb(o, "shell", "pm", "list", "packages"):
        raise SystemExit("The app for measuring is not installed: --make-app makes it, adb install TEST.apk installs it")
    if "mWakefulness=Awake" not in adb(o, "shell", "dumpsys", "power"):
        raise SystemExit("The screen is off: switch it on and unlock it")
    front = re.search(r"mCurrentFocus=.*?\s(\S+)/", adb(o, "shell", "dumpsys", "window", "windows"))
    if front and re.match(r"io\.github\.kirides\.", front[1]) and front[1] != APP:
        raise SystemExit(f"{front[1]} is being used on this device: wait until it is over")
    adb(o, "shell", "mkdir", "-p", STORE + "/save")
    with open(os.path.join(work, "settings.lua"), "w", encoding="utf-8") as f:
        f.write(settings(o))
    copies = ["settings.lua"]
    adb(o, "push", f.name, STORE + "/save/settings.lua")
    if o.game:
        source = pathlib.Path(o.library) / "library" / o.game
        adb(o, "shell", "mkdir", "-p", f"{STORE}/save/library")
        adb(o, "push", "--sync", str(source), f"{STORE}/save/library/")
        copies += [f"library/{o.game}/{f.relative_to(source).as_posix()}" for f in source.rglob("*") if f.is_file()]
    for name, lines in (("copy.txt", copies), ("args.txt", switches(o))):
        path = os.path.join(work, name)
        pathlib.Path(path).write_bytes("\n".join(lines).encode())
        adb(o, "push", path, f"{STORE}/{name}")
    files = {}
    for i, folder in enumerate(dict.fromkeys(o.folders)):
        files[folder] = os.path.join(work, f"game{i}.zip")
        pathlib.Path(files[folder]).write_bytes(pack(o, folder))
    return files


def make_app(source, target, engine):
    """The APK of a release under another name, with tests/testapp instead of the loader, signed with a key that is thrown away"""
    wrapper = module(TESTS.parent / "tools" / "android" / "wrapper.py", "wrapper")
    with zipfile.ZipFile(source) as real, tempfile.TemporaryDirectory() as t:
        manifest = real.read("AndroidManifest.xml")
        for old, new in ((REAL, APP), ("Digital World", "Digital Speed")):
            for code in ("utf-8", "utf-16-le"):
                manifest = manifest.replace(old.encode(code), new.encode(code))
        if not any(APP.encode(code) in manifest for code in ("utf-8", "utf-16-le")):
            raise SystemExit(f"{source} is no APK of a release")
        loader = io.BytesIO()
        with zipfile.ZipFile(io.BytesIO(real.read("assets/game.love"))) as old, zipfile.ZipFile(loader, "w") as new:
            conf, count = re.subn(rb't\.identity = "[^"]*"', b't.identity = "dgms-speed"', old.read("conf.lua"), count=1)
            assert count == 1
            new.writestr("conf.lua", conf)
            new.write(TESTS / "testapp" / "main.lua", "main.lua")
            for name in old.namelist():
                if name.startswith("loader/") and name.endswith(".lua"):
                    new.writestr(name, old.read(name))
        raw = pathlib.Path(t) / "raw.apk"
        with zipfile.ZipFile(raw, "w") as out:
            for i in real.infolist():
                if re.match(r"META-INF/(.*\.(SF|RSA|EC|DSA)|MANIFEST\.MF)$", i.filename):
                    continue
                data = {"AndroidManifest.xml": manifest, "assets/game.love": loader.getvalue()}.get(i.filename) or real.read(i)
                wrapper.put(out, i.filename, data, i.compress_type == 0)
        key = wrapper.Key(pathlib.Path(t) / "key")
        key.make()
        key.engine = engine or key.engine
        if not key.engine.exists():
            raise SystemExit(f"apksigner.jar is missing: {key.engine} has it, tools/android/engine.sh makes that, and --engine names another")
        key.sign(raw, target)
    print(f"{target}: install it with adb install, and uninstall {APP} when all is measured")


# Both ------------------------------------------------------------------------------------------------------------------------------

def main():
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument("folders", nargs="*", default=[], metavar="FOLDER")
    p.add_argument("--game", help="an imported game instead of the demo; needs --library")
    p.add_argument("--library", help="a LÖVE save folder that holds library/ with imported games; it is only read")
    p.add_argument("--native", help="folder with the C++ of the game, for all versions")
    p.add_argument("--set", action="append", default=[], metavar="KEY=VALUE", help="a setting, as in src/settings.lua")
    p.add_argument("--rounds", type=int, default=2, help="how often each version is measured")
    p.add_argument("--frames", type=int, default=240, help="pictures of each screen; 0: none of them")
    p.add_argument("--places", type=int, default=0, help="also goes to so many new places")
    p.add_argument("--only", default="", help="shows only screens with this word")
    p.add_argument("--size", default="960x540", help="of the window, not on Android")
    p.add_argument("--limit", type=int, default=240, help="seconds after which a run is ended")
    p.add_argument("--love", default=play.love())
    p.add_argument("--android", nargs="?", const="", metavar="SERIAL", help="on the device that adb sees")
    p.add_argument("--cores", choices=["slow", "fast"], help="Android: stay on these; otherwise the game chooses as it always does")
    p.add_argument("--full", action="store_true", help="Android: as many pictures as it can, not 60 per second")
    p.add_argument("--make-app", nargs=2, metavar=("RELEASE", "TEST"))
    p.add_argument("--engine", type=pathlib.Path, help="engine package with apksigner.jar, for --make-app")
    o = p.parse_args()
    if o.make_app:
        return make_app(*o.make_app, o.engine)
    if o.game and not o.library:
        sys.exit("--game needs --library")
    if o.cores and o.android is None:
        sys.exit("--cores is for Android")
    o.folders = [os.path.abspath(f) for f in o.folders or [TESTS.parent]]
    found = {f: [] for f in o.folders}
    with tempfile.TemporaryDirectory() as work:
        files = prepare(o, work) if o.android is not None else None
        for r in range(o.rounds):
            for folder in list(found)[:: -1 if r % 2 else 1]:
                scenes, about = there(o, folder, files) if files else here(o, folder)
                if not any(found.values()):
                    print("\n".join(about))
                found[folder].append(scenes)
                print(f"round {r + 1}: {folder}", flush=True)
    first = o.folders[0]
    for folder, rounds in found.items():
        print(f"\n{folder}\n{'':28}{'work':>7}{'+-':>6}{'change':>9}{'p95':>8}{'worst':>8}{'longest':>9}{'fps':>7}{'KB':>7}{'calls':>7}" + f"{'MHz':>6}{'Mcycles':>9}" * bool(files))
        for name in rounds[0]:
            if o.only not in name or not all(name in r for r in rounds + found[first]):
                continue
            m = {n: statistics.median(r[name][n] for r in rounds) for n in NUMBERS}
            works = [r[name]["work"] for r in rounds]
            cycles = all(r[name]["mhz"] for r in rounds + found[first])
            mean = lambda of: statistics.median(r[name]["work"] * (r[name]["mhz"] / 1000 if cycles else 1) for r in of)
            change = f"{(mean(rounds) / mean(found[first]) - 1) * 100:+.1f} %" if folder != first else ""
            line = f"{name:28}{m['work']:7.2f}{f"{max(works) - min(works):.2f}" if len(works) > 1 else "?":>6}{change:>9}{m['p95']:8.2f}{m['worst']:8.2f}{m['longest']:9.1f}{m['fps']:7.1f}{m['garbage']:7.1f}{m['calls']:7.0f}"
            print(line + (f"{m['mhz']:6.0f}{mean(rounds) if cycles else 0:9.2f}" if files else ""))


if __name__ == "__main__":
    main()
