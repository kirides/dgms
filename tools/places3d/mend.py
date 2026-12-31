# Repairs black spots of the simpler levels, where the light found nothing although the same spot of the finest level is
# bright: it takes the colour of that one. The same where something small lies on it in the finest level, like the stones on a
# wall, that the simpler one has lost: it takes the colour of that. Dark faces of hardly a px, like the sides of a rib on a
# wall, flicker as dashed lines from afar: they take the colour around them.
#
#   python tools/places3d/mend.py AREA ...     a folder with area.lua and its files each, changed in place
#
# Needs numpy, scipy and Pillow.
import os, re, sys
import numpy as np
from multiprocessing import Pool
from PIL import Image
from scipy.spatial import cKDTree
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bc1

BLACK, DIM, BRIGHT, HALF = 24, 80, 50, 150  # of 255; DIM: the shadow of something that this level has lost
SHARE = .01  # of a face that has to be black before it is looked at
OVER = (0, 3, 6, 9, 12, 15, 18, 21, 24, 28)  # px before a face where that may lie
NARROW = 1.5  # px
AWAY = 4  # px the two shapes may lie apart
CELL = 48  # px
TURNED = 8  # px that a face looking the other way counts as farther


def parts(text, level):
    m = re.search(r"\n  " + level + r" = \{\n(.*?)\n  \},\n", text, re.S)
    for row in m[1].split("\n") if m else ():
        f = re.search(r'file = "(\w+)\.bin".*?texture = "([^"]+)".*?vertices = (\d+)', row)
        if f and "lit =" not in row: yield f[1], f[2], int(f[3])


