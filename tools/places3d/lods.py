# lods.py PACK...: gives the areas of a finished pack levels of detail that all show the light of the finest one, so that the game can
# take simpler meshes for what is far away without anybody seeing a change. The last step of a build, in place:
#   MESHOPT=meshopt.dll python tools/places3d/lods.py world_ds            AREA folders do, too; what has them already is left alone
# They are made from "high", and from "lowest" for things that share a mesh, and stand in area.lua as finest = { high, medium, low, far }:
#   high     the mesh as it was, and in the same file fewer and fewer triangles between the same corners. They have the same places in
#            the texture, and with that the same light. They are there piece by piece: the corners between two pieces stay, so any
#            level of one fits to any level of the next
#   medium   the same without the finest triangles and the corners only they need, the texture half as large on each side
#   low      without the two finest, with the texture of medium
#   far      the part with a colour at each corner instead of a texture, for what is so far away that the texture need not be there
# They take the place of "high" and "medium". "low", "lowest", "plain" and "plainer" stay, for the PS Vita, "very low" and older games.
# A part has lods = { errors, pieces }: how many px of space each level is off at most, and for each
# piece a ball around it and the corners of each level, 0: as the one before. The corners lie in the file level by level.
import os
import re
import shutil
import sys
from multiprocessing import Pool

import numpy as np
from PIL import Image
from scipy.sparse import coo_matrix, diags
from scipy.sparse.csgraph import connected_components
from scipy.sparse.linalg import cg
from scipy.spatial import cKDTree

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bc1
import pieces
import plain
from simplify import ABSOLUTE, PERMISSIVE, PRUNE, ordered, simplify

BITS = {.6: .3, 1.5: .5, 4: 1.6, 10: 8}  # for each of them, how large bits on their own may be that are left out: one misses them sooner
ERRORS = (0, .6, 1.5, 4, 10)  # px of space; 16 are one unit of the Blender file, somebody is about 30 high
LEVELS = {"high": (0, "high"), "medium": (1, "half"), "low": (2, "half")}  # the first of these errors it has, and whose texture
LONG = 4  # times as long as what may be off: then it has to stay, however thin it is
FAR, COLOUR, FARPIECE = (6, 12, 24), 2, 512  # px; px that count as much as the whole way from black to white; triangles
ACROSS = 12  # px that a surface which looks another way counts as further off
S = np.array(pieces.SPACE)


def read(folder, line):
    n = int(re.search(r"vertices = (\d+)", line)[1]); b = open(f"{folder}/{re.search(r'file = .([^\"]+)', line)[1]}", "rb").read()
    return np.frombuffer(b[:n * 20], np.uint8).reshape(n, 20), np.frombuffer(b[n * 20:], "<u2").reshape(-1, 3).astype(np.int64)


def place(v): return v[:, :12].copy().view("<f4").astype(float)


def listed(text, level):
    m = re.search(r"^  %s = \{\n(.*?)^  \},\n" % level, text, flags=re.M | re.S)
    return m[1].splitlines() if m else []


def normals(p, t):
    n = np.cross(p[t[:, 1]] - p[t[:, 0]], p[t[:, 2]] - p[t[:, 0]]); a = np.linalg.norm(n, axis=1)
    return n / np.maximum(a, 1e-9)[:, None], a / 2


def write(path, v, t):
    """only the corners that are needed, in the order they are asked for"""
    used, first = np.unique(t.ravel(), return_index=True); used = used[np.argsort(first)]
    new = np.zeros(len(v), np.int64); new[used] = np.arange(len(used))
    assert len(used) < 65536, path
    open(path, "wb").write(v[used].tobytes() + new[t].astype("<u2").tobytes())
    return len(used)


def still(was, new, p, e):
    """new with what is long but so thin that nothing was left of it, like a pole: as it was"""
    if not len(was): return new
    _, place = np.unique(np.round(p[was.ravel()], 2), axis=0, return_inverse=True); place = place.ravel(); q = place.reshape(-1, 3); n = place.max() + 1
    _, of = connected_components(coo_matrix((np.ones(len(q) * 2), (np.r_[q[:, 0], q[:, 1]], np.r_[q[:, 1], q[:, 2]])), (n, n)), False)
    mine = of[q[:, 0]]; k = of.max() + 1; lo = np.full((k, 3), np.inf); hi = -lo
    at = p[was].reshape(-1, 3); each = np.repeat(mine, 3); np.minimum.at(lo, each, at); np.maximum.at(hi, each, at)
    size = lambda t: np.linalg.norm(np.cross(p[t[:, 1]] - p[t[:, 0]], p[t[:, 2]] - p[t[:, 0]]), axis=1)
    label = np.zeros(len(p), np.int64); label[was.ravel()] = each; now = label[new[:, 0]]  # the corners stay the same ones
    gone = (np.linalg.norm(hi - lo, axis=1) > LONG * e) & (np.bincount(now, size(new), k) < .4 * np.bincount(mine, size(was), k))
    return np.concatenate([new[~gone[now]], was[gone[mine]]]) if gone.any() else new


