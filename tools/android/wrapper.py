#!/usr/bin/env python3
"""Builds the Android app and adds it to an F-Droid repository, which is a folder of plain files.

The app is LÖVE with a small loader (tools/android/loader) that fetches the game from a server, see tools/release.py. So this is needed once,
and later only when LÖVE, the loader or the icon change.

    python tools/android/wrapper.py --new-key                         once: make the key that signs every version of the app
    python tools/android/wrapper.py --apk digital-world.apk           only the APK
    python tools/android/wrapper.py --repo X:\\www\\fdroid\\repo --url https://my.server/fdroid/repo
    python tools/android/wrapper.py                                   the same again, folder and address are remembered
    python tools/android/wrapper.py --apks FOLDER                     an APK for each processor in the engine package, and a universal one

    python tools/android/wrapper.py --game --apk digital-world.apk    with this checkout's game in it, as in a release

An APK is for ARM, 64 and 32 bit; --abi arm64-v8a or --abi all makes it for others that the engine package has. Nothing is compiled for that. With --engine,
named once for each, it takes the processors from several packages that were built apart.

The app looks for the game in the releases on GitHub (src/channel.lua). --server https://my.server/game gives this APK another update channel,
the folder of tools/release.py; it is not remembered. The player can change it in the launcher. F-Droid reads repositories
over http or https only, not from a network share, so a web server has to show the folder of --repo at --url.

Needs Python and Java (JAVA_HOME or on the PATH), and build/android/engine.zip, which tools/android/engine.sh makes. The key lies in
~/.digital-world-android (or --key DIR), never in the repository. Keep a copy of it: Android takes an update of the app only when it has the
same key, otherwise it has to be uninstalled first, and the saves and imported ROMs go with it.
"""
import argparse, hashlib, html, io, json, os, pathlib, secrets, shutil, struct, subprocess, sys, tempfile, urllib.parse, zipfile

ROOT = pathlib.Path(__file__).resolve().parent.parent.parent
sys.path.insert(0, str(ROOT / "tools"))
from release import clock, commit, loader, pack_game, version, write

ENGINE = ROOT / "build" / "android" / "engine.zip"
ICON = pathlib.Path(__file__).resolve().parent / "overlay" / "res" / "drawable-nodpi" / "icon.png"
NAME, ALIAS, NO_VERSION = "Digital World", "digitalworld", "0000.00.00-0000"
KEEP = 5                                                    # so many versions stay in the repository
SUMMARY = {"en-US": "Digimon World DS, Dawn and Dusk on one screen", "de": "Digimon World DS, Dawn und Dusk auf einem Bildschirm"}
DESCRIPTION = {"en-US": "Fetches the game from your own server and keeps it up to date. Contains no game files: import your own ROM in the launcher.", "de": "Holt das Spiel vom eigenen Server und hält es aktuell. Enthält keine Spieldateien: im Launcher das eigene ROM importieren."}


# Java ------------------------------------------------------------------------------------------------------------------------

def java(tool, *args):
    home = os.environ.get("JAVA_HOME")
    exe = shutil.which(tool, path=str(pathlib.Path(home) / "bin")) if home else None
    exe = exe or shutil.which(tool)
    if not exe:
        raise SystemExit(f"{tool} not found: install Java (a JRE of version 11 or later) or set JAVA_HOME")
    done = subprocess.run([exe, *map(str, args)], capture_output=True)
    if done.returncode:
        raise SystemExit(f"{tool} failed:\n{(done.stdout + done.stderr).decode(errors='replace')}")
    return done.stdout


