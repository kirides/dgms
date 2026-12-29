#!/usr/bin/env python3
"""Publishes this checkout as a new version for the apps on Android, the PS Vita and the PC, which fetch the game from their update channel.

    python tools/release.py --to X:\\www\\digitalworld     packs the game and adds it to index.json in that folder
    python tools/release.py                                the same again, the folder is remembered

The folder is plain files; any web server can show it, and on the same PC the app can read the folder itself. Its address is the update channel
(typed into the launcher or the app, or tools/android/wrapper.py --server). The releases on GitHub are made by .github/workflows/release.yml with

    python tools/release.py --github OWNER/NAME --index index.json --to FOLDER [--tag TAG] [--notes TEXT]
    python tools/release.py --index index.json --drop TAG          a release was deleted

which leaves the files to upload in FOLDER, the zip and digital-world.love (the app for a PC), and names their addresses at the release in
index.json. Needs only Python. The app starts a new version only when its checksum fits, and goes back to the last one when it does not run.
"""
import argparse, datetime, gzip, hashlib, io, json, os, pathlib, re, subprocess, time, urllib.parse, zipfile, zlib

ROOT = pathlib.Path(__file__).resolve().parent.parent
KEPT = ROOT / "build" / "release.json"
LAST = ROOT / "build" / "version.json"                      # the version that was packed last
LOADER = ROOT / "tools" / "android" / "loader"
NATIVE = ROOT / "build" / "native"                          # the C++ of the game, by tools/native/library.sh
SHARED = {"loader/channel.lua": "src/channel.lua", "loader/textedit.lua": "src/textedit.lua"}   # what the loader has of the game
GAME = ["main.lua", "conf.lua", "src", "data", "lang", "assets"]
# The C++ in the zip of the game, where src/cpp.lua looks for it -> what tools/native/library.sh makes. The PS Vita has it in its program.
LIBRARIES = {"native/windows-x64/dgms.dll": "dgms.dll", "native/linux-x64/dgms.so": "dgms.so", "native/android-arm64/dgms.so": "dgms-android.so",
             "native/android-arm64/draw.so": "dgms-draw-android.so",
             "native/android-arm/dgms.so": "dgms-android-arm.so", "native/android-arm/draw.so": "dgms-draw-android-arm.so"}
VITA = ROOT / "build" / "vita"                              # the program of the PS Vita app, by tools/vita/engine.sh
NEEDS = 1                                                   # the lowest WRAPPER (tools/android/loader/loader/versions.lua) this game runs on
NEEDS_VITA = 1                                              # the same for the app of the PS Vita, which has the same loader
KEEP = 15                                                   # so many versions stay on the server


def clock():
    """The time a version is named after. SOURCE_DATE_EPOCH sets it, to make a version again exactly as it was (docs/reproducible.md)."""
    return datetime.datetime.fromtimestamp(int(os.environ.get("SOURCE_DATE_EPOCH") or time.time()), datetime.timezone.utc)


def write_zip(target, files):
    """files: pairs of name and bytes. The same input gives the same bytes, on every system."""
    with zipfile.ZipFile(target, "w", zipfile.ZIP_DEFLATED) as z:
        for name, data in files:
            info = zipfile.ZipInfo(name, (2000, 1, 1, 0, 0, 0))
            info.create_system = 3                          # otherwise it says whether Windows made it
            z.writestr(info, data, zipfile.ZIP_DEFLATED)


def letters(data):
    """The first line for a file with words: the letters in it that not every font has. src/lang.lua would have to look
    for them in all of it, which takes a PS Vita a second."""
    lines = (l for l in data.split(b"\n") if not l.lstrip().startswith(b"#"))
    found = set(re.findall(rb"[\xc4-\xe1\xe3-\xed][\x80-\xbf]+", b"\n".join(lines)))
    return b"#letters " + b" ".join(sorted(found)) + b"\n"


def parts(data):
    """The texts of a game with what is said, msg/<file>/<number>, packed file by file, so that the game unpacks only what
    it needs: the letters, lines "msg/3/ 1234" with the packed size of each part in their order ("-": all other lines), an
    empty line, the parts. None where nothing is said."""
    lines = {b"-": [b"# the rest"]}
    for line in data.split(b"\n"):
        said = re.match(rb"msg/[^\s/=]+/", line)
        lines.setdefault(said[0] if said else b"-", []).append(line)
    if len(lines) == 1:
        return None
    packs = {name: zlib.compress(b"\n".join(part), 9) for name, part in lines.items()}
    index = [b"%s %d\n" % (name, len(pack)) for name, pack in packs.items()]
    return b"".join([letters(data), *index, b"\n", *packs.values()])