def levels_of(v, t, counts, lit, errors=ERRORS, values=None):
    """for each error the triangles of each piece; None: as the one before. values: colours at the corners, for those without texture"""
    p = place(v) * S; same = np.unique(np.round(p, 2), axis=0, return_inverse=True)[1].ravel(); own = np.repeat(np.arange(len(counts)), np.array(counts) * 3)
    lo = np.full(same.max() + 1, 1 << 40); hi = np.full(same.max() + 1, -1)
    np.minimum.at(lo, same[t.ravel()], own); np.maximum.at(hi, same[t.ravel()], own)
    lock = None if lit else (lo != hi)[same]  # things are whole in their pieces
    ends = np.cumsum(counts); out = [[ordered(t[b - k:b]) for k, b in zip(counts, ends)]]; last = list(out[0])
    how = dict(options=ABSOLUTE | PERMISSIVE | PRUNE, values=values, weights=[COLOUR] * 3) if values is not None else dict(options=ABSOLUTE)
    for e in errors[1:]:
        row = []
        for k, full in enumerate(out[0]):
            new = simplify(full, p, e, lock, **how)
            if values is None and len(new): new = simplify(new, p, BITS[e], lock, options=ABSOLUTE | PRUNE)
            new = still(last[k], new, p, e)
            if len(new) > .85 * len(last[k]) or not len(new): row.append(None)
            else: last[k] = ordered(new); row.append(last[k])
        out.append(row)
    return out


def coloured(p, t, tree, colours):
    """the colours at the corners p with which the triangles t look most like what is in the tree: places and normals"""
    q = p[t]; n, a = normals(p, t); B = plain.B; w = len(B); at = np.einsum("kc,ncd->nkd", B, q).reshape(-1, 3)
    d, i = tree.query(np.concatenate([at, np.repeat(n, w, 0) * ACROSS], 1), k=4)
    f = 1 / (d + .5); f /= f.sum(1, keepdims=True); c = (colours[i] * f[..., None]).sum(1)
    row = np.repeat(np.arange(len(at)), 3); M = coo_matrix((np.tile(B, (len(t), 1)).ravel(), (row, np.repeat(t, w, 0).ravel())), (len(at), len(p))).tocsr()
    weight = np.repeat(a / w + 1e-3, w); MW = M.T @ diags(weight); own = np.asarray(M.T @ weight)
    b = MW @ c; mean = b / np.maximum(own, 1e-9)[:, None]; A = MW @ M + diags(.05 * own + 1e-9); b = b + .05 * own[:, None] * mean
    return np.clip(np.stack([cg(A, b[:, j], mean[:, j], rtol=1e-4, maxiter=200)[0] for j in range(3)], 1), 0, 1)


def opened(folder, line):
    """the triangles of a part: places, places in the texture, normals or light; with them plain.py can look at its texture"""
    v, t = read(folder, line); plain.src, plain.name, plain.lit = folder, re.search(r'texture = "([^"]+)', line)[1], "lit = true" in line
    return place(v)[t], v[:, 12:16].copy().view("<u2").astype(float)[t] / 65535, v[:, 16:19].astype(float)[t]


def corner_colours(P, U, L):
    """0 to 1, what lies at each corner of each triangle"""
    B = plain.B; return np.einsum("nkd,kc->ncd", plain.samples((P, U, L)) / 255, B ** 2 / (B ** 2).sum(0))


def packed(p, c):
    out = np.zeros((len(p), 20), np.uint8); out[:, :12] = (p / S).astype("<f4").view(np.uint8).reshape(-1, 12)
    out[:, 16:19] = np.round(c * 127.5); return out  # half of it, see LIT in src/ui/landview.lua


def far_things(folder, line, simple):
    """The same for leaves and boards, which are made simpler by hand. As the finest ones are in parts within each other, where it is
    black, each keeps its own light; only how bright a thing is as a whole comes from the finest one"""
    P, _, L = opened(folder, line); high = (P * S).reshape(-1, 3); light = L.reshape(-1, 3).mean(1); ok = light > 12; tree = cKDTree(high[ok]); light = light[ok]
    P, U, L = opened(folder, simple); q = (P * S).reshape(-1, 3); middle, size, _ = pieces.things(q, np.arange(len(q)).reshape(-1, 3))
    _, first, whose = np.unique(np.concatenate([middle, size[:, None]], 1), axis=0, return_index=True, return_inverse=True); own = L.mean(2); whose = whose.ravel()
    for k, f in enumerate(first):
        mine = whose == k; near = tree.query_ball_point(middle[f], size[f] / 2 + 4); a = own[mine]; a = a[a > 12]
        if len(near) > 8 and len(a): L[mine] *= np.clip(light[near].mean() / a.mean(), .6, 1.5)
    c = np.clip(corner_colours(P, U, np.minimum(L, 255)).reshape(-1, 3), 0, 1)
    _, first, back = np.unique(np.concatenate([np.round(q, 1), np.round(c * 64)], 1), axis=0, return_index=True, return_inverse=True)
    return packed(q[first], c[first]), back.reshape(-1, 3)


