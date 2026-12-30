# atlas.py PACK/area...: the textures of the simplest level of an area become a few large ones. Far away parts then need no
# texture of their own, which spares a small device most of the changes in a frame. Run it after mend.py, and only once.
# It pays only for areas of many parts: the large texture is in memory as a whole. If one is not enough, the textures of
# the parts with the fewest triangles, such as open water, are halved until it is.
#   lowest_atlas_<n>.jpg and .dds    each texture lies in a square at a multiple of its own size, so mipmaps do not mix them
import os
import re
import sys
import numpy as np
from PIL import Image
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bc1

BYTES, LARGEST = 20, 2048


def places(sides):
    """largest first into squares of LARGEST: [(atlas, x, y)] in the order of sides, and the size of each atlas"""
    out, atlas, used = [None] * len(sides), 0, 0
    for i in sorted(range(len(sides)), key=lambda i: -sides[i]):
        cells = (sides[i] // 64) ** 2
        if used + cells > (LARGEST // 64) ** 2: atlas, used = atlas + 1, 0
        # along a Z curve: what comes in falling size is aligned to it by itself
        x = sum((used >> 2 * b & 1) << b for b in range(8)); y = sum((used >> 2 * b + 1 & 1) << b for b in range(8))
        out[i] = atlas, x * 64, y * 64; used += cells
    size = [[64, 64] for _ in range(atlas + 1)]
    for (a, x, y), s in zip(out, sides):
        for k, v in enumerate((x + s, y + s)):
            while size[a][k] < v: size[a][k] *= 2
    return out, size


def main(area):
    path = area + "/area.lua"; text = open(path, encoding="utf8", newline="").read()
    if "lowest_atlas_" in text: raise SystemExit(area + ": was done before")
    row = re.compile(r'^ *\{ file = "(lowest_\d+\.bin)", texture = "(lowest_\d+)\.jpg", vertices = (\d+).*$', re.M)
    rows = list(row.finditer(text)); names = list(dict.fromkeys(m[2] for m in rows)); before = len(names)
    if before < 2: print(area + ": nothing to join"); return
    pictures = [np.asarray(Image.open(f"{area}/{n}.jpg").convert("RGB")) for n in names]; sides = [p.shape[0] for p in pictures]
    if any(p.shape[0] != p.shape[1] or p.shape[0] % 64 or p.shape[0] & p.shape[0] - 1 for p in pictures): raise SystemExit(area + ": only squares of 64, 128, ...")
    faces = [sum(int(re.search(r"corners = (\d+)", m[0])[1]) for m in rows if m[2] == n) for n in names]
    for i in sorted(range(len(names)), key=lambda i: faces[i]):
        if sum(s * s for s in sides) <= LARGEST ** 2: break
        if sides[i] >= 128:
            sides[i] //= 2; pictures[i] = np.asarray(Image.fromarray(pictures[i]).resize((sides[i], sides[i]), Image.BOX))
    where, size = places(sides); where = dict(zip(names, where)); sheets = [np.zeros((h, w, 3), np.uint8) for w, h in size]
    for n, p in zip(names, pictures): a, x, y = where[n]; sheets[a][y:y + len(p), x:x + len(p)] = p
    for k, s in enumerate(sheets, 1):
        Image.fromarray(s).save(f"{area}/lowest_atlas_{k}.jpg", quality=92); bc1.write(s, f"{area}/lowest_atlas_{k}.dds")
    for m in rows:
        file = f"{area}/{m[1]}"; data = open(file, "rb").read(); n = int(m[3]); a, x, y = where[m[2]]; side = sides[names.index(m[2])]
        v = np.frombuffer(data[:n * BYTES], np.uint8).reshape(n, BYTES).copy(); uv = v[:, 12:16].copy().view("<u2").astype(float) / 65535
        v[:, 12:16] = np.round((uv * side + (x, y)) / size[a] * 65535).astype("<u2").view(np.uint8)
        open(file, "wb").write(v.tobytes() + data[n * BYTES:])
    def renamed(m):
        return re.sub(r'compressed = "[^"]*"', f'compressed = "lowest_atlas_{where[m[2]][0] + 1}.dds"', m[0].replace(f'"{m[2]}.jpg"', f'"lowest_atlas_{where[m[2]][0] + 1}.jpg"'))
    text = row.sub(renamed, text); open(path, "w", encoding="utf8", newline="").write(text)
    for n in names:
        for end in (".jpg", ".dds"):
            if f'"{n}{end}"' not in text and os.path.exists(f"{area}/{n}{end}"): os.remove(f"{area}/{n}{end}")
    print(f"{area}: {before} textures in {len(sheets)}, {size}", flush=True)


if __name__ == "__main__":
    for a in sys.argv[1:]: main(a.rstrip("/\\"))
