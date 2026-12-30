# Repairs black spots on the walls of the simpler levels: where the light found nothing there, although the same spot of the
# finest level is bright, it takes the colour of that one.
#
#   python tools/places3d/mend.py AREA ...     a folder with area.lua and its files each, changed in place
#
# Needs numpy, scipy and Pillow.
import os, re, sys
import numpy as np
from PIL import Image
from scipy.spatial import cKDTree
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bc1

BLACK, BRIGHT = 24, 50  # of 255
SHARE = .08  # of a face that has to be black before it is looked at
AWAY = 4  # px the two shapes may lie apart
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
    g = np.cross(T[:, 1] - T[:, 0], T[:, 2] - T[:, 0]); a = np.linalg.norm(g, axis=1); g = g / np.maximum(a, 1e-9)[:, None]
    return T, uv[i], g, a / 2, np.asarray(Image.open(f"{folder}/{picture}").convert("RGB")).copy()


def grey(c): return c @ np.array((.299, .587, .114))


def spots(T, Q, g, a, im, step, rng):
    k = np.repeat(np.arange(len(a)), np.floor(a / step + rng.random(len(a))).astype(int)); s = rng.random((len(k), 2))
    over = s.sum(1) > 1; s[over] = 1 - s[over]
    def mix(x): return x[k, 0] + s[:, :1] * (x[k, 1] - x[k, 0]) + s[:, 1:] * (x[k, 2] - x[k, 0])
    q = mix(Q); h, w = im.shape[:2]
    return k, mix(T), im[np.minimum((q[:, 1] * h).astype(int), h - 1), np.minimum((q[:, 0] * w).astype(int), w - 1)]


def mend(folder):
    text = open(folder + "/area.lua", encoding="utf8").read(); high = {n[5:]: (n, t, v) for n, t, v in parts(text, "high")}
    trees = {}; out = []; rng = np.random.default_rng(1)
    for level in ("medium", "low", "lowest"):
        faces = px = 0
        for name, picture, n in parts(text, level):
            number = name[len(level) + 1:]
            if number not in high: continue
            T, Q, g, a, im = mesh(folder, name, picture, n)
            k, _, c = spots(T, Q, g, a, im, 20, rng); black = np.bincount(k, grey(c) < BLACK, len(a)); had = np.bincount(k, minlength=len(a))
            look = np.nonzero((black > SHARE * had) & (had > 1) & (abs(g[:, 2]) < .5))[0]  # a dark floor is one inside of a door
            if not len(look): continue
            if number not in trees:
                m = mesh(folder, *high[number]); k, at, c = spots(*m, 5, rng); trees[number] = cKDTree(np.hstack([at, m[2][k] * TURNED])), c
            tree, colours = trees[number]; h, w = im.shape[:2]; changed = False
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
                far, near = tree.query(np.hstack([at, np.broadcast_to(g[f] * TURNED, at.shape)]), k=3)
                new = colours[near].mean(1); old = im[y + y0, x + x0]
                sure = far[:, 1] < AWAY
                bad = sure & (grey(old) < BLACK) & (grey(new) > BRIGHT)
                if bad.sum() < SHARE * len(bad): continue
                bad = sure & (grey(old) < .6 * grey(new))  # with the half dark ones next to them
                im[y[bad] + y0, x[bad] + x0] = new[bad]; changed = True; faces += 1; px += int(bad.sum())
            if changed:
                path = f"{folder}/{picture}"; Image.fromarray(im).save(path, quality=92)
                if os.path.exists(path[:-4] + ".dds"): bc1.write(im, path[:-4] + ".dds")
        out.append(f"{level} {faces} faces, {px} px")
    print(os.path.basename(os.path.normpath(folder)) + ": " + "; ".join(out), flush=True)


if __name__ == "__main__":
    for folder in sys.argv[1:]: mend(folder)
