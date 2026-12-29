#!/usr/bin/env python3
"""Checks the small Syncthing client (tools/syncthing) against the real Syncthing, both on this computer.

    python tests/syncthing.py SYNCTHING [vita]     its program, https://github.com/syncthing/syncthing/releases

vita: only the part of the launcher of the Vita, which also needs LuaJIT and takes some seconds; else both. Needs a C++ compiler and OpenSSL. Everything is made in a new folder under the one for temporary files and removed at the end.
"""
import json, os, pathlib, random, re, shutil, subprocess, sys, tempfile, time, urllib.request

HERE = pathlib.Path(__file__).resolve().parent.parent
FOLDER = "dgms-saves"
random.seed(1)


class Reference:
    """The real one. Talks to nobody but the client: no discovery outside, no relays, no updates."""

    def __init__(self, program, work):
        self.program, self.home, self.dir = program, work / "reference", work / "there"
        self.gui, self.port = random.randint(20000, 29999), random.randint(30000, 39999)
        self.env = dict(os.environ, STNOUPGRADE="1", STNODEFAULTFOLDER="1", HOME=str(work))
        self.run("generate", "--home", self.home)
        text = (self.home / "config.xml").read_text()
        self.key = re.search("<apikey>(.*?)</apikey>", text)[1]
        text = re.sub(r"(<gui[^>]*>.*?<address>)[^<]*", rf"\g<1>127.0.0.1:{self.gui}", text, flags=re.S)
        text = re.sub(r"<listenAddress>[^<]*</listenAddress>", f"<listenAddress>tcp://0.0.0.0:{self.port}</listenAddress>", text)
        for name, value in (("globalAnnounceEnabled", "false"), ("relaysEnabled", "false"), ("natEnabled", "false"), ("urAccepted", "-1"),
                            ("crashReportingEnabled", "false"), ("startBrowser", "false")):
            text = re.sub(f"<{name}>[^<]*<", f"<{name}>{value}<", text)
        (self.home / "config.xml").write_text(text)
        self.dir.mkdir()
        self.start()
        self.id = self.api("system/status")["myID"]

    def run(self, *args):
        subprocess.run([self.program, *map(str, args)], check=True, env=self.env, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)

    def start(self):
        self.log = open(self.home / "log.txt", "a")
        self.process = subprocess.Popen([self.program, "serve", "--no-browser", "--home", str(self.home)], env=self.env, stdout=self.log,
                                        stderr=self.log)
        until(lambda: self.api("system/ping"), "Syncthing did not start")

    def stop(self):
        self.process.terminate()
        self.process.wait(20)

    def api(self, path, data=None, method=None):
        request = urllib.request.Request(f"http://127.0.0.1:{self.gui}/rest/{path}", None if data is None else json.dumps(data).encode(),
                                         {"X-API-Key": self.key, "Content-Type": "application/json"}, method=method)
        try:
            with urllib.request.build_opener(urllib.request.ProxyHandler({})).open(request, timeout=5) as r:
                text = r.read()
                return json.loads(text) if text.strip() else True
        except urllib.error.HTTPError:
            raise
        except OSError:
            return None

    def add(self, device):
        self.api("config/devices", {"deviceID": device, "name": "client"}, "POST")

    def share(self, device):
        self.api("config/folders", {"id": FOLDER, "label": "Saves", "path": str(self.dir), "devices": [{"deviceID": self.id}, {"deviceID": device}],
                                    "fsWatcherDelayS": 1, "rescanIntervalS": 3600}, "POST")

    def scan(self):
        self.api(f"db/scan?folder={FOLDER}", {}, "POST")


def until(ask, wrong, seconds=30):
    end = time.time() + seconds
    while time.time() < end:
        got = ask()
        if got:
            return got
        time.sleep(0.1)
    raise AssertionError(wrong)


