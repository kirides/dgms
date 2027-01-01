# shores.py PACK/area...: for the shaders of water and lava (src/ui/fluids.lua), what they can't see by themselves: how far it is
# to the shore, where something falls into it and which way it flows. shores.png, one px for CELL px of the area:
#   red    px of space to the shore, 255: REACH or more      green  the same to the foot of a fall
#   blue, alpha   the way it flows, east and south, 128: not at all
# Some areas have water that is painted on the land. shores.py --films FILE PACK/area... also writes a film that lies on it and moves:
# film_<n>.bin, and "films" in area.lua. FILE is json: { name of the folder: [{ "height": of that water, "colour": [r, g, b],
# "bright": [r, g, b], "over": 0 to 1, "net": 0 to 1, "foam": 0 to 1 }] }, see docs/modding.md. "round": [x, y, radius] takes only what is in there: a basin with a spring in the middle.
# "least": triangles smaller than so many px are something else of that height. With "bed": true the area is under water, "under" in area.lua says so.
# Run it again after an export, last. Areas without sea and fluids are left as they are.
import sys
import re
import json
import heapq
import numpy as np
from PIL import Image, ImageDraw
from scipy import ndimage

CELL, REACH, BYTES, FLOW = 4, 64, 20, 8


def number(line, key): return [float(v) for v in re.search(key + r" = \{?([-\d., ]+)", line)[1].strip(" ,").split(",")]


def mesh(area, line):
    n = int(number(line, "vertices")[0]); data = open(f"{area}/{re.search(r'file = .([^\"]+)', line)[1]}", "rb").read()
    p = np.frombuffer(data[:n * BYTES], np.uint8).reshape(n, BYTES)[:, :12].copy().view("<f4").astype(float)
    return p[np.frombuffer(data[n * BYTES:], "<u2").reshape(-1, 3)]


def together(t):
    """for every triangle the number of the piece it belongs to; triangles with a corner in common are one"""
    _, at = np.unique(np.round(t.reshape(-1, 3), 1), axis=0, return_inverse=True); at = at.reshape(-1, 3); whose = np.arange(at.max() + 1)
    while True:
        low = whose[at].min(1); new = whose.copy(); np.minimum.at(new, at.reshape(-1), np.repeat(low, 3))
        if (new == whose).all(): return whose[at[:, 0]]
        whose = new


def crossing(t, h):
    """where triangles go through the plane of that height: lines"""
    z = t[..., 2]; some = t[(z.min(1) < h) & (z.max(1) >= h)]; out = []
    for q in some:
        cut = []
        for a, b in ((q[0], q[1]), (q[1], q[2]), (q[2], q[0])):
            if (a[2] < h) != (b[2] < h): k = (h - a[2]) / (b[2] - a[2]); cut.append(tuple(a[:2] + (b[:2] - a[:2]) * k))
        if len(cut) == 2: out.append(cut)
    return out


class Sheet:
    def __init__(self, w, h): self.im = Image.new("L", (w, h)); self.d = ImageDraw.Draw(self.im)
    def lines(self, some, wide=1):
        for a, b in some: self.d.line([tuple(a[:2]), tuple(b[:2])], 255, wide)
        return self
    def faces(self, some):
        for q in some: self.d.polygon([(x, y) for x, y in q[:, :2]], 255, 255)
        return self
    def there(self): return np.asarray(self.im) > 0


def distance(there): return ndimage.distance_transform_edt(~there, sampling=(2, 1)) if there.any() else np.full(there.shape, 1e4)


