# Closes the hair-thin gaps between two places or parts, through which the background shines: every open edge of something
# large that has another open edge close by gets a narrow strip that goes on behind that one.
#
#   python tools/places3d/seams.py AREA ...     a folder with area.lua and its files each, changed in place. Then pieces.py
import re, sys
import numpy as np
from scipy.sparse import coo_matrix
from scipy.sparse.csgraph import connected_components
from scipy.spatial import cKDTree

SPACE = np.array((1, 2, 2 / 3 ** .5))  # px of a vertex -> px in space, see from() in src/land.lua
FAR, NONE, OVER, BACK = 5, .1, .7, .5  # px: a gap at most and at least, how much wider a strip is and how far its end goes back
CORNER = 2  # px that a strip has at most where the other edge is behind or above it: more would stick out there
LARGE, SHORT = 4000, 1.5  # px², px: a leaf is smaller
LEVELS = ("high", "medium", "low", "plain")  # not those for what is far away: there it is less than a px


def level(folder, text, name):
    block = re.search(r"\n  " + name + r" = \{\n(.*?)\n  \},\n", text, re.S)
    if not block: return text, 0
    rows, meshes = block[1].split("\n"), []
    for r, row in enumerate(rows):
        f = re.search(r'file = "([^"]+)".*?vertices = (\d+)', row)
        if not f or "lit =" in row: continue
        n = int(f[2]); b = open(f"{folder}/{f[1]}", "rb").read(); v = np.frombuffer(b[:n * 20], np.uint8).reshape(n, 20)
        i = np.frombuffer(b[n * 20:], "<u2").reshape(-1, 3).astype(int)
        meshes.append((r, f[1], v, i, v[:, :12].copy().view("<f4").astype(float) * SPACE))
    if not meshes: return text, 0
    start = np.cumsum([0] + [len(m[2]) for m in meshes]); P = np.concatenate([m[4] for m in meshes])
    T = np.concatenate([m[3] + s for m, s in zip(meshes, start)]); whose = np.repeat(np.arange(len(meshes)), [len(m[3]) for m in meshes])
    same = np.unique(np.round(P * 8).astype(np.int64), axis=0, return_inverse=True)[1].ravel(); W = same[T]
    g = np.cross(P[T[:, 1]] - P[T[:, 0]], P[T[:, 2]] - P[T[:, 0]]); a = np.linalg.norm(g, axis=1) / 2; g /= np.maximum(2 * a, 1e-9)[:, None]
    n = same.max() + 1; piece = connected_components(coo_matrix((np.ones(2 * len(W)), (np.r_[W[:, 0], W[:, 0]], np.r_[W[:, 1], W[:, 2]])), (n, n)), False)[1]
    size = np.bincount(piece[W[:, 0]], a)[piece[W[:, 0]]]
    face = np.tile(np.arange(len(T)), 3); A = np.concatenate([T[:, k] for k in range(3)]); B = np.concatenate([T[:, (k + 1) % 3] for k in range(3)])
    key = np.sort(np.stack((same[A], same[B]), 1), axis=1); _, where, often = np.unique(key[:, 0] * n + key[:, 1], return_inverse=True, return_counts=True)
    ok = (often[where.ravel()] == 1) & (size[face] > LARGE) & (key[:, 0] != key[:, 1]); face, A, B = face[ok], A[ok], B[ok]
    along = P[B] - P[A]; long = np.linalg.norm(along, axis=1); ok = long > SHORT; face, A, B, along, long = (x[ok] for x in (face, A, B, along, long))
    if not len(face): return text, 0
    out = np.cross(along / long[:, None], g[face])  # in the face, away from it
    third = P[T[face]].mean(1) - P[A]; out *= np.where((out * third).sum(1) > 0, -1, 1)[:, None]
    # A point every 2 px on all open edges; which of them have one of another edge before them?
    many = np.maximum(np.ceil(long / 2).astype(int), 2); e = np.repeat(np.arange(len(face)), many); k = np.arange(len(e)) - np.repeat(np.cumsum(many) - many, many)
    p = P[A][e] + along[e] * ((k + .5) / many[e])[:, None]
    far, those = cKDTree(p).query(p, k=16, distance_upper_bound=FAR, workers=1)
    gap = np.full(len(e), np.inf); a1, b1 = same[A], same[B]
    for c in range(far.shape[1]):
        q = np.minimum(those[:, c], len(e) - 1); o = e[q]; to = p[q] - p; before = (to * out[e]).sum(1)
        apart = (a1[o] != a1[e]) & (a1[o] != b1[e]) & (b1[o] != a1[e]) & (b1[o] != b1[e]) & (o != e)
        # as far as the line through that edge: its points stand 2 px apart
        way = along[o] / long[o][:, None]; near = np.linalg.norm(to - (to * way).sum(1)[:, None] * way, axis=1)
        gap = np.where(np.isfinite(far[:, c]) & apart & (before > -.5), np.minimum(gap, np.where(before > .4 * near, near, np.minimum(near, CORNER))), gap)
    gap[~((gap > NONE) & (gap < FAR))] = 0; wide = np.zeros(len(face)); np.maximum.at(wide, e, gap)
    use = np.nonzero(wide)[0]; total = 0
    for w, (r, file, v, i, _) in enumerate(meshes):
        mine = use[whose[face[use]] == w]; mine = mine[np.argsort(-long[mine])][:(65500 - len(v)) // 2]
        if not len(mine): continue
        a0, b0 = A[mine] - start[w], B[mine] - start[w]; push = out[mine] * (wide[mine] + OVER)[:, None]
        # behind: away from the side the face shows, which is the one towards the camera from the front and above
        look = g[face[mine]] * np.sign((g[face[mine]] * np.array((0, .6, .8))).sum(1) + 1e-9)[:, None]
        new = np.concatenate((v[a0], v[b0])).copy(); at = np.concatenate((P[A[mine]], P[B[mine]])) + np.tile(push - look * BACK, (2, 1))
        new[:, :12] = (at / SPACE).astype("<f4").view(np.uint8).reshape(-1, 12); c = len(v) + np.arange(len(mine)); d = c + len(mine)
        # turned like the face it belongs to: there the edge runs from a to b
        more = np.concatenate((np.stack((b0, a0, c), 1), np.stack((b0, c, d), 1)))
        with open(f"{folder}/{file}", "wb") as f: f.write(np.concatenate((v, new)).tobytes()); f.write(np.concatenate((i, more)).astype("<u2").tobytes())
        rows[r] = re.sub(r"vertices = \d+", f"vertices = {len(v) + len(new)}", rows[r]); total += len(more)
        rows[r] = re.sub(r"corners = \d+", f"corners = {(len(i) + len(more)) * 3}", rows[r])
    return text[:block.start(1)] + "\n".join(rows) + text[block.end(1):], total


for folder in sys.argv[1:]:
    folder = folder.rstrip("/"); text = open(folder + "/area.lua", encoding="utf8", newline="").read(); said = []
    for name in LEVELS: text, n = level(folder, text, name); said.append(f"{name} +{n}")
    open(folder + "/area.lua", "w", encoding="utf8", newline="").write(text); print(folder.split("/")[-1], *said, flush=True)
