#!/usr/bin/env python3
"""Builds the PS Vita app: a .vpk with the engine, the game and the bubble of the home screen.

    python tools/vita/package.py                         -> build/vita/digital-world.vpk
    python tools/vita/package.py --server https://my.server/game      the address it asks for newer versions, remembered
    python tools/vita/package.py --engine eboot.bin --to X:\\vita\\digital-world.vpk

Like the Android app it starts with the loader (tools/android/loader), which fetches newer versions from that server, see tools/release.py. The
version packed here comes along, so it also starts without a server. Without --server it takes the address of the Android app, if there is one.

Needs only Python, and build/vita/eboot.bin, which tools/vita/engine.sh makes. Install the .vpk with VitaShell. The console has to run
homebrew and to have Sony's shader compiler at ur0:/data/libshacccg.suprx, as every app with vitaGL.
"""
import argparse, datetime, hashlib, json, pathlib, struct, sys, zipfile

ROOT = pathlib.Path(__file__).resolve().parent.parent.parent
sys.path.insert(0, str(ROOT / "tools"))
from release import pack, pack_game

HERE = pathlib.Path(__file__).resolve().parent
OUT = ROOT / "build" / "vita"
LOADER = ROOT / "tools" / "android" / "loader"
KEPT = [OUT / "server.json", pathlib.Path.home() / ".digital-world-android" / "wrapper.json"]   # where a server may be remembered
TITLE_ID, NAME = "DGWD00001", "Digital World"                # the id is the app: another one would be a second bubble
MORE_MEMORY = 12                                             # ATTRIBUTE2: 109 MB more than an app gets otherwise


def sfo(values):
    """param.sfo, what the console knows of the app. values: name -> text (with the size of its field) or number."""
    keys, data, table = b"", b"", b""
    for name in sorted(values):
        v = values[name]
        if isinstance(v, int):
            kind, raw, room = 0x0404, struct.pack("<I", v), 4
        else:
            text, room = v
            kind, raw = 0x0204, text.encode() + b"\0"
        table += struct.pack("<HHIII", len(keys), kind, len(raw), room, len(data))
        keys += name.encode() + b"\0"
        data += raw.ljust(room, b"\0")
    keys += bytes(-len(keys) % 4)
    start = 20 + len(table)
    return struct.pack("<4sIIII", b"\0PSF", 0x101, start, start + len(keys), len(values)) + table + keys + data


def param(code):
    # APP_VER has to be NN.NN. The version of the game itself stands in the launcher.
    return sfo({"APP_VER": ("01.00", 8), "ATTRIBUTE": 0x8000, "ATTRIBUTE2": MORE_MEMORY, "ATTRIBUTE_MINOR": 0x10, "BOOT_FILE": ("", 32),
                "CATEGORY": ("gd", 4), "CONTENT_ID": ("", 48), "EBOOT_APP_MEMSIZE": 0, "EBOOT_ATTRIBUTE": 0, "EBOOT_PHY_MEMSIZE": 0,
                "LAREA_TYPE": 0, "NP_COMMUNICATION_ID": ("", 16), "PSP2_DISP_VER": ("00.000", 8), "PSP2_SYSTEM_VER": 0, "STITLE": (NAME, 52),
                "TITLE": (NAME, 128), "TITLE_ID": (TITLE_ID, 12), "VERSION": ("01.00", 8)})


def certificates():
    """Whom https trusts: Mozilla's list, which comes with Python's pip."""
    try:
        from pip._vendor import certifi
    except ImportError:
        import certifi
    return pathlib.Path(certifi.where()).read_bytes()


def loader(server, now):
    game, code, name = pack_game(now)
    more = {"game.zip": game, "loader/bundled.lua": f'return {{ code = {code}, name = "{name}", sum = "{hashlib.sha256(game).hexdigest()}" }}\n'.encode()}
    if server:
        more["loader/address.lua"] = f"return {json.dumps(server)}\n".encode()
    return pack(LOADER, ["main.lua", "conf.lua", "loader"], more), code, name


def build(engine, target, server):
    if not engine.exists():
        raise SystemExit(f"{engine} is missing: make it with tools/vita/engine.sh")
    game, code, name = loader(server, datetime.datetime.now(datetime.timezone.utc))
    files = {"sce_sys/param.sfo": param(code), "eboot.bin": engine.read_bytes(), "game.love": game, "cacert.pem": certificates()}
    for f in sorted((HERE / "sce_sys").rglob("*")):
        if f.is_file():
            files[f.relative_to(HERE).as_posix()] = f.read_bytes()
    target.parent.mkdir(parents=True, exist_ok=True)
    with zipfile.ZipFile(target, "w", zipfile.ZIP_DEFLATED) as z:
        for path, data in files.items():
            z.writestr(zipfile.ZipInfo(path, (2000, 1, 1, 0, 0, 0)), data, zipfile.ZIP_DEFLATED)
    return name


def main():
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument("--engine", type=pathlib.Path, default=OUT / "eboot.bin")
    p.add_argument("--to", type=pathlib.Path, default=OUT / "digital-world.vpk")
    p.add_argument("--server", help="address of the folder that tools/release.py fills")
    a = p.parse_args()
    server = a.server or next((json.loads(k.read_text("utf-8")).get("server") for k in KEPT if k.exists()), None)
    print(f"{a.to}: version {build(a.engine, a.to, server)}, {a.to.stat().st_size / 1e6:.1f} MB, " + ("asks a server" if server else "without a server"))
    if a.server:
        KEPT[0].parent.mkdir(parents=True, exist_ok=True)
        KEPT[0].write_text(json.dumps({"server": server}), "utf-8")


if __name__ == "__main__":
    main()
