# pieces.py PACK/area...: puts the triangles of every part in an order in which neighbours follow each other, and writes into
# area.lua where each piece of them is. The game then draws only the pieces that can be seen. Run it again after an export.
# things = n: no tree, bush or the like is divided between two pieces, and the first n pieces are of those that stand and that
# the eye behind the player may leave out. What lies on the ground and what is as large as a house comes after them.
import sys
import re
import numpy as np

SIZE = {"high": 1024, "medium": 768, "low": 384, "lowest": 256, "plain": 512, "plainer": 256}  # triangles of a piece, at most
BYTES = 20
LIES, STANDS, STEP, HOUSE, LEAF, BESIDE = 4, 10, 40, 150, 24, 24  # px: how high a tile of the ground is at most, what may be in
# the way at least, and something with a flat top that one can walk on at most; larger than a house and it is a wall for the
# eye, see walls.py; a leaf, and how far from its tree it hangs
SPACE = (1, 2, 2 / 3 ** .5)  # px of a vertex -> px in space, see from() in src/land.lua


def split(middle, extent, size):
    """the triangles in the new order, and how many there are in each piece"""
    order, counts = [], []
    def halve(which):
        if len(which) <= size:
            order.append(which); counts.append(len(which)); return
        c = middle[which]
        if (c == c[0]).all(): order.append(which); counts.append(len(which)); return
        axis = np.argmax(c.max(0) - c.min(0)); way = np.argsort(c[:, axis], kind="stable"); half = len(which) // 2; cut = c[way, axis]
        while 0 < half < len(which) and cut[half] == cut[half - 1]: half += 1  # not through a thing
        if half == len(which): half = int(np.nonzero(cut == cut[-1])[0][0])
        halve(which[way[:half]]); halve(which[way[half:]])
    # a few large ones would make the pieces they are in as large
    large = extent > 24 * 16
    for some in (np.nonzero(large)[0], np.nonzero(~large)[0]):
        if len(some): halve(some)
    return np.concatenate(order), counts


def things(p, t):
    """the middle and the size of the thing each triangle belongs to, and whether it may be left out, as a tree with its trunk,
    its crown and its leaves: one is drawn or left out as a whole, see CLEAR in src/land.lua"""
    _, at = np.unique(np.round(p, 1), axis=0, return_inverse=True); at = at.ravel(); up = np.arange(at.max() + 1)
    def root(k):
        while up[k] != k: up[k] = up[up[k]]; k = up[k]
        return k
    for a, b, c in at[t].tolist():
        r = root(a); up[root(b)] = r; up[root(c)] = r
    _, whose = np.unique([root(k) for k in at[t[:, 0]].tolist()], return_inverse=True); n = whose.max() + 1
    c = p[t]; lo, hi = np.full((n, 3), np.inf), np.full((n, 3), -np.inf); np.minimum.at(lo, whose, c.min(1)); np.maximum.at(hi, whose, c.max(1))
    middle, size = (lo + hi) / 2, (hi - lo).max(1); own = np.arange(n); under = np.zeros(n); kept = []; high = (hi - lo)[:, 2]
    way = np.cross(c[:, 1] - c[:, 0], c[:, 2] - c[:, 0]); area = np.linalg.norm(way, axis=1) / 2; level = abs(way[:, 2]) > 1.96 * area
    top = np.bincount(whose, area * (level & (c[:, :, 2].min(1) > hi[whose][:, 2] - 4)), n) > .3 * (hi - lo)[:, 0] * (hi - lo)[:, 1]
    tall = (high > STANDS) & ~(top & (high < STEP)); tile = (high < LIES) & (size > LEAF)
    # the small ones to the next larger one that they touch, a leaf to a tree
    for k in np.argsort(np.where(tall, -size, 1)):
        if kept and not tile[k]:
            near = np.array(kept); gap = np.maximum(lo[near] - hi[k], lo[k] - hi[near]).max(1)
            touch = gap < np.where((size[k] <= LEAF) & tall[near] & ~top[near] & (lo[k][2] > lo[near][:, 2] + 10), BESIDE, 0)
            if high[k] < LIES:  # what lies on top of a pillar or a box belongs to the floor, and a low box under it with it
                on = touch & tall[near] & (lo[k][2] >= hi[near][:, 2] - LIES); touch &= ~on
                under[near[on]] += np.prod((hi - lo)[k][:2])
            if touch.any():
                near = near[touch]; own[k] = near[np.argmin(np.linalg.norm(middle[near] - middle[k], axis=1) - 1e4 * tall[near])]; continue
        kept.append(k)
    tall &= ~((high < STEP) & (under > .3 * (hi - lo)[:, 0] * (hi - lo)[:, 1]))
    may = np.zeros(n, bool); np.logical_or.at(may, own, tall); may &= size <= HOUSE
    return middle[own[whose]], size[own[whose]], may[own[whose]]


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
        line = re.sub(r", pieces = \{[^}]*\}|, things = \w+", "", m[0]); level = m[1]; n = int(re.search(r"vertices = (\d+)", line)[1])
        file = f"{area}/{re.search(r'file = .([^\"]+)', line)[1]}"; data = open(file, "rb").read()
        v = np.frombuffer(data[:n * BYTES], np.uint8).reshape(n, BYTES); t = np.frombuffer(data[n * BYTES:], "<u2").reshape(-1, 3)
        p = v[:, :12].copy().view("<f4") * SPACE; c = p[t]; lo, hi = c.min(1), c.max(1)
        if "lit = true" in line:
            middle, size, may = things(p, t); order, counts = [], []; first = 0
            stand = np.nonzero(may)[0]
            for which in (stand, np.nonzero(~may)[0]):
                if len(which): some, k = split(middle[which], size[which], SIZE[level] // 4); order.append(which[some]); counts += k
                if which is stand: first = len(counts)
            order = np.concatenate(order); more = f", things = {first}"
        else: (order, counts), more = split((lo + hi) / 2, (hi - lo).max(1), SIZE[level]), ""
        t = t[order]; at = 0; pieces = []
        for k in counts:
            some = t[at:at + k]; some = t[at:at + k] = some[fifo(some.tolist())]
            q = p[some.ravel()]; middle = np.round((q.min(0) + q.max(0)) / 2); r = np.ceil(np.linalg.norm(q - middle, axis=1).max())
            pieces += [k * 3, *middle.astype(int), int(r)]; at += k
        # the vertices in the order they are asked for
        used, first = np.unique(t.ravel(), return_index=True); used = used[np.argsort(first)]; rest = np.setdiff1d(np.arange(n), used)
        way = np.concatenate([used, rest]); new = np.empty(n, "<u2"); new[way] = np.arange(n)
        open(file, "wb").write(v[way].tobytes() + new[t].astype("<u2").tobytes())
        before += 1; after += len(counts)
        return line[:line.rindex("}")].rstrip() + ", pieces = {" + ",".join(map(str, pieces)) + "}" + more + " }" + line[line.rindex("}") + 1:]
    text = re.sub(r'^ *\{ file = "(high|medium|low|lowest|plain|plainer)_\d+\.bin".*$', part, text, flags=re.M)
    open(path, "w", encoding="utf8", newline="").write(text); print(f"{area}: {before} parts, {after} pieces", flush=True)


if __name__ == "__main__":
    for a in sys.argv[1:]: main(a.rstrip("/\\"))
