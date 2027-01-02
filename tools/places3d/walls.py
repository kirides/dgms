# walls.py PACK/area...: what is in the way of the camera behind the player, from the simplest meshes: walls.bin, see
# src/solid.lua. "hang=50": things whose middle is so many px above the ground count as well, like the shelves of a small room. The game then reads what is around the player instead of whole meshes. Run it last.
#   int16 first column, first row, columns, rows; uint32 for every cell and one more: the first triangle of it
#   20 bytes a triangle: int16 x, y, height in space of its corners, 4 to a px; uint16 its part. The highest ones first
import sys
import re
import numpy as np

CELL, BYTES = 64, 20
HOUSE = 150  # as in pieces.py
SPACE = (1, 2, 2 / 3 ** .5)  # as in pieces.py


def cells(t):
    """the cells of the ground that a triangle is above, and not only the box around it"""
    lo, hi = np.floor(t[:, :2].min(0) / CELL).astype(int), np.floor(t[:, :2].max(0) / CELL).astype(int)
    if (hi - lo).max() < 1: return [tuple(lo)]
    q, j = np.meshgrid(np.arange(lo[0], hi[0] + 1), np.arange(lo[1], hi[1] + 1)); c = np.stack([q.ravel(), j.ravel()], 1); keep = np.ones(len(c), bool)
    corner = (c[:, None] + np.array([[0, 0], [1, 0], [0, 1], [1, 1]])) * CELL
    for k in range(3):
        a, b = t[k, :2], t[(k + 1) % 3, :2]; way = np.array([a[1] - b[1], b[0] - a[0]]); of = t[:, :2] @ way; at = corner @ way
        keep &= (at.max(1) >= of.min() - 1e-3) & (at.min(1) <= of.max() + 1e-3)
    return [tuple(x) for x in c[keep]]


def main(area, hang=None):
    path = area + "/area.lua"; text = open(path, encoding="utf8", newline="").read(); found = {}
    for m in re.finditer(r'^ *\{ file = "lowest_\d+\.bin".*$', text, flags=re.M): found[len(found) + 1] = m[0]
    if not found: raise SystemExit(area + ": no simplest meshes")
    all, where = [], {}
    for part, line in found.items():
        if re.search(r"\bsprite = ", line): continue
        n = int(re.search(r"vertices = (\d+)", line)[1]); data = open(f"{area}/{re.search(r'file = .([^\"]+)', line)[1]}", "rb").read()
        p = np.frombuffer(data[:n * BYTES], np.uint8).reshape(n, BYTES)[:, :12].copy().view("<f4") * SPACE
        t = p[np.frombuffer(data[n * BYTES:], "<u2").reshape(-1, 3)]
        if "lit = true" in line:  # of the things only houses are walls: what may be left out comes first, see pieces.py
            things = re.search(r"things = (\d+)", line)
            if not things: continue
            pieces = np.array(re.search(r"pieces = \{([^}]*)", line)[1].split(","), int).reshape(-1, 5); to = np.cumsum(pieces[:, 0]) // 3
            t = np.concatenate([t[:0]] + [t[b - k[0] // 3:b] for n, (k, b) in enumerate(zip(pieces, to)) if n >= int(things[1]) and k[4] > HOUSE / 2 or hang is not None and k[3] >= hang])
        t = np.round(t * 4) / 4
        flat = np.linalg.norm(np.cross(t[:, 1] - t[:, 0], t[:, 2] - t[:, 0]), axis=1) < 1e-3
        # nobody gets near mountains at the horizon
        for x in t[~flat & (abs(t).reshape(-1, 9).max(1) < 8191)]:
            for c in cells(x): where.setdefault(c, []).append(len(all))
            all.append((x, part))
    keys = np.array(list(where)); lo = keys.min(0); size = keys.max(0) - lo + 1; first, out = [0], []
    for j in range(size[1]):
        for q in range(size[0]):
            for k in sorted(where.get((q + lo[0], j + lo[1]), []), key=lambda k: -all[k][0][:, 2].max()):
                x, part = all[k]; v = (x * 4).astype(int)
                out.append(v.astype("<i2").tobytes() + int(part).to_bytes(2, "little"))
            first.append(len(out))
    open(area + "/walls.bin", "wb").write(np.array([*lo, *size], "<i2").tobytes() + np.array(first, "<u4").tobytes() + b"".join(out))
    text = re.sub(r'^  walls = .*\r?\n', "", text, flags=re.M); at = re.search(r"^  heights = ", text, flags=re.M).start()
    open(path, "w", encoding="utf8", newline="").write(text[:at] + '  walls = "walls.bin",\n' + text[at:])
    print(f"{area}: {len(all)} triangles, {len(out)} in {size[0] * size[1]} cells", flush=True)


if __name__ == "__main__":
    high = next((int(a[5:]) for a in sys.argv[1:] if a.startswith("hang=")), None)
    for a in sys.argv[1:]:
        if not a.startswith("hang="): main(a.rstrip("/\\"), high)
