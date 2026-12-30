# Two walls in one plane: which one is seen would change from px to px, and in the baked light each would shade the other.
# So one of them goes back a little; two that look away from each other both go a little to where they look.
import math
import numpy as np

STEP = .006  # units; a tenth of a px: a wider one would open cracks beside the wall
SAME = .004  # so near are two planes to be one
LEAST = .02  # units^2 that they share


def _shared(a, b):  # how much area two triangles in 2D have in common
    if (b[1][0] - b[0][0]) * (b[2][1] - b[0][1]) - (b[1][1] - b[0][1]) * (b[2][0] - b[0][0]) < 0: b = b[::-1]
    out = a
    for k in range(3):
        (px, py), (qx, qy) = b[k], b[(k + 1) % 3]
        side = [(qx - px) * (y - py) - (qy - py) * (x - px) for x, y in out]
        new = []
        for i, (x, y) in enumerate(out):
            j = (i + 1) % len(out); s, t = side[i], side[j]
            if s >= 0: new.append((x, y))
            if s * t < 0: u = s / (s - t); new.append((x + (out[j][0] - x) * u, y + (out[j][1] - y) * u))
        out = new
        if len(out) < 3: return 0
    return abs(sum(out[i - 1][0] * p[1] - p[0] * out[i - 1][1] for i, p in enumerate(out))) / 2


# meshes: [(points n x 3, faces: lists of corners)], in world space. Yields the pairs (mesh, face, mesh, face, same side?)
def pairs(meshes, steep=.5):
    tris = []; owner = []
    for m, (co, faces) in enumerate(meshes):
        for f, c in enumerate(faces):
            for k in range(1, len(c) - 1): tris.append((co[c[0]], co[c[k]], co[c[k + 1]])); owner.append((m, f))
    if not tris: return
    t = np.array(tris, float); n = np.cross(t[:, 1] - t[:, 0], t[:, 2] - t[:, 0]); size = np.linalg.norm(n, axis=1)
    keep = np.nonzero((size / 2 > LEAST) & (np.abs(n[:, 2]) <= steep * size))[0]
    if not len(keep): return
    t, n = t[keep], n[keep] / size[keep, None]
    sign = np.where(np.abs(n[:, 0]) > .02, np.sign(n[:, 0]), np.sign(n[:, 1])); n0 = n * sign[:, None]
    d = (n0 * t.mean(1)).sum(1)
    way = np.arctan2(n0[:, 1], n0[:, 0])
    groups = {}
    for i in range(len(t)):
        a, z, e = way[i] / .02, n0[i, 2] / .02, d[i] / .02
        for A in {math.floor(a - .1), math.floor(a + .1)}:
            for Z in {math.floor(z - .1), math.floor(z + .1)}:
                for E in {math.floor(e - .2), math.floor(e + .2)}: groups.setdefault((A, Z, E), []).append(i)
    done = set()
    for g in groups.values():
        if len(g) < 2: continue
        g = np.array(g); u = np.cross((0, 0, 1), n0[g[0]]); u /= np.linalg.norm(u); v = np.cross(n0[g[0]], u)
        flat = np.stack([t[g] @ u, t[g] @ v], 2); lo, hi = flat.min(1), flat.max(1)
        for i in range(len(g)):
            near = np.nonzero((lo[i + 1:] < hi[i] - .02).all(1) & (hi[i + 1:] > lo[i] + .02).all(1))[0] + i + 1
            for j in near:
                a, b = int(g[i]), int(g[j]); pair = (min(a, b), max(a, b))
                p, q = owner[keep[pair[0]]], owner[keep[pair[1]]]
                if p == q or pair in done: continue
                if np.abs((t[b] - t[a][0]) @ n0[a]).max() > SAME or np.abs((t[a] - t[b][0]) @ n0[b]).max() > SAME: continue
                if _shared([tuple(x) for x in flat[i]], [tuple(x) for x in flat[j]]) < LEAST: continue
                done.add(pair); yield (*p, *q, bool(n[a] @ n[b] > 0))


# How far each point has to go: {mesh: n x 3}
def moves(meshes, normals, steep=.5):
    back, front = {}, set()
    for m, f, k, g, same in sorted(pairs(meshes, steep)):
        if same: back.setdefault((k, g), set()).add((m, f))
        else: front |= {(m, f), (k, g)}
    rank = {}
    def deep(x):  # those before it are always earlier in the order
        if x not in rank: rank[x] = 1 + max(map(deep, back[x])) if x in back else 0
        return rank[x]
    by = {}
    for x in set(back) | front:
        m, f = x; k = (1 if x in front else 0) - deep(x)
        if k: by.setdefault(m, {}).setdefault(f, k)
    out = {}
    for m, faces in by.items():
        to = np.zeros((len(meshes[m][0]), 3)); ways = {}
        for f, k in faces.items():
            n = np.array(normals[m][f], float)
            for c in meshes[m][1][f]:
                had = ways.setdefault(c, [])
                if not any(w @ n > .9 for w in had): had.append(n); to[c] += n * k * STEP
        out[m] = to
    return out


# The same for objects of Blender whose meshes lie in world space. How many faces were moved
def apart(objects):
    objects = [o for o in objects if len(o.data.polygons)]
    meshes = []; normals = []
    for o in objects:
        co = np.empty(len(o.data.vertices) * 3); o.data.vertices.foreach_get("co", co)
        meshes.append((co.reshape(-1, 3), [list(f.vertices) for f in o.data.polygons])); normals.append([tuple(f.normal) for f in o.data.polygons])
    out = moves(meshes, normals)
    for m, to in out.items():
        objects[m].data.vertices.foreach_set("co", (meshes[m][0] + to).ravel()); objects[m].data.update()
    return sum(int((np.abs(to).sum(1) > 0).sum()) for to in out.values())
