# pieces.py PACK/area...: puts the triangles of every part in an order in which neighbours follow each other, and writes into
# area.lua where each piece of them is. The game then draws only the pieces that can be seen. Run it again after an export.
import sys
import re
import numpy as np

SIZE = {"high": 1024, "medium": 768, "low": 384, "lowest": 256, "plain": 512, "plainer": 256}  # triangles of a piece, at most
BYTES = 20
SPACE = (1, 2, 2 / 3 ** .5)  # px of a vertex -> px in space, see from() in src/land.lua


def split(middle, extent, size):
    """the triangles in the new order, and how many there are in each piece"""
    order, counts = [], []
    def halve(which):
        if len(which) <= size:
            order.append(which); counts.append(len(which)); return
        c = middle[which]; axis = np.argmax(c.max(0) - c.min(0)); way = np.argsort(c[:, axis], kind="stable"); half = len(which) // 2
        halve(which[way[:half]]); halve(which[way[half:]])
    # a few large ones would make the pieces they are in as large
    large = extent > 24 * 16
    for some in (np.nonzero(large)[0], np.nonzero(~large)[0]):
        if len(some): halve(some)
    return np.concatenate(order), counts


def fifo(t, room=16):  # neighbours soon after each other: the GPU still has their corners
    near = {}
    for k, tri in enumerate(t):
        for v in tri: near.setdefault(v, []).append(k)
    left = set(range(len(t))); held = []; out = []; first = 0
    while left:
        best = max((k for v in held for k in near[v] if k in left), key=lambda k: sum(v in held for v in t[k]), default=None)
        if best is None:
            while first not in left: first += 1
            best = first
        left.discard(best); out.append(best)
        for v in t[best]:
            if v not in held: held.append(v)
        del held[:-room]
    return out


def main(area):
    path = area.rstrip("/\\") + "/area.lua"; text = open(path, encoding="utf8", newline="").read(); before = after = 0
    def part(m):
        nonlocal before, after
        line = re.sub(r", pieces = \{[^}]*\}", "", m[0]); level = m[1]; n = int(re.search(r"vertices = (\d+)", line)[1])
        file = f"{area}/{re.search(r'file = .([^\"]+)', line)[1]}"; data = open(file, "rb").read()
        v = np.frombuffer(data[:n * BYTES], np.uint8).reshape(n, BYTES); t = np.frombuffer(data[n * BYTES:], "<u2").reshape(-1, 3)
        p = v[:, :12].copy().view("<f4") * SPACE; c = p[t]; lo, hi = c.min(1), c.max(1)
        order, counts = split((lo + hi) / 2, (hi - lo).max(1), SIZE[level]); t = t[order]; at = 0; pieces = []
        for k in counts:
            some = t[at:at + k]; some = t[at:at + k] = some[fifo(some.tolist())]
            q = p[some.ravel()]; middle = np.round((q.min(0) + q.max(0)) / 2); r = np.ceil(np.linalg.norm(q - middle, axis=1).max())
            pieces += [k * 3, *middle.astype(int), int(r)]; at += k
        # the vertices in the order they are asked for
        used, first = np.unique(t.ravel(), return_index=True); used = used[np.argsort(first)]; rest = np.setdiff1d(np.arange(n), used)
        way = np.concatenate([used, rest]); new = np.empty(n, "<u2"); new[way] = np.arange(n)
        open(file, "wb").write(v[way].tobytes() + new[t].astype("<u2").tobytes())
        before += 1; after += len(counts)
        return line[:line.rindex("}")].rstrip() + ", pieces = {" + ",".join(map(str, pieces)) + "} }" + line[line.rindex("}") + 1:]
    text = re.sub(r'^ *\{ file = "(high|medium|low|lowest|plain|plainer)_\d+\.bin".*$', part, text, flags=re.M)
    open(path, "w", encoding="utf8", newline="").write(text); print(f"{area}: {before} parts, {after} pieces", flush=True)


if __name__ == "__main__":
    for a in sys.argv[1:]: main(a.rstrip("/\\"))
