#!/usr/bin/env python3
"""Builds the PS Vita app: a .vpk with the engine, the game and the bubble of the home screen.

    python tools/vita/package.py                         -> build/vita/digital-world.vpk
    python tools/vita/package.py --server https://my.server/game      another update channel than the releases on GitHub
    python tools/vita/package.py --engine eboot.bin --to X:\\vita\\digital-world.vpk

Like the Android app it starts with the loader (tools/android/loader), which fetches newer versions from the update channel, see
tools/release.py. The version packed here comes along, so it also starts without a connection. The player can change the channel in the launcher.

Needs only Python, and build/vita/eboot.bin, which tools/vita/engine.sh makes. Install the .vpk with VitaShell. The console has to run
homebrew and to have Sony's shader compiler at ur0:/data/libshacccg.suprx, as every app with vitaGL.
"""
import argparse, datetime, pathlib, re, ssl, struct, sys, zipfile

ROOT = pathlib.Path(__file__).resolve().parent.parent.parent
sys.path.insert(0, str(ROOT / "tools"))
from release import loader, pack_game

HERE = pathlib.Path(__file__).resolve().parent
OUT = ROOT / "build" / "vita"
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
    """Whom https trusts: Mozilla's list, which comes with Python's pip, in the form that https.cpp reads."""
    try:
        from pip._vendor import certifi
    except ImportError:
        import certifi
    out = b""
    for pem in re.findall(r"-----BEGIN CERTIFICATE-----.*?-----END CERTIFICATE-----", pathlib.Path(certifi.where()).read_text("utf-8"), re.S):
        der = ssl.PEM_cert_to_DER_cert(pem)
        name = subject(der)
        out += struct.pack("<II", len(name), len(der)) + name + der
    return out


def subject(der):
    """The field with the name of its owner out of a certificate."""
    def field(at):
        """Where the content of the field at `at` begins, and where the next field does."""
        n, start = der[at + 1], at + 2
        if n > 127:
            start += n - 128
            n = int.from_bytes(der[at + 2:start], "big")
        return start, start + n
    at = field(field(0)[0])[0]
    for _ in range(5 if der[at] == 0xA0 else 4):            # version (may be missing), number, signature, issuer, time
        at = field(at)[1]
    return der[at:field(at)[1]]


def build(engine, target, server):
    if not engine.exists():
        raise SystemExit(f"{engine} is missing: make it with tools/vita/engine.sh")
    game = _, code, name = pack_game(datetime.datetime.now(datetime.timezone.utc))
    files = {"sce_sys/param.sfo": param(code), "eboot.bin": engine.read_bytes(), "game.love": loader(server, game), "roots.bin": certificates()}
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
    p.add_argument("--server", help="another update channel, the folder that tools/release.py fills")
    a = p.parse_args()
    print(f"{a.to}: version {build(a.engine, a.to, a.server)}, {a.to.stat().st_size / 1e6:.1f} MB, " + "asks " + (a.server or "the releases on GitHub"))


if __name__ == "__main__":
    main()