class Ours:
    def __init__(self, program, work, name, reference):
        self.program, self.home, self.dir, self.reference = program, work / name, work / (name + "-files"), reference
        self.id = self.call("id").strip()

    def call(self, *args):
        r = subprocess.run([self.program, str(self.home), *args], capture_output=True, text=True, timeout=60,
                           env=dict(os.environ, DGMS_STILL="8000"))
        assert "ERROR: AddressSanitizer" not in r.stderr and "runtime error" not in r.stderr, r.stderr
        return r.stdout

    def args(self, *more, id=None):
        return ["run", id or self.reference.id, f"127.0.0.1:{self.reference.port}", FOLDER, str(self.dir), *more]

    def once(self, want="done", **more):
        out = self.call(*self.args("once", **more))
        assert out.splitlines()[-1].startswith("= " + want), out
        return out


def files(folder):
    return {f.name: f.read_bytes() for f in folder.iterdir() if f.is_file() and not f.name.startswith(".")}


def main(program):
    work = pathlib.Path(tempfile.mkdtemp(prefix="dgms-syncthing-"))
    client = work / "dgms-sync"
    subprocess.run([os.environ.get("CXX", "c++"), "-std=c++11", "-O1", "-g", "-Wall", "-Wextra", "-fsanitize=address,undefined",
                    *map(str, sorted((HERE / "tools/syncthing").glob("*.cpp"))), "-lssl", "-lcrypto", "-o", str(client)], check=True)
    there = None
    running = None
    done = 0

    def ok(text):
        nonlocal done
        done += 1
        print("ok", text)

    try:
        there = Reference(program, work)
        a = Ours(client, work, "a", there)
        same = lambda: files(there.dir) == files(a.dir)

        a.once("stranger")
        assert a.id in there.api("cluster/pending/devices"), "Syncthing does not offer the new device"
        ok("a new device is offered in Syncthing")
        there.add(a.id)
        a.once("unshared")
        ok("a folder that is not shared is told")
        a.once("wrong", id=Ours(client, work, "x", there).id)
        ok("another device than the one that is meant")

        # Syncthing does not send a list of nothing: the first time, both are mostly empty
        there.share(a.id)
        until(lambda: there.api(f"db/status?folder={FOLDER}").get("state") == "idle", "the folder is not read")
        start = time.time()
        a.once()
        assert time.time() - start < 10, "it waits for a list that never comes"
        (a.dir / "first.dwsave").write_bytes(b"the first one")
        a.once()
        until(same, "the first file")
        (a.dir / "first.dwsave").unlink()
        a.once()
        until(same, "the first file goes")
        ok("two empty folders")

        # Both ways at the first meeting; sizes around the ends of blocks
        (there.dir / "pc.json").write_text('{"saves": 1}')
        for size in (0, 1, 131071, 131072, 131073, 3000000):
            (there.dir / f"there-{size}.dwsave").write_bytes(random.randbytes(size))
            (a.dir / f"here-{size}.dwsave").write_bytes(random.randbytes(size))
        (there.dir / "text.txt").write_text("the same line again\n" * 20000)
        (there.dir / "größe ö.txt").write_text("names")
        there.scan()
        a.once()
        until(same, "the first meeting")
        assert len(files(a.dir)) == 15, files(a.dir).keys()
        ok("files of both sides")
        out = a.once()
        assert "got" not in out
        ok("nothing to do the second time")

        (a.dir / "here-1.dwsave").write_bytes(b"changed here")
        (there.dir / "pc.json").write_text('{"saves": 2}')
        there.scan()
        a.once()
        until(same, "changes")
        assert files(a.dir)["here-1.dwsave"] == b"changed here" and b"2" in files(a.dir)["pc.json"]
        ok("changes of both sides")

        (a.dir / "here-0.dwsave").unlink()
        (there.dir / "there-0.dwsave").unlink()
        there.scan()
        a.once()
        until(same, "deleting")
        assert not {"here-0.dwsave", "there-0.dwsave"} & set(files(a.dir))
        (a.dir / "here-0.dwsave").write_bytes(b"again")
        a.once()
        until(same, "back again")
        ok("deleted on both sides, and one made anew")

        # The same file changed on both sides: the later one stays, the other becomes a copy, in both folders
        for first, second in ((there.dir, a.dir), (a.dir, there.dir)):
            (first / "text.txt").write_text(f"early {first.name}")
            os.utime(first / "text.txt", (time.time() - 100,) * 2)
            (second / "text.txt").write_text(f"late {second.name}")
            there.scan()
            a.once()
            until(lambda: same() and files(a.dir)["text.txt"].decode() == f"late {second.name}", "a conflict")
            assert f"early {first.name}".encode() in [v for k, v in files(a.dir).items() if ".sync-conflict-" in k], files(a.dir).keys()
            a.once()
        ok("a file changed on both sides, either way round")

        # Changed there, deleted here at the same time, and the other way round: the change stays
        (there.dir / "there-1.dwsave").write_bytes(b"still needed")
        there.scan()
        (a.dir / "there-1.dwsave").unlink()
        a.once()
        until(lambda: same() and files(a.dir).get("there-1.dwsave") == b"still needed", "changed there, deleted here")
        (a.dir / "there-1.dwsave").write_bytes(b"needed here")
        (there.dir / "there-1.dwsave").unlink()
        there.scan()
        a.once()
        until(lambda: b"needed here" in files(a.dir).values() and same(), "deleted there, changed here")
        ok("deleted on one side and changed on the other")

        # A card that is missing must not delete everything everywhere
        before = files(there.dir)
        shutil.move(a.dir, work / "away")
        a.dir.mkdir()
        a.once("failed")
        a.dir.rmdir()
        shutil.move(work / "away", a.dir)
        a.once()
        assert files(there.dir) == before and same()
        ok("an empty folder in place of ours deletes nothing")

        # The list of files is lost, but not the key: nothing gets lost, and what is changed next counts
        (a.home / "files.txt").unlink()
        a.once()
        assert files(there.dir) == before and same(), set(files(a.dir)) ^ set(before)
        (a.dir / "here-1.dwsave").write_bytes(b"after the list was lost")
        a.once()
        until(lambda: same() and files(there.dir)["here-1.dwsave"] == b"after the list was lost", "after the list was lost")
        ok("the list of files was lost")

        # The console went off after the old file was removed and before the new one had its name
        (a.dir / "pc.json").rename(a.dir / ".syncthing.pc.json.new")
        (a.dir / ".syncthing.live.tmp").write_bytes(b"half")
        before = files(there.dir)
        a.once()
        assert files(there.dir) == before and same() and not (a.dir / ".syncthing.live.tmp").exists()
        ok("off in the middle of replacing a file")

        # What does not belong here stays there
        (there.dir / "sub").mkdir()
        (there.dir / "sub/deep.txt").write_text("deep")
        (there.dir / ".hidden").write_text("hidden")
        there.scan()
        a.once()
        assert not (a.dir / "sub").exists() and not (a.dir / ".hidden").exists()
        ok("folders and hidden files are left alone")

        # Syncthing does not take a file: it says nothing, and we must not wait for ever
        there.api(f"config/folders/{FOLDER}", {"type": "sendonly"}, "PATCH")
        (a.dir / "unwanted.txt").write_text("not taken there")
        a.once("stuck")
        there.api(f"config/folders/{FOLDER}", {"type": "sendreceive"}, "PATCH")
        (a.dir / "unwanted.txt").unlink()
        a.once()
        until(same, "after it was stuck")
        ok("a folder there that takes nothing")

        # Staying connected, and Syncthing ending meanwhile
        log = open(work / "running.txt", "w")
        running = subprocess.Popen([client, a.home, *a.args()], stdout=log, stderr=log)
        until(lambda: there.api("system/connections")["connections"][a.id]["connected"], "not connected")
        (there.dir / "live.txt").write_text("from there")
        until(lambda: (a.dir / "live.txt").exists(), "live from there")
        (a.dir / "live2.txt").write_text("from here")
        until(lambda: (there.dir / "live2.txt").exists(), "live from here")
        need = lambda: [f["name"] for f in there.api(f"db/remoteneed?folder={FOLDER}&device={a.id}")["files"]]
        until(lambda: sorted(need()) == [".hidden", "sub", "sub/deep.txt"], "Syncthing thinks that something else is missing here")
        ok("changes while connected")
        there.stop()
        running.wait(20)
        assert "= offline" in (work / "running.txt").read_text()
        assert "Sanitizer" not in (work / "running.txt").read_text()
        there.start()
        a.once()
        assert same()
        ok("Syncthing ends and comes back")

        # A second device: what one brings, the other gets through Syncthing
        b = Ours(client, work, "b", there)
        there.add(b.id)
        there.api(f"config/folders/{FOLDER}", {"devices": [{"deviceID": d} for d in (there.id, a.id, b.id)]}, "PATCH")
        time.sleep(1)
        b.once()
        assert files(b.dir) == files(a.dir)
        (b.dir / "vita-7f3a-1.dwsave").write_bytes(random.randbytes(15000))
        b.once()
        a.once()
        assert files(b.dir) == files(a.dir)
        ok("two devices through one Syncthing")
        print(f"{done} checks, all fine")
    finally:
        if running and running.poll() is None:
            running.kill()
        if there:
            if sys.exc_info()[0]:
                print(json.dumps(there.api(f"db/remoteneed?folder={FOLDER}&device={a.id}"))[:1500])
                print((there.home / "log.txt").read_text()[-3000:])
            there.stop()
        shutil.rmtree(work)