def packed(name, data):
    """Name and bytes of a file as it is handed out: src/lang.lua reads the words of lang/ packed as well."""
    if name.startswith("lang/") and name.endswith(".txt"):
        data = data.removeprefix(b"\xef\xbb\xbf")
        split = parts(data)
        if split:
            return name + ".parts", split
        data = letters(data) + data
        return name + ".gz", gzip.compress(data, 9, mtime=0)
    return name, data


def pack(root, names, more={}):
    """A .love file: the same input gives the same bytes. more: name -> bytes of files that are not in the folder."""
    files = []
    for name in names:
        p = root / name
        files += [p] if p.is_file() else [f for f in p.rglob("*") if f.is_file()]
    inside = {}
    for f in sorted(files, key=lambda f: f.relative_to(root).as_posix()):
        if f.suffix.lower() in (".nds", ".sav", ".dsv"):
            raise SystemExit(f"{f} is a game file and must not go into the package")
        name, data = packed(f.relative_to(root).as_posix(), f.read_bytes())
        if name in inside:
            raise SystemExit(f"{name} would be there twice, plain and packed")
        inside[name] = data
    out = io.BytesIO()
    write_zip(out, [*inside.items(), *sorted(more.items())])
    return out.getvalue()


def version(now):
    """Grows with every minute, so a newer build is always an update. Name in local time."""
    first = datetime.datetime(2026, 1, 1, tzinfo=datetime.timezone.utc)
    return int((now - first).total_seconds() // 60), now.astimezone().strftime("%Y.%m.%d-%H%M")


def write(path, data):
    """The new file takes the place of the old one at once, so nobody reads half of it."""
    fresh = path.with_name(path.name + ".new")
    fresh.write_bytes(data)
    os.replace(fresh, path)


def commit():
    done = subprocess.run(["git", "-C", str(ROOT), "log", "-1", "--format=%h %s"], capture_output=True)
    return done.stdout.decode(errors="replace").strip()[:400]


def pack_game(now, libraries=True):
    """The game as it is handed out: its bytes, code and version. libraries: with its C++, which the browser can't use. version.txt in it holds the version, which the launcher shows. A game that
    has not changed since it was last packed here keeps its version, for the app and the browser alike, so it is no update. Not with
    SOURCE_DATE_EPOCH, which asks for one version."""
    more = {}
    for name, file in LIBRARIES.items():
        for data in native(file).values():
            more[name] = data
    digest = hashlib.sha256(pack(ROOT, GAME, more) + (vita_engine()[0] or "").encode()).hexdigest()
    last = json.loads(LAST.read_text("utf-8")) if LAST.exists() else {}
    if last.get("game") != digest or os.environ.get("SOURCE_DATE_EPOCH"):
        code, name = version(now)
        last = {"game": digest, "code": code, "version": name}
        LAST.parent.mkdir(exist_ok=True)
        LAST.write_text(json.dumps(last), "utf-8")
    more = {**(more if libraries else {}), "version.txt": last["version"].encode()}
    return pack(ROOT, GAME, more), last["code"], last["version"]


def native(name):
    """A library with the C++ of the game, as { name: bytes }. Empty when it was not built: the game does the same in Lua, only slower."""
    file = NATIVE / name
    if file.exists():
        return {name: file.read_bytes()}
    print(f"Without {name}: tools/native/library.sh makes it")
    return {}


def vita_engine():
    """The program of the PS Vita app that belongs to this version: id and bytes, or nothing. The app replaces its own with it (src/engine.lua)."""
    program, how = VITA / "eboot.bin", VITA / "build.txt"
    found = re.search(r"^engine ([0-9a-f]+)$", how.read_text("utf-8"), re.M) if program.exists() and how.exists() else None
    if found:
        return found[1], program.read_bytes()
    print("Without the program of the PS Vita app: tools/vita/engine.sh makes it")
    return None, b""


def loader(server=None, game=None):
    """The app without the engine, as a .love file. server: the update channel it begins with, otherwise that of src/channel.lua. game: what
    pack_game() returns, to start without a server."""
    more = {name: (ROOT / file).read_bytes() for name, file in SHARED.items()}
    if server:
        more["loader/address.lua"] = f"return {json.dumps(server)}\n".encode()
    if game:
        data, code, name = game
        more["game.zip"] = data
        more["loader/bundled.lua"] = f'return {{ code = {code}, name = "{name}", sum = "{hashlib.sha256(data).hexdigest()}" }}\n'.encode()
    return pack(LOADER, ["main.lua", "conf.lua", "loader"], more)


def read(index):
    return json.loads(index.read_text("utf-8"))["versions"] if index.exists() else []


def save(index, versions):
    index.parent.mkdir(parents=True, exist_ok=True)
    write(index, json.dumps({"name": "Digital World", "versions": versions[:KEEP]}, ensure_ascii=False, indent=1).encode())


def entry(versions, game, url, notes, engine):
    """What the index says of this version, once it is clear that it is newer than those there. engine: name, id and bytes of the Vita's program."""
    data, code, name = game
    digest = hashlib.sha256(data).hexdigest()
    if versions and versions[0]["sha256"] == digest:
        raise SystemExit(f"Nothing has changed since version {versions[0]['version']}.")
    if versions and versions[0]["code"] >= code:
        raise SystemExit("There is a version of this minute already, or a newer one.")
    new = {"version": name, "code": code, "url": url, "sha256": digest, "size": len(data), "wrapper": NEEDS, "vita": NEEDS_VITA, "notes": notes}
    if engine:
        url, id, data = engine
        new["engine"] = {"vita": {"id": id, "url": url, "sha256": hashlib.sha256(data).hexdigest(), "size": len(data)}}
    return new


def names(version):
    """The files of a version in the folder of a web server."""
    return {version["url"], *(e["url"] for e in version.get("engine", {}).values())}


def release(folder, now):
    folder.mkdir(parents=True, exist_ok=True)
    index = folder / "index.json"
    versions = read(index)
    game = data, _, name = pack_game(now)
    file = f"digital-world-{name}.zip"
    id, program = vita_engine()
    engine = (f"digital-world-vita-{id}.bin", id, program) if id else None
    versions.insert(0, entry(versions, game, file, commit(), engine))
    write(folder / file, data)                              # the index comes last: everything it names is there
    if engine:
        write(folder / engine[0], program)
    save(index, versions)
    kept = {name for v in versions[:KEEP] for name in names(v)}
    for v in versions[KEEP:]:
        for name in names(v) - kept:                        # several versions may have the same engine
            (folder / name).unlink(missing_ok=True)
    return folder / file, len(data)


def github(repository, index, folder, now, tag=None, notes=None):
    """The files of a release and its entry in the index. Returns the tag, which is the version when none is given."""
    versions = read(index)
    game = data, _, name = pack_game(now)
    tag, file = tag or name, f"digital-world-{name}.zip"
    place = f"https://github.com/{repository}/releases/download/{urllib.parse.quote(tag, safe='')}/"
    id, program = vita_engine()
    engine = f"digital-world-vita-{id}.bin"
    new = entry(versions, game, place + file, (notes or commit()).strip()[:400], id and (place + engine, id, program))
    folder.mkdir(parents=True, exist_ok=True)
    if id:
        write(folder / engine, program)
    write(folder / file, data)
    write(folder / "digital-world.love", loader(game=game))
    save(index, [{**new, "tag": tag}] + [v for v in versions if v.get("tag") != tag])
    return tag


def main():
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument("--to", type=pathlib.Path, help="folder that the web server shows")
    p.add_argument("--github", metavar="OWNER/NAME", help="prepare a release of this repository")
    p.add_argument("--index", type=pathlib.Path, help="index.json of --github and --drop")
    p.add_argument("--tag", help="of a release that is there already")
    p.add_argument("--notes", help="what the list of versions says; otherwise the last commit")
    p.add_argument("--drop", metavar="TAG", help="take a release out of the index")
    a = p.parse_args()
    now = clock()
    if (a.github or a.drop) and not a.index or a.github and not a.to:
        raise SystemExit("--github needs --index FILE and --to FOLDER, --drop needs --index FILE")
    if a.drop:
        return save(a.index, [v for v in read(a.index) if v.get("tag") != a.drop])
    if a.github:
        return print(github(a.github, a.index, a.to, now, a.tag, a.notes))
    folder = a.to or (KEPT.exists() and pathlib.Path(json.loads(KEPT.read_text("utf-8"))["to"]))
    if not folder:
        raise SystemExit("The first time, --to FOLDER is needed")
    file, size = release(folder, now)
    KEPT.parent.mkdir(exist_ok=True)
    KEPT.write_text(json.dumps({"to": str(folder.absolute())}), "utf-8")
    print(f"{file} ({size / 1e6:.1f} MB)")


if __name__ == "__main__":
    main()
