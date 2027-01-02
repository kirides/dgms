# package.py PACK DEVICE OUT.zip: the pack for one kind of device, without the files it does not need. PACK has been through lods.py
#   python tools/places3d/package.py world_ds phone world_ds_3d_phone.zip
#   pc      high, medium and low with the light of the finest one, and "very low"
#   phone   the same with compressed textures (ETC1), and "high" with those of medium: they would be larger than a pack may be (2 GB)
#   vita    low, lowest and "very low", as they were baked for themselves: fewer triangles
import os
import re
import shutil
import subprocess
import sys
import tempfile

HERE = os.path.dirname(os.path.abspath(__file__))


def area(path, device):
    text = open(path + "/area.lua", encoding="utf8").read()
    if not re.search(r"^  finest = ", text, re.M): sys.exit(f"{path}: run lods.py first")
    for level in ("finest", "sight") if device == "vita" else ("low", "lowest"):
        text = re.sub(r"^  %s = \{\n.*?^  \},\n" % level, "", text, flags=re.M | re.S)
    if device == "pc": text = re.sub(r', compressed = "[^"]*"', "", text)
    if device == "phone":
        def row(m):
            t = re.search(r'texture = "([^"]+)\.jpg"', m[0])
            if t and os.path.exists(f"{path}/{t[1]}_half.jpg"): return row(re.match(".*", m[0].replace(t[0], f'texture = "{t[1]}_half.jpg"')))
            return m[0] if not t or "compressed" in m[0] else m[0].replace(t[0], f'{t[0]}, compressed = "{t[1]}.dds"')
        text = re.sub(r"^ +\{ file = .*$", row, text, flags=re.M)
        for name in set(re.findall(r'compressed = "([^"]+)"', text)): open(f"{path}/{name}", "ab").close()  # etc1.py makes one for each .dds
    open(path + "/area.lua", "w", encoding="utf8", newline="\n").write(text); named = set(re.findall(r'"([^"\n]+)"', text))
    for f in os.listdir(path):
        if re.match(r"(finest|high|medium|low|lowest|plain|plainer|shared|sight)_", f) and f not in named: os.remove(f"{path}/{f}")


if __name__ == "__main__":
    pack, device, out = sys.argv[1:]
    if device not in ("pc", "phone", "vita"): sys.exit("pc, phone or vita")
    with tempfile.TemporaryDirectory(dir=os.path.dirname(os.path.abspath(out))) as top:
        d = f"{top}/{os.path.basename(os.path.abspath(pack))}"; shutil.copytree(pack, d)
        areas = [f"{d}/{a}" for a in os.listdir(d) if os.path.exists(f"{d}/{a}/area.lua")]
        for a in areas: area(a, device)
        if device == "phone": subprocess.run([sys.executable, HERE + "/etc1.py", *areas], check=True)
        subprocess.run([sys.executable, HERE + "/../packmod.py", d, "--to", out], check=True)