def far_of(folder, line, simple):
    """corners (20 bytes) and triangles of a part with colours"""
    if "lit = true" in line: return far_things(folder, line, simple)
    P, U, L = opened(folder, line); B = plain.B
    n, a = normals((P * S).reshape(-1, 3), np.arange(len(P) * 3).reshape(-1, 3)); ok = a > 1e-4; P, U, L, n = P[ok], U[ok], L[ok], n[ok]
    at = np.einsum("kc,ncd->nkd", B, P * S); tree = cKDTree(np.concatenate([at, np.repeat(n[:, None], len(B), 1) * ACROSS], 2).reshape(-1, 6))
    colours = plain.samples((P, U, L)).reshape(-1, 3) / 255
    P, U, L = plain.split((P, U, L), len(P) * 1.5)  # corners where the colour changes inside of large triangles
    c = corner_colours(P, U, L).reshape(-1, 3); q = (P * S).reshape(-1, 3)
    # one corner for all that share a place and look the same way; not across an edge of the shape
    key = np.concatenate([np.round(q, 1), np.round(L.reshape(-1, 3) / 48)], 1)
    _, first, back = np.unique(key, axis=0, return_index=True, return_inverse=True); back = back.ravel(); many = np.bincount(back)
    c = np.stack([np.bincount(back, c[:, j]) / many for j in range(3)], 1); p = q[first]; t = back.reshape(-1, 3)
    t = t[(t[:, 0] != t[:, 1]) & (t[:, 1] != t[:, 2]) & (t[:, 0] != t[:, 2])]
    less = simplify(t, p, FAR[0], None, c, [COLOUR] * 3, options=ABSOLUTE | PERMISSIVE | PRUNE)
    less = still(t, less, p, FAR[0])
    if len(less): t = less  # else it is smaller than what may be off
    used, t = np.unique(t, return_inverse=True); p = p[used]; t = t.reshape(-1, 3)
    return packed(p, coloured(p, t, tree, colours)), t


def balls(p, t, counts):
    out = []; at = 0
    for k in counts:
        q = p[t[at:at + k].ravel()] * S; at += k; m = np.round((q.min(0) + q.max(0)) / 2)
        out.append([*m.astype(int).tolist(), int(np.ceil(np.linalg.norm(q - m, axis=1).max()))])
    return out


def changed(line, file, texture, v, t, more):
    line = re.sub(r', (pieces = \{[^}]*\}|things = \d+|compressed = "[^"]*")', "", line)
    for key, new in (("file", f'"{file}"'), ("texture", f'"{texture}"'), ("vertices", v), ("corners", t * 3)):
        line = re.sub(rf'\b{key} = ("[^"]+"|\d+)', f"{key} = {new}", line)
    return line[:line.rindex("}")].rstrip() + more + " },"


