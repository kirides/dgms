#!/usr/bin/env python3
"""Publishes this checkout as a new version for the apps on Android and the PS Vita, which fetch the game from a web server.

    python tools/release.py --to X:\\www\\digitalworld     packs the game and adds it to index.json in that folder
    python tools/release.py                                the same again, the folder is remembered

The folder is plain files; any web server can show it. Its address is what the app asks (tools/android/wrapper.py --server, or typed into
the app). Needs only Python. The app starts a new version only when its checksum fits, and goes back to the last one when it does not run.
"""
import argparse, datetime, gzip, hashlib, io, json, os, pathlib, subprocess, zipfile

ROOT = pathlib.Path(__file__).resolve().parent.parent
KEPT = ROOT / "build" / "release.json"
LAST = ROOT / "build" / "version.json"                      # the version that was packed last
GAME = ["main.lua", "conf.lua", "src", "data", "lang", "assets"]
NEEDS = 1                                                   # the lowest WRAPPER (tools/android/loader/loader/versions.lua) this game runs on
NEEDS_VITA = 1                                              # the same for the app of the PS Vita, which has the same loader
KEEP = 15                                                   # so many versions stay on the server


def packed(name, data):
    """Name and bytes of a file as it is handed out: the words of lang/ are packed with gzip, which src/lang.lua reads as well."""
    if name.startswith("lang/") and name.endswith(".txt"):
        return name + ".gz", gzip.compress(data, 9, mtime=0)
    return name, data


def pack(root, names, more={}):
    """A .love file: the same input gives the same bytes. more: name -> bytes of files that are not in the folder."""
    files = []
    for name in names:
        p = root / name
        files += [p] if p.is_file() else [f for f in p.rglob("*") if f.is_file()]
    out = io.BytesIO()
    with zipfile.ZipFile(out, "w", zipfile.ZIP_DEFLATED) as z:
        for f in sorted(files, key=lambda f: f.relative_to(root).as_posix()):
            if f.suffix.lower() in (".nds", ".sav", ".dsv"):
                raise SystemExit(f"{f} is a game file and must not go into the package")
            name, data = packed(f.relative_to(root).as_posix(), f.read_bytes())
            if name in z.namelist():
                raise SystemExit(f"{name} would be there twice, plain and packed")
            z.writestr(zipfile.ZipInfo(name, (2000, 1, 1, 0, 0, 0)), data, zipfile.ZIP_DEFLATED)
        for name in sorted(more):
            z.writestr(zipfile.ZipInfo(name, (2000, 1, 1, 0, 0, 0)), more[name], zipfile.ZIP_DEFLATED)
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


def pack_game(now):
    """The game as it is handed out: its bytes, code and version. version.txt in it holds the version, which the launcher shows. A game that
    has not changed since it was last packed here keeps its version, for the app and the browser alike, so it is no update."""
    digest = hashlib.sha256(pack(ROOT, GAME)).hexdigest()
    last = json.loads(LAST.read_text("utf-8")) if LAST.exists() else {}
    if last.get("game") != digest:
        code, name = version(now)
        last = {"game": digest, "code": code, "version": name}
        LAST.parent.mkdir(exist_ok=True)
        LAST.write_text(json.dumps(last), "utf-8")
    return pack(ROOT, GAME, {"version.txt": last["version"].encode()}), last["code"], last["version"]


def release(folder, now):
    folder.mkdir(parents=True, exist_ok=True)
    index = folder / "index.json"
    versions = json.loads(index.read_text("utf-8"))["versions"] if index.exists() else []
    data, code, name = pack_game(now)
    digest = hashlib.sha256(data).hexdigest()
    if versions and versions[0]["sha256"] == digest:
        raise SystemExit(f"Nothing has changed since version {versions[0]['version']}.")
    if versions and versions[0]["code"] >= code:
        raise SystemExit("There is a version of this minute already, or a newer one.")
    file = f"digital-world-{name}.zip"
    versions.insert(0, {"version": name, "code": code, "url": file, "sha256": digest, "size": len(data), "wrapper": NEEDS, "vita": NEEDS_VITA, "notes": commit()})
    write(folder / file, data)                              # the index comes last: everything it names is there
    write(index, json.dumps({"name": "Digital World", "versions": versions[:KEEP]}, ensure_ascii=False, indent=1).encode())
    for v in versions[KEEP:]:
        (folder / v["url"]).unlink(missing_ok=True)
    return folder / file, len(data)


def main():
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument("--to", type=pathlib.Path, help="folder that the web server shows")
    a = p.parse_args()
    folder = a.to or (KEPT.exists() and pathlib.Path(json.loads(KEPT.read_text("utf-8"))["to"]))
    if not folder:
        raise SystemExit("The first time, --to FOLDER is needed")
    file, size = release(folder, datetime.datetime.now(datetime.timezone.utc))
    KEPT.parent.mkdir(exist_ok=True)
    KEPT.write_text(json.dumps({"to": str(folder.absolute())}), "utf-8")
    print(f"{file} ({size / 1e6:.1f} MB)")


if __name__ == "__main__":
    main()