def smaller(a):
    h, w = a.shape; a = np.pad(a, ((0, -h % CELL), (0, -w % CELL)), "edge")
    return a.reshape(a.shape[0] // CELL, CELL, -1, CELL).mean((1, 3))


def rim(t):
    """the edges only one triangle has"""
    seen = {}
    for q in t:
        for a, b in ((0, 1), (1, 2), (2, 0)):
            k = tuple(sorted((tuple(np.round(q[a], 1)), tuple(np.round(q[b], 1))))); seen[k] = seen.get(k, 0) + 1
    return [k for k, n in seen.items() if n == 1]


def flowing(wet, goals):
    """the way to the nearest goal through what is wet, as two pictures"""
    far = np.full(wet.shape, np.inf); heap = [(0., y, x) for y, x in zip(*np.nonzero(goals & wet))]
    for _, y, x in heap: far[y, x] = 0
    steps = [(dy, dx, np.hypot(2 * dy, dx)) for dy in (-1, 0, 1) for dx in (-1, 0, 1) if dy or dx]
    while heap:
        d, y, x = heapq.heappop(heap)
        if d > far[y, x]: continue
        for dy, dx, s in steps:
            v, u = y + dy, x + dx
            if 0 <= v < wet.shape[0] and 0 <= u < wet.shape[1] and wet[v, u] and d + s < far[v, u]:
                far[v, u] = d + s; heapq.heappush(heap, (d + s, v, u))
    ok = np.isfinite(far)
    if not ok.any(): return None
    # what is no water has the value of the water beside it, so that it does not flow along a wall into it
    near = ndimage.distance_transform_edt(~ok, return_distances=False, return_indices=True); f = far[tuple(near)]
    gy, gx = -ndimage.sobel(f, 0) / 2, -ndimage.sobel(f, 1); size = np.maximum(np.hypot(gx, gy), 1e-6)
    weigh = ndimage.gaussian_filter(ok * 1., 2) + 1e-6
    vx, vy = (ndimage.gaussian_filter(g / size * ok, 2) / weigh for g in (gx, gy))
    return np.where(ok, vx, 0), np.where(ok, vy, 0)


def covered(land, x, y, z):
    """is there other ground right above that point?"""
    side = lambda a, b: (b[:, 0] - a[:, 0]) * (y - a[:, 1]) - (b[:, 1] - a[:, 1]) * (x - a[:, 0])
    t = land[(land[..., 2].min(1) > z + .9) & (land[..., 2].max(1) < z + 40)]; e = np.stack([side(t[:, k], t[:, (k + 1) % 3]) for k in range(3)], 1)
    return bool((((e > 0).all(1) | (e < 0).all(1)) & (np.ptp(t[..., 2], axis=1) < 1)).any())


def film(area, n, about, land):
    """the ground of that height as a mesh of its own, a little higher"""
    t = land[(abs(land[..., 2] - about["height"]) < .16).all(1)].copy()
    if "round" in about: x, y, r = about["round"]; t = t[(np.hypot(t[..., 0] - x, 2 * (t[..., 1] - y)) < r + 4).all(1)]
    a, b = t[:, 1] - t[:, 0], t[:, 2] - t[:, 0]
    size = abs(a[:, 0] * b[:, 1] - a[:, 1] * b[:, 0]) / 2; some = size > about.get("least", .25); t, size = t[some], size[some]
    if not len(t): raise SystemExit(f"{area}: there is no ground {about['height']} high for a film")
    k = len(t) // 1000 + 1  # a part of them says enough: each is held against all of the ground
    under = sum(n for q, n in zip(t.mean(1)[::k], size[::k]) if covered(land, *q))
    if under > size[::k].sum() / 2: print(f"{area}: WARNING, most of the film {about['height']} high lies below other ground, nobody will see it", flush=True)
    p = t.reshape(-1, 3).astype("<f4"); p[:, 2] = about["height"] + .8
    rows, index = np.unique(p, axis=0, return_inverse=True)
    if len(rows) > 65535: raise SystemExit(f"{area}: a film of {len(rows)} corners, 65535 are possible")
    data = np.concatenate([rows.view(np.uint8).reshape(-1, 12), np.zeros((len(rows), 4), np.uint8), np.tile(np.array([127, 127, 255, 255], np.uint8), (len(rows), 1))], 1)
    open(f"{area}/film_{n}.bin", "wb").write(data.tobytes() + index.astype("<u2").tobytes())
    lo, hi = np.floor(rows.min(0)).astype(int), np.ceil(rows.max(0)).astype(int); z = about["height"]
    more = "".join(f", {k} = " + ("{ " + ", ".join(map(str, v)) + " }" if isinstance(v, list) else str(v)) for k, v in about.items() if k not in ("height", "least"))
    line = f'    {{ file = "film_{n}.bin", vertices = {len(rows)}, corners = {index.size}, box = {{ {lo[0]}, {int(lo[1] - z) - 1}, {hi[0]}, {int(hi[1] - z) + 1} }}, space = {{ {lo[0]}, {lo[1]}, {lo[2]}, {hi[0]}, {hi[1]}, {hi[2]} }}{more} }},'
    return line, t


def main(area, films={}):
    path = area + "/area.lua"; text = open(path, encoding="utf8", newline="").read()
    text = re.sub(r"^  shores = .*\r?\n|^  under = .*\r?\n|^  films = \{\r?\n(    .*\r?\n)*  \},\r?\n", "", text, flags=re.M); films = films.get(re.split(r"[/\\]", area)[-1], [])
    w, h = (int(re.search(rf"^  {k} = (\d+)", text, flags=re.M)[1]) for k in "wh"); sea = re.search(r"^  sea = .*$", text, flags=re.M)
    fluids = re.findall(r'^ *\{ file = "fluid_\d+\.bin".*$', text, flags=re.M)
    if not sea and not fluids and not films: return print(area + ": nothing flows")
    lines = [m[0] for m in re.finditer(r'^ *\{ file = "high_\d+\.bin".*$', text, flags=re.M)]
    land = np.concatenate([mesh(area, x) for x in lines if "sprite = " not in x and "behind = " not in x])
    lo, hi = land[..., 2].min(1), land[..., 2].max(1)
    pools, falls, streams, level = [], [], [], {}  # (height, triangles), triangles; what is at the same height is one
    if sea: pools.append((number(sea[0], "height")[0], None))
    rows = [film(area, n + 1, about, land) for n, about in enumerate(films)]
    for about, (_, t) in zip(films, rows):
        if "round" not in about: level.setdefault(round(about["height"]), []).append(t)
    for line in fluids:
        t = mesh(area, line); piece = together(t)
        for k in np.unique(piece):
            q = t[piece == k]
            if "fall = true" in line: (streams if 'kind = "stream"' in line else falls).append(q); continue
            middle = q[..., 2].mean(1)
            for z in np.unique(np.round(middle)): level.setdefault(z, []).append(q[np.abs(middle - z) <= .5])
    pools += [(np.concatenate(some)[..., 2].mean(), np.concatenate(some)) for some in level.values()]
    pools.sort(key=lambda p: p[0]); shape = (-(-h // CELL), -(-w // CELL))
    out = np.zeros((*shape, 4), np.uint8); out[..., 0] = out[..., 1] = 255; out[..., 2:] = 128
    for z, t in pools:
        near = land[(lo < z + 2.5) & (hi > z - 2.5)]
        painted = any(abs(z - about["height"]) < .2 for about in films); z0 = z + .3 if painted else z - .5
        flat = near[(near[..., 2].min(1) > z0) & (near[..., 2].max(1) < z + 2.5)]  # the foam that is part of the land
        shore = Sheet(w, h).lines(crossing(near, z + .3 if painted else z)).faces(flat).there(); foot, top, drops = Sheet(w, h), Sheet(w, h), Sheet(w, h)
        for f in streams:
            if -3 < f[..., 2].min() - z < 12: drops.lines([e for e in rim(f) if max(e[0][2], e[1][2]) < f[..., 2].min() + 3], 1)
        for f in falls:
            a, b = f[..., 2].min(), f[..., 2].max()
            if -3 < a - z < 12: foot.lines([e for e in rim(f) if max(e[0][2], e[1][2]) < a + 3], 3)
            if t is not None and abs(b - z) < 6: top.lines([e for e in rim(f) if min(e[0][2], e[1][2]) > b - 3], 5)
        foot, top = foot.there(), top.there(); wet = np.ones((h, w), bool)
        if t is not None:
            wet = Sheet(w, h).faces(t).there()
            shore = shore | wet & ~ndimage.binary_erosion(wet) & (distance(top) > 6)  # over the edge of a fall it goes on
        here = smaller(ndimage.binary_dilation(wet, iterations=CELL) * 1.) > 0
        # what is thin splashes less
        for k, far in ((0, distance(shore)), (1, np.minimum(distance(foot), 2.6 * distance(drops.there())))):
            out[..., k][here] = np.clip(smaller(np.minimum(far, REACH)) / REACH * 255 + .5, 0, 255).astype(np.uint8)[here]
        if t is None or not top.any(): continue
        def small(a): return a[: h // FLOW * FLOW, : w // FLOW * FLOW].reshape(h // FLOW, FLOW, -1, FLOW).max((1, 3))
        for k, v in enumerate(flowing(small(wet), small(top)) or ()):
            v = np.asarray(Image.fromarray(v.astype(np.float32)).resize((shape[1], shape[0]), Image.BILINEAR))
            out[..., 2 + k][here] = np.clip(v * 127 + 128, 1, 255).astype(np.uint8)[here]
    Image.fromarray(out, "RGBA").save(area + "/shores.png", optimize=True)
    at = re.search(r"^  heights = ", text, flags=re.M).start()
    open(path, "w", encoding="utf8", newline="").write(text[:at] + f'  shores = {{ file = "shores.png", cell = {CELL}, reach = {REACH} }},\n' + ("  under = true,\n" if any(f.get("bed") for f in films) else "") + ("  films = {\n" + "\n".join(r[0] for r in rows) + "\n  },\n" if rows else "") + text[at:])
    print(f"{area}: {len(films)} films, {len(pools)} pools, {len(falls)} falls, {shape[1]} x {shape[0]}", flush=True)


if __name__ == "__main__":
    some = sys.argv[1:]; films = {}
    if some[:1] == ["--films"]: films = json.load(open(some[1], encoding="utf8")); some = some[2:]
    for a in some: main(a.rstrip("/\\"), films)