class Key:
    def __init__(self, folder):
        self.folder, self.store, self.word = folder, folder / "key.p12", folder / "password.txt"
        self.engine = ENGINE                                # it brings the program that signs

    def make(self):
        if self.store.exists():
            raise SystemExit(f"There is a key already: {self.store}")
        self.folder.mkdir(parents=True, exist_ok=True)
        self.word.write_text(secrets.token_urlsafe(24))
        self.word.chmod(0o600)
        java("keytool", "-genkeypair", "-keystore", self.store, "-storetype", "PKCS12", "-storepass:file", self.word, "-alias", ALIAS,
             "-keyalg", "RSA", "-keysize", "4096", "-sigalg", "SHA256withRSA", "-validity", "20000", "-dname", f"CN={NAME}")
        self.store.chmod(0o600)

    def fingerprint(self):
        if not self.store.exists():
            raise SystemExit(f"No key in {self.folder}. Copy yours there, or make the first one with --new-key.")
        return hashlib.sha256(java("keytool", "-exportcert", "-keystore", self.store, "-storepass:file", self.word, "-alias", ALIAS)).hexdigest()

    def sign(self, source, target, *how):
        with tempfile.TemporaryDirectory() as t:
            with zipfile.ZipFile(self.engine) as z:
                jar = z.extract("apksigner.jar", t)
            java("java", "-jar", jar, "sign", "--ks", self.store, "--ks-key-alias", ALIAS, "--ks-pass", f"file:{self.word}",
                 "--v4-signing-enabled", "false", *how, "--in", source, "--out", target)


# The APK ---------------------------------------------------------------------------------------------------------------------

class Manifest:
    """AndroidManifest.xml in Android's binary form: reads what the index needs, and changes the version in place."""
    ID = {0x01010003: "name", 0x0101021B: "versionCode", 0x0101021C: "versionName", 0x0101020C: "minSdkVersion", 0x01010270: "targetSdkVersion"}

    def __init__(self, data):
        self.data, self.tags = bytearray(data), []
        at, strings, ids = struct.unpack_from("<H", data, 2)[0], [], []
        while at < len(data):
            kind, head, size = struct.unpack_from("<HHI", data, at)
            if kind == 0x0001:
                strings = self.strings(at)
            elif kind == 0x0180:
                ids = struct.unpack_from(f"<{(size - head) // 4}I", data, at + head)
            elif kind == 0x0102:                            # the start of a tag
                name, = struct.unpack_from("<I", data, at + head + 4)
                first, each, count = struct.unpack_from("<HHH", data, at + head + 8)
                found = {}
                for i in range(count):
                    a = at + head + first + i * each
                    key, text = struct.unpack_from("<Ii", data, a + 4)
                    value, = struct.unpack_from("<I", data, a + 16)
                    key = self.ID.get(ids[key]) if key < len(ids) else strings[key]
                    found[key] = (strings[text] if text >= 0 else value, a + 16)
                self.tags.append((strings[name], found))
            at += size

    def strings(self, at):
        d = self.data
        count, _, flags, start = struct.unpack_from("<IIII", d, at + 8)
        out = []
        for i in range(count):
            p = at + start + struct.unpack_from("<I", d, at + 28 + 4 * i)[0]
            if flags & 0x100:                               # UTF-8: length in characters, then in bytes, each of one or two bytes
                p += 2 if d[p] & 0x80 else 1
                n = d[p]
                p += 1
                if n & 0x80:
                    n, p = (n & 0x7F) << 8 | d[p], p + 1
                out.append(d[p:p + n].decode("utf-8", "replace"))
            else:
                n, = struct.unpack_from("<H", d, p)
                out.append(d[p + 2:p + 2 + 2 * n].decode("utf-16-le", "replace"))
        return out

    def get(self, tag, key):
        return next((found[key][0] for name, found in self.tags if name == tag and key in found), None)

    def all(self, tag, key):
        return [found[key][0] for name, found in self.tags if name == tag and key in found]

    def set_version(self, code, name):
        assert len(name) == len(NO_VERSION)
        struct.pack_into("<I", self.data, next(found["versionCode"][1] for tag, found in self.tags if tag == "manifest"), code)
        for coding in ("utf-8", "utf-16-le"):
            old = NO_VERSION.encode(coding)
            if self.data.count(old) == 1:
                self.data[:] = self.data.replace(old, name.encode(coding))
                return
        raise SystemExit("The engine package has no place for the version: build it with tools/android/engine.sh")


