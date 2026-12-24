#!/usr/bin/env python3
"""Publishes this checkout as a new version for the Android app, which fetches the game from a web server.

    python tools/release.py --to X:\\www\\digitalworld     packs the game and adds it to index.json in that folder
    python tools/release.py                                the same again, the folder is remembered

The folder is plain files; any web server can show it. Its address is what the app asks (tools/android/wrapper.py --server, or typed into
the app). Needs only Python. The app starts a new version only when its checksum fits, and goes back to the last one when it does not run.
"""
import argparse, datetime, hashlib, io, json, os, pathlib, subprocess, zipfile

ROOT = pathlib.Path(__file__).resolve().parent.parent
KEPT = ROOT / "build" / "release.json"
GAME = ["main.lua", "conf.lua", "src", "data", "lang", "assets"]
NEEDS = 1                                                   # the lowest WRAPPER (tools/android/loader/loader/versions.lua) this game runs on
KEEP = 5                                                    # so many versions stay on the server


def pack(root, names):
    """A .love file: the same input gives the same bytes."""
    files = []
    for name in names:
        p = root / name
        files += [p] if p.is_file() else [f for f in p.rglob("*") if f.is_file()]
    out = io.BytesIO()
    with zipfile.ZipFile(out, "w", zipfile.ZIP_DEFLATED) as z:
        for f in sorted(files, key=lambda f: f.relative_to(root).as_posix()):
            if f.suffix.lower() in (".nds", ".sav", ".dsv"):
                raise SystemExit(f"{f} is a game file and must not go into the package")
            info = zipfile.ZipInfo(f.relative_to(root).as_posix(), (2000, 1, 1, 0, 0, 0))
            z.writestr(info, f.read_bytes(), zipfile.ZIP_DEFLATED)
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


def release(folder, now):
    folder.mkdir(parents=True, exist_ok=True)
    index = folder / "index.json"
    versions = json.loads(index.read_text("utf-8"))["versions"] if index.exists() else []
    code, name = version(now)
    if versions and versions[0]["code"] >= code:
        raise SystemExit("There is a version of this minute already.")
    data = pack(ROOT, GAME)
    digest = hashlib.sha256(data).hexdigest()
    if versions and versions[0]["sha256"] == digest:
        raise SystemExit(f"Nothing has changed since version {versions[0]['version']}.")
    file = f"digital-world-{name}.zip"
    versions.insert(0, {"version": name, "code": code, "url": file, "sha256": digest, "size": len(data), "wrapper": NEEDS, "notes": commit()})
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