def far_part(src, out, line, simple, name):
    v, t = far_of(src, line, simple); q = place(v); c = (q * S)[t]; more = ""
    if "lit = true" in line:
        middle, size, may = pieces.things(q * S, t); order, counts, first = [], [], 0
        for which in (np.nonzero(may)[0], np.nonzero(~may)[0]):
            if len(which):
                some, k = pieces.split(middle[which], size[which], FARPIECE // 4); order.append(which[some]); counts += k
                if may[which[0]]: first = len(counts)
        order = np.concatenate(order); more = f", things = {first}"
    else: order, counts = pieces.split(c.mean(1), (c.max(1) - c.min(1)).max(1), FARPIECE)
    t = t[order]; errors = FAR[:1] if "lit = true" in line else FAR; ball = balls(q, t, counts)
    return told(line, out, "finest_far", name, v, levels_of(v, t, counts, False, errors, v[:, 16:19] / 127.5), ball, errors, "white.png", more + ", plain = true")


def half(texture):
    """the name of the smaller one; not "medium", as a finished area can have another picture of that name at level high too"""
    return texture[:-4] + "_half.jpg"


def told(line, out, level, name, v, every, ball, errors, texture, more):
    """writes the mesh with all of its levels -> its row of area.lua, and its size"""
    whole = np.concatenate([x for r in every for x in r if x is not None]); n = write(f"{out}/{level}_{name}.bin", v, whole)
    flat = [x for k, b in enumerate(ball) for x in (*b, *(0 if r[k] is None else len(r[k]) * 3 for r in every))]
    lods = f", lods = {{ errors = {{ {', '.join(map(str, errors))} }}, pieces = {{{','.join(map(str, flat))}}} }}"
    stat = [0] * len(ERRORS) + [n * 20, len(whole) * 6]; now = every[0]
    for j, r in enumerate(every): now = [y if x is None else x for x, y in zip(r, now)]; stat[j] = sum(map(len, now))
    return changed(line, f"{level}_{name}.bin", texture, n, len(whole), lods + more), stat


def part(job):
    """makes the files of one part: its rows of area.lua, and what it takes"""
    src, out, line, simple = job; v, t = read(src, line); name = re.search(r'file = "high_([^"]+)\.bin', line)[1]; texture = re.search(r'texture = "([^"]+)', line)[1]
    if getattr(plain, "src", None) != src: plain.pyr = {}
    had = re.search(r", pieces = \{([^}]*)\}", line); things = re.search(r", things = \d+", line)
    counts = [int(k) // 3 for k in had[1].split(",")[::5]] if had else [len(t)]
    every = levels_of(v, t, counts, "lit = true" in line); ball = balls(place(v), t, counts); rows, stat = {}, {}
    for level, (start, whose) in LEVELS.items():
        first = [next(every[j][k] for j in range(start, -1, -1) if every[j][k] is not None) for k in range(len(counts))]
        to = half(texture) if whose == "half" else texture; more = (things[0] if things else "") + (f', compressed = "{to[:-4]}.dds"' if whose == "half" else "")
        rows[level], stat[level] = told(line, out, "finest_" + level, name, v, [first] + every[start + 1:], ball, ERRORS[start:], to, more)
    rows["far"], stat["far"] = far_part(src, out, line, simple, name)
    return rows, stat


def area(pool, src, out):
    os.makedirs(out, exist_ok=True); text = open(src + "/area.lua", encoding="utf8").read(); high = listed(text, "high")
    made = pool.map(part, [(src, out, *x) for x in zip(high, listed(text, "lowest"))], 1); rows = {n: [r[n] for r, _ in made] for n in (*LEVELS, "far")}
    stat = {n: np.sum([s[n] for _, s in made], 0) for n in rows}; textures = {re.search(r'texture = "([^"]+)', line)[1] for line in high}
    for name in textures:
        shutil.copy(f"{src}/{name}", f"{out}/{name}"); image = Image.open(f"{src}/{name}").convert("RGB")
        by = 2 if "high" in name else 1  # things further away have that of medium already
        small = image.resize((image.width // by, image.height // by), Image.BOX); to = f"{out}/{half(name)}"; small.save(to, quality=92)
        bc1.write(np.asarray(small, np.float32), to[:-4] + ".dds")
    Image.new("RGB", (4, 4), (255, 255, 255)).save(out + "/white.png")
    for level in ("high", "medium"): text = re.sub(r"^  %s = \{\n.*?^  \},\n" % level, "", text, flags=re.M | re.S)
    new = "  format = 2,\n  finest = {\n" + "".join(f"    {n} = {{\n" + "\n".join("  " + x for x in r) + "\n    },\n" for n, r in rows.items()) + "  },\n"
    end = text.rindex("}"); text = text[:end] + new + text[end:]; open(out + "/area.lua", "w", encoding="utf8", newline="\n").write(text)
    named = set(re.findall(r'"([^"\n]+)"', text))
    for f in os.listdir(src):  # what only the levels that are gone had is left out
        if not os.path.exists(f"{out}/{f}") and (f in named or not re.match(r"(high|medium|shared)_", f)): shutil.copy(f"{src}/{f}", f"{out}/{f}")
    return f"{os.path.basename(src)}: " + "; ".join(f"{n} {' / '.join(f'{x / 1000:.0f}' for x in s[:-2] if x)}k triangles, {(s[-2] + s[-1]) / 2 ** 20:.1f} MB" for n, s in stat.items())


if __name__ == "__main__":
    areas = [a for p in sys.argv[1:] for a in ([p] if os.path.exists(p + "/area.lua") else [f"{p}/{x}" for x in sorted(os.listdir(p)) if os.path.exists(f"{p}/{x}/area.lua")])]
    with Pool(int(os.environ.get("JOBS", 6))) as pool:
        for a in areas:
            a = a.rstrip("/\\"); new, old = a + ".new", a + ".old"
            if re.search(r"^  finest = ", open(a + "/area.lua", encoding="utf8").read(), re.M): print(f"{os.path.basename(a)}: has them"); continue
            shutil.rmtree(new, ignore_errors=True); said = area(pool, a, new); os.rename(a, old); os.rename(new, a); shutil.rmtree(old); print(said, flush=True)