def put(z, name, data, stored):
    """Files that are not compressed begin at a multiple of 4 bytes, libraries at one of 16 KB: Android uses them right from the APK."""
    info = zipfile.ZipInfo(name, (2000, 1, 1, 0, 0, 0))
    info.compress_type = zipfile.ZIP_STORED if stored else zipfile.ZIP_DEFLATED
    if stored:
        to = 16384 if name.endswith(".so") else 4
        gap = -(z.fp.tell() + 30 + len(name.encode()) + 6) % to
        info.extra = struct.pack("<HHH", 0xD935, 2 + gap, to) + bytes(gap)
    z.writestr(info, data)


def processor(name):
    return name.split("/")[1] if name.startswith("lib/") else None


class Engine:
    """The files of the engine packages: what they share, and the libraries of each processor."""
    def __init__(self, paths):
        self.files, self.abis = {}, []
        for path in paths:
            if not path.exists():
                raise SystemExit(f"{path} is missing: make it with tools/android/engine.sh")
            with zipfile.ZipFile(path) as z:
                apk = zipfile.ZipFile(io.BytesIO(z.read("engine.apk")))
                if "build.txt" in z.namelist():             # what the engine was built with
                    self.files.setdefault("assets/build.txt", (z.read("build.txt"), False))
            abis = {processor(n) for n in apk.namelist()} - {None}
            if abis & set(self.abis):
                raise SystemExit(f"{path}: another package has {', '.join(sorted(abis & set(self.abis)))} already")
            self.abis += sorted(abis)
            shared = {n for n in self.files if not processor(n)} - {"assets/build.txt"}
            new = {i.filename: (apk.read(i), i.compress_type == zipfile.ZIP_STORED) for i in apk.infolist()}
            if shared and (shared != {n for n in new if not processor(n)} or any(self.files[n] != new[n] for n in shared)):
                raise SystemExit(f"{path} does not belong to {paths[0]}: more than the libraries differs. Build both from the same state.")
            self.files.update(new)

    def pick(self, wanted):
        """Names of processors, or all"""
        if wanted == "all":
            return self.abis
        missing = [a for a in wanted.split(",") if a not in self.abis]
        if missing:
            raise SystemExit(f"The engine package has {', '.join(self.abis)}, but not {', '.join(missing)}: tools/android/engine.sh -Pabis=...")
        return wanted.split(",")


def build(key, target, now, server, engine, abis, game=None):
    manifest = Manifest(engine.files["AndroidManifest.xml"][0])
    manifest.set_version(*version(now))
    with tempfile.TemporaryDirectory() as t:
        raw = pathlib.Path(t) / "raw.apk"
        with zipfile.ZipFile(raw, "w") as out:
            for name, (data, stored) in sorted(engine.files.items()):
                if processor(name) in (None, *abis):
                    put(out, name, bytes(manifest.data) if name == "AndroidManifest.xml" else data, stored)
            put(out, "assets/game.love", loader(server, game), True)
        key.sign(raw, target)
    return Manifest(manifest.data), sorted(abis)


# The repository --------------------------------------------------------------------------------------------------------------

def digest(data):
    return hashlib.sha256(data).hexdigest()