def mesh(folder, name, picture, n):
    b = open(f"{folder}/{name}.bin", "rb").read(); v = np.frombuffer(b[:n * 20], np.uint8).reshape(n, 20)
    at = v[:, :12].copy().view("<f4").astype(float); uv = v[:, 12:16].copy().view("<u2") / 65535
    i = np.frombuffer(b[n * 20:], "<u2"); i = i[:len(i) // 3 * 3].reshape(-1, 3); T = at[i]
    g = np.cross(T[:, 2] - T[:, 0], T[:, 1] - T[:, 0]); a = np.linalg.norm(g, axis=1); g = g / np.maximum(a, 1e-9)[:, None]
    return T, uv[i], g, a / 2, np.asarray(Image.open(f"{folder}/{picture}").convert("RGB")).copy()


def grey(c): return c @ np.array((.299, .587, .114))


def spots(T, Q, g, a, im, step, rng):
    k = np.repeat(np.arange(len(a)), np.floor(a / step + rng.random(len(a))).astype(int)); s = rng.random((len(k), 2))
    over = s.sum(1) > 1; s[over] = 1 - s[over]
    def mix(x): return x[k, 0] + s[:, :1] * (x[k, 1] - x[k, 0]) + s[:, 1:] * (x[k, 2] - x[k, 0])
    q = mix(Q); h, w = im.shape[:2]
    return k, mix(T), im[np.minimum((q[:, 1] * h).astype(int), h - 1), np.minimum((q[:, 0] * w).astype(int), w - 1)]


def cells(p): return ((np.floor(p / CELL).astype(np.int64) + 512) @ np.array((1 << 40, 1 << 20, 1)))


def beside(T):
    """the cells of space in which these faces lie, and those around them"""
    out = []
    for t in T:
        n = int(np.linalg.norm(t - np.roll(t, 1, 0), axis=1).max() / CELL * 2) + 1; i, j = np.mgrid[0:n + 1, 0:n + 1]; keep = i + j <= n; i, j = i[keep, None] / n, j[keep, None] / n
        out.append(np.unique(np.floor((t[0] + i * (t[1] - t[0]) + j * (t[2] - t[0])) / CELL), axis=0))
    p = np.unique(np.concatenate(out), axis=0) * CELL + CELL / 2; round_ = np.stack(np.mgrid[-1:2, -1:2, -1:2], -1).reshape(-1, 3) * CELL
    return np.unique(cells((p[:, None] + round_).reshape(-1, 3)))


def near(T, Q, g, a, im, step, rng, where):
    """spots, but only those in these cells, and never all at once: an area can have hundreds of millions of px"""
    out = []; ends = np.cumsum(a); block = (ends / (step * 2e6)).astype(int)
    for b in np.unique(block):
        f = np.nonzero(block == b)[0]; k, at, c = spots(T[f], Q[f], g[f], a[f], im, step, rng)
        on = np.isin(cells(at), where); out.append((f[k[on]], at[on].astype(np.float32), c[on]))
    return [np.concatenate(x) for x in zip(*out)]


def mend(folder, level):
    text = open(folder + "/area.lua", encoding="utf8").read(); high = {n[5:]: (n, t, v) for n, t, v in parts(text, "high")}
    trees = {}; rng = np.random.default_rng(1); faces = px = 0
    for name, picture, n in parts(text, level):
        number = name[len(level) + 1:]
        if number not in high: continue
        T, Q, g, a, im = mesh(folder, name, picture, n)
        k, here, c = spots(T, Q, g, a, im, 6, rng); black = np.bincount(k, grey(c) < np.where(g[k, 2] > .5, DIM, BLACK), len(a)); had = np.bincount(k, minlength=len(a))
        long = np.linalg.norm(T - np.roll(T, 1, 1), axis=2).max(1); thin = 2 * a < NARROW * long
        look = np.nonzero(thin & (a > 0) | (black > SHARE * had) & (g[:, 2] > -.5))[0]
        if not len(look): continue
        if number not in trees:
            m = mesh(folder, *high[number]); k, at, c = near(*m, 5, rng, beside(T[look]))
            if len(k) < 16: continue
            trees[number] = cKDTree(np.hstack([at, m[2][k] * TURNED])), cKDTree(at), c
        own = cKDTree(here); tree, around, colours = trees[number]; h, w = im.shape[:2]; changed = False
        for f in look:
            t = Q[f] * (w, h); x0, y0 = np.maximum(np.floor(t.min(0)).astype(int) - 1, 0); x1, y1 = np.minimum(np.ceil(t.max(0)).astype(int) + 2, (w, h))
            gy, gx = np.mgrid[y0:y1, x0:x1] + .5; e, d = t[1] - t[0], t[2] - t[0]; D = e[0] * d[1] - e[1] * d[0]
            if abs(D) < 1e-6: continue
            u = ((gx - t[0, 0]) * d[1] - (gy - t[0, 1]) * d[0]) / D; v = ((gy - t[0, 1]) * e[0] - (gx - t[0, 0]) * e[1]) / D
            edge = 1.2 * np.array((np.hypot(*d), np.hypot(*e), np.hypot(*(d - e)))) / abs(D)  # one px more around it
            y, x = np.nonzero((u > -edge[0]) & (v > -edge[1]) & (u + v < 1 + edge[2]))
            if not len(x): continue
            # At a sharp corner that reaches far, onto what is next to it in the texture: only those really beside the face
            uu, vv = np.clip(u[y, x], 0, 1), np.clip(v[y, x], 0, 1); much = np.maximum(uu + vv, 1); uu, vv = uu / much, vv / much
            off = t[0] + uu[:, None] * e + vv[:, None] * d - np.stack((gx[y, x], gy[y, x]), 1); on = np.hypot(*off.T) < 1.2
            if not on.any(): continue
            y, x, uu, vv = y[on], x[on], uu[on], vv[on]
            at = T[f, 0] + uu[:, None] * (T[f, 1] - T[f, 0]) + vv[:, None] * (T[f, 2] - T[f, 0])
            if thin[f]:
                far, those = around.query(at, k=16); new = np.median(colours[those], axis=1)
                bad = (far[:, 3] < 2 * AWAY) & (grey(im[y + y0, x + x0]) < .6 * grey(new))
                if bad.any(): im[y[bad] + y0, x[bad] + x0] = new[bad]; changed = True; faces += 1; px += int(bad.sum())
                continue
            old = im[y + y0, x + x0].astype(float); new = np.zeros_like(old); sure = np.zeros(len(at), bool); gone = sure.copy(); rest = np.nonzero(grey(old) < HALF)[0]
            for d in OVER if g[f, 2] > .5 else OVER[:1]:  # what is there itself, else the brightest of what lies on it
                if d == OVER[1]: rest = rest[~sure[rest]]
                if not len(rest): break
                far, those = tree.query(np.hstack([at[rest] + g[f] * d, np.broadcast_to(g[f] * TURNED, (len(rest), 3))]), k=3)
                got = colours[those].mean(1); ok = (far[:, 1] < AWAY + d / 4) & (grey(got) > np.maximum(BRIGHT, grey(new[rest])))
                new[rest[ok]] = got[ok]; sure[rest[ok]] = True
            rest = rest[~sure[rest]]
            if g[f, 2] > .5:  # what the finest level has lying on it and this one has not
                dim = np.nonzero(grey(old) < DIM)[0]
                for d in OVER[1:]:
                    if not len(dim): break
                    up = at[dim] + (0, 0, d); far, those = around.query(up, k=3); got = colours[those].mean(1)
                    ok = (far[:, 1] < AWAY) & (own.query(up)[0] > 1.5 * AWAY + 2) & (grey(got) > BRIGHT)
                    gone[dim[ok]] = True; better = ok & (grey(got) > grey(new[dim])); new[dim[better]] = got[better]; sure[dim[better]] = True
            lost = grey(old) < BLACK; found = sure & lost
            if found.sum() > .3 * lost.sum() and len(rest):  # the gaps between two stones as well
                those = cKDTree(at[found]).query(at[rest], k=min(8, int(found.sum())))[1].reshape(len(rest), -1)
                new[rest] = new[found][those].mean(1); sure[rest] = True
            if not (sure & ((grey(old) < BLACK) | gone)).any(): continue
            bad = sure & (grey(old) < .6 * grey(new))  # with the half dark ones next to them
            im[y[bad] + y0, x[bad] + x0] = new[bad]; changed = True; faces += 1; px += int(bad.sum())
        if changed:
            path = f"{folder}/{picture}"; Image.fromarray(im).save(path, quality=92)
            if os.path.exists(path[:-4] + ".dds"): bc1.write(im, path[:-4] + ".dds")
    return f"{os.path.basename(os.path.normpath(folder))}: {level} {faces} faces, {px} px"


def one(what): return mend(*what)


if __name__ == "__main__":
    with Pool(int(os.environ.get('JOBS', 6))) as pool:
        for line in pool.imap(one, [(f, l) for f in sys.argv[1:] for l in ("medium", "low", "lowest")]): print(line, flush=True)
