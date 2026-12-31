#!/usr/bin/env python3
"""The native engine as an app for Android, beside the usual one: it has another id, so another save folder, and never touches the saves of that one.

    python native/android/apk.py --shell engine.apk --build BUILD --strip llvm-strip --signer apksigner.jar --key FOLDER --out native.apk

It is the app of LOVE (--shell, which tools/android/engine.sh makes, for its Java part and icons) with this engine as its library (--build, the CMake
build for Android, see docs/native.md) and the game of this checkout in it, only files that git knows. --key: a folder with key.p12 and
password.txt, as wrapper.py --new-key makes it; the next version has to be signed with the same, or Android does not take it as an update.
"""
import argparse, hashlib, pathlib, subprocess, sys, tempfile, zipfile

ROOT = pathlib.Path(__file__).resolve().parent.parent.parent
sys.path[:0] = [str(ROOT / "tools"), str(ROOT / "tools" / "android")]
import wrapper
from release import GAME, clock, version

OLD_ID, OLD_NAME = "io.github.kirides.digitalworld", "Digital World"
STUBS = ["libliblove.so", "libopenal.so", "libluajit.so", "liboboe.so"]     # the Java part loads them, the engine needs none


def pack(name):
    """The files of the game in one, as unpackGame() in main.cpp reads it."""
    files = subprocess.run(["git", "-C", str(ROOT), "ls-files", "-z", *GAME], capture_output=True, check=True).stdout.decode().split("\0")
    out = []
    for f in sorted(filter(None, files)):
        if f.lower().endswith((".nds", ".sav", ".dsv")):
            raise SystemExit(f"{f} is a game file and must not go into the app")
        data = (ROOT / f).read_bytes()
        out.append(f"{f}\n{len(data)}\n".encode() + data)
    out.append(f"version.txt\n{len(name)}\n{name}".encode())
    body = b"".join(out)
    return f"{name} {hashlib.sha256(body).hexdigest()}\n".encode() + body


def renamed(data, old, new):
    if len(old) != len(new):
        raise SystemExit(f"{new!r} must have as many letters as {old!r}")
    for coding in ("utf-8", "utf-16-le"):
        data[:] = data.replace(old.encode(coding), new.encode(coding))


def main():
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    for name in ("shell", "build", "strip", "signer", "key", "out"):
        p.add_argument("--" + name, type=pathlib.Path, required=True)
    p.add_argument("--abi", default="armeabi-v7a")
    p.add_argument("--alias", default=wrapper.ALIAS)
    p.add_argument("--id", default="io.github.kirides.digitalnativ")
    p.add_argument("--name", default="DigitalNative")
    a = p.parse_args()
    code, name = version(clock())
    shell, lib = zipfile.ZipFile(a.shell), f"lib/{a.abi}/"
    manifest = bytearray(shell.read("AndroidManifest.xml"))
    renamed(manifest, OLD_ID, a.id)
    renamed(manifest, OLD_NAME, a.name)
    manifest = wrapper.Manifest(manifest)
    manifest.set_version(code, name)
    with tempfile.TemporaryDirectory() as t:
        t = pathlib.Path(t)
        swap = {"AndroidManifest.xml": bytes(manifest.data)}
        for file, names in {"libdgms.so": ["liblove.so"], "libdgms_stub.so": STUBS}.items():
            subprocess.run([a.strip, "--strip-unneeded", "-o", t / file, a.build / file], check=True)
            swap.update({lib + n: (t / file).read_bytes() for n in names})
        with zipfile.ZipFile(t / "raw.apk", "w") as out:
            for i in shell.infolist():
                n = i.filename
                if n.startswith("META-INF/") and n.endswith((".MF", ".SF", ".RSA")) or "lib-dgms" in n or n == "assets/game.love":
                    continue
                if n.startswith("lib/") and not n.startswith(lib):
                    continue
                wrapper.put(out, n, swap.get(n) or shell.read(i), i.compress_type == zipfile.ZIP_STORED)
            wrapper.put(out, "assets/game.pack", pack(name), False)
        wrapper.java("java", "-jar", a.signer, "sign", "--ks", a.key / "key.p12", "--ks-key-alias", a.alias, "--ks-pass", f"file:{a.key / 'password.txt'}",
                     "--v4-signing-enabled", "false", "--in", t / "raw.apk", "--out", a.out)
    print(a.out, a.out.stat().st_size, a.id, name)


if __name__ == "__main__":
    main()