def publish(key, folder, url, now, server, engine, abis, game):
    stamp, print_ = int(now.timestamp() * 1000), key.fingerprint()
    folder.mkdir(parents=True, exist_ok=True)
    index = folder / "index-v2.json"
    before = json.loads(index.read_text("utf-8")) if index.exists() else {"packages": {}}
    with tempfile.TemporaryDirectory() as t:
        apk = pathlib.Path(t) / "game.apk"
        m, native = build(key, apk, now, server, engine, abis, game)
        data = apk.read_bytes()
    app, code = m.get("manifest", "package"), m.get("manifest", "versionCode")
    old = before["packages"].get(app, {})
    versions = sorted(old.get("versions", {}).values(), key=lambda v: -v["manifest"]["versionCode"])
    if versions and versions[0]["manifest"]["signer"]["sha256"] != [print_]:
        raise SystemExit("The versions in this repository were signed with another key. Phones would refuse the update.")
    if versions and versions[0]["manifest"]["versionCode"] >= code:
        raise SystemExit("There is a version of this minute already.")
    file = f"{app}_{code}.apk"
    versions.insert(0, {
        "added": stamp, "file": {"name": "/" + file, "sha256": digest(data), "size": len(data)}, "whatsNew": {"en-US": commit()},
        "manifest": {"versionName": m.get("manifest", "versionName"), "versionCode": code, "nativecode": native,
                     "usesSdk": {"minSdkVersion": m.get("uses-sdk", "minSdkVersion"), "targetSdkVersion": m.get("uses-sdk", "targetSdkVersion")},
                     "signer": {"sha256": [print_]}, "usesPermission": [{"name": p} for p in m.all("uses-permission", "name")]}})
    versions, gone = versions[:KEEP], versions[KEEP:]
    icon = ICON.read_bytes()
    picture = {"en-US": {"name": "/icon.png", "sha256": digest(icon), "size": len(icon)}}
    content = {
        "repo": {"name": {"en-US": NAME}, "description": {"en-US": NAME + ", our own builds"}, "icon": picture, "address": url, "timestamp": stamp},
        "packages": {app: {
            "metadata": {"name": {"en-US": NAME}, "summary": SUMMARY, "description": DESCRIPTION, "icon": picture,
                         "added": old.get("metadata", {}).get("added", stamp), "lastUpdated": stamp, "preferredSigner": print_},
            "versions": {v["file"]["sha256"]: v for v in versions}}}}
    listing = json.dumps(content, ensure_ascii=False, indent=1).encode()
    entry = json.dumps({"timestamp": stamp, "version": 20002, "index": {
        "name": "/index-v2.json", "sha256": digest(listing), "size": len(listing), "numPackages": 1}}).encode()
    with tempfile.TemporaryDirectory() as t:
        raw, signed = pathlib.Path(t) / "raw.jar", pathlib.Path(t) / "entry.jar"
        with zipfile.ZipFile(raw, "w", zipfile.ZIP_DEFLATED) as z:
            z.writestr("entry.json", entry)
        key.sign(raw, signed, "--min-sdk-version", "23", "--max-sdk-version", "24", "--v1-signing-enabled", "true",
                 "--v2-signing-enabled", "false", "--v3-signing-enabled", "false")
        jar = signed.read_bytes()
    # entry.jar comes last: only then phones see the new version, and everything it names is there
    write(folder / file, data)
    write(folder / "icon.png", icon)
    write(folder / "index.html", page(url, print_, file, versions[0]["manifest"]["versionName"]))
    write(index, listing)
    write(folder / "entry.jar", jar)
    for v in gone:
        (folder / v["file"]["name"].lstrip("/")).unlink(missing_ok=True)
    print(f"{file} ({len(data) / 1e6:.1f} MB) is in {folder}\nAdd this address in F-Droid once: {url}?fingerprint={print_.upper()}")


def page(url, print_, file, version):
    link = f"{url}?fingerprint={print_.upper()}"
    scheme, rest = link.split("://", 1)
    open_ = html.escape(("fdroidrepos" if scheme == "https" else "fdroidrepo") + "://" + rest)
    return f"""<!doctype html><html lang="en"><meta charset="utf-8"><meta name="viewport" content="width=device-width"><title>{NAME}</title>
<style>body{{background:#0b1420;color:#e8eef5;font:18px/1.5 system-ui,sans-serif;max-width:34em;margin:2em auto;padding:0 1em}}a{{color:#ff8f28}}code{{word-break:break-all}}img{{width:96px}}</style>
<img src="icon.png" alt=""><h1>{NAME}</h1>
<p><a href="{open_}">Add to F-Droid</a>, then install it there. Updates come by themselves.</p>
<p>If the link does nothing, add this address under Repositories in F-Droid:<br><code>{html.escape(link)}</code></p>
<p>Without F-Droid: <a href="{file}">version {version}</a></p></html>
""".encode()