def vita(program):
    """The same through src/syncvita.lua and tools/vita/sync.cpp, as the launcher of the Vita does it"""
    work = pathlib.Path(tempfile.mkdtemp(prefix="dgms-syncvita-"))
    there = None
    try:
        library = work / "dgmssync.so"
        flags = subprocess.run(["pkg-config", "--cflags", "luajit"], capture_output=True, text=True, check=True).stdout.split()
        subprocess.run([os.environ.get("CXX", "c++"), "-std=c++11", "-O1", "-Wall", "-shared", "-fPIC", *flags,
                        *(str(HERE / "tools" / f) for f in ("vita/sync.cpp", "syncthing/client.cpp", "syncthing/wire.cpp")),
                        "-lssl", "-lcrypto", "-lpthread", "-o", str(library)], check=True)
        there = Reference(program, work)

        def lua(step):
            r = subprocess.run(["luajit", "tests/syncvita.lua", library, work / "vita", step, there.id, str(there.port)], cwd=HERE,
                               capture_output=True, text=True, timeout=60)
            assert r.returncode == 0, r.stdout + r.stderr
            return r.stdout

        own = lua("first").split()[-1]
        there.add(own)
        there.share(own)
        until(lambda: there.api(f"db/status?folder={FOLDER}").get("state") == "idle", "the folder is not read")
        lua("second") # nothing on either side, as at the first time
        assert sorted(f.split(".")[-1] for f in files(there.dir)) == ["dwsave", "dwsync"], files(there.dir).keys()
        (there.dir / "live.txt").write_text("from there")
        there.scan()
        lua("third")
        names = sorted(f.split(".")[-1] for f in files(there.dir))
        assert names == ["dwsave", "dwsync", "txt"], files(there.dir).keys()
        print("ok the launcher of the Vita")
    finally:
        if there:
            there.stop()
        shutil.rmtree(work)


if __name__ == "__main__":
    if len(sys.argv) < 2 or sys.argv[2:] not in ([], ["vita"]):
        sys.exit(__doc__)
    if shutil.which("luajit"):
        vita(os.path.abspath(sys.argv[1]))
    if len(sys.argv) == 2:
        main(os.path.abspath(sys.argv[1]))