def address(url):
    """F-Droid looks for the files in /fdroid/repo below an address that does not end in /repo, so only such an address is clear."""
    url = url.rstrip("/")
    if urllib.parse.urlsplit(url).scheme not in ("http", "https") or not url.endswith("/repo"):
        raise SystemExit("--url is the address of the folder itself. It begins with https:// or http:// and has to end in /repo.")
    return url


def main():
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument("--server", help="another update channel than the releases on GitHub")
    p.add_argument("--repo", help="folder of the F-Droid repository")
    p.add_argument("--url", help="address at which F-Droid finds that folder")
    p.add_argument("--apk", type=pathlib.Path, help="write only the APK, to this file")
    p.add_argument("--apks", type=pathlib.Path, help="write an APK for each processor and a universal one to this folder")
    p.add_argument("--abi", default="arm64-v8a,armeabi-v7a", help="processors of the APK, with commas between them, or all (default: %(default)s)")
    p.add_argument("--engine", type=pathlib.Path, action="append", help="engine package, instead of build/android/engine.zip")
    p.add_argument("--key", type=pathlib.Path, default=pathlib.Path.home() / ".digital-world-android", help="folder of the key")
    p.add_argument("--new-key", action="store_true")
    p.add_argument("--signer", metavar="SHA256", help="stop when the certificate of the key is not this one")
    p.add_argument("--game", action="store_true", help="put this checkout's game into the APK, so that the first start needs no connection")
    a = p.parse_args()
    key, kept = Key(a.key), a.key / "wrapper.json"
    if a.new_key:
        key.make()
        print(f"The key is in {a.key}. Keep a copy of this folder somewhere safe.")
        if not (a.apk or a.apks or a.repo):
            return
    print_ = key.fingerprint()
    if a.signer and a.signer.lower() != print_:
        raise SystemExit(f"This is another key: its certificate is {print_}, not {a.signer}. Installed apps would refuse the update.")
    known = json.loads(kept.read_text("utf-8")) if kept.exists() else {}
    known.update({k: v for k, v in (("repo", a.repo and str(pathlib.Path(a.repo).absolute())), ("url", a.url and address(a.url))) if v})
    print("Update channel: " + (a.server or "the releases on GitHub"))
    key.engine = a.engine[0] if a.engine else ENGINE
    engine, now = Engine(a.engine or [ENGINE]), clock()
    game = pack_game(now) if a.game else None
    if a.apks:
        a.apks.mkdir(parents=True, exist_ok=True)
        for name, abis in [(abi, [abi]) for abi in engine.abis] + ([("universal", engine.abis)] if len(engine.abis) > 1 else []):
            apk = a.apks / f"digital-world-{name}.apk"
            build(key, apk, now, a.server, engine, abis, game)
            print(f"{apk} ({apk.stat().st_size / 1e6:.1f} MB)")
    elif a.apk:
        build(key, a.apk, now, a.server, engine, engine.pick(a.abi), game)
        print(f"{a.apk} ({a.apk.stat().st_size / 1e6:.1f} MB)")
    elif known.get("repo") and known.get("url"):
        publish(key, pathlib.Path(known["repo"]), known["url"], now, a.server, engine, engine.pick(a.abi), game)
    else:
        raise SystemExit("The first time, --repo DIR and --url https://.../repo are needed, or --apk FILE")
    kept.write_text(json.dumps(known), "utf-8")


if __name__ == "__main__":
    main()
