# Writes a texture as BC1 (DXT1) with all its smaller pictures, in a .dds file that LÖVE loads. That takes an eighth of the
# memory and need not be unpacked, for small devices such as the PS Vita. The exporter uses it; for pictures that are there
# already (needs numpy and Pillow):
#   python tools/places3d/bc1.py low_1.jpg low_2.jpg     writes low_1.dds and low_2.dds beside them
import struct, sys
import numpy as np

def blocks(rgb):
    h, w, _ = rgb.shape
    rgb = np.pad(rgb, ((0, -h % 4), (0, -w % 4), (0, 0)), mode="edge").astype(np.float32)
    H, W, _ = rgb.shape
    b = rgb.reshape(H // 4, 4, W // 4, 4, 3).transpose(0, 2, 1, 3, 4).reshape(-1, 16, 3)
    mean = b.mean(1, keepdims=True); d = b - mean
    # the line through the colours of a block along which they differ most, and its two ends
    axis = np.ones((len(b), 3), np.float32) + (d ** 2).sum(1) * 1e-3; cov = np.einsum("nij,nik->njk", d, d)
    for _ in range(8):
        axis = np.einsum("njk,nk->nj", cov, axis) + 1e-6; axis /= np.linalg.norm(axis, axis=1, keepdims=True)
    t = np.einsum("nij,nj->ni", d, axis)
    ends = [mean[:, 0] + axis * k[:, None] for k in (t.max(1), t.min(1))]
    def code(c):
        q = np.clip(np.round(c * np.array([31, 63, 31]) / 255), 0, [31, 63, 31]).astype(np.uint32)
        return q[:, 0] << 11 | q[:, 1] << 5 | q[:, 2]
    def colour(v): return np.stack([(v >> 11) * 255 / 31, (v >> 5 & 63) * 255 / 63, (v & 31) * 255 / 31], -1)
    def pick(p, q):  # the first has to be the larger one, or the fourth colour is a hole
        p, q = np.maximum(p, q), np.minimum(p, q); a, z = colour(p), colour(q)
        table = np.stack([a, z, (2 * a + z) / 3, (a + 2 * z) / 3], 1)
        far = ((b[:, :, None] - table[:, None]) ** 2).sum(-1); n = far.argmin(-1); n[p == q] = 0
        return p, q, n, np.take_along_axis(far, n[..., None], -1).sum((1, 2))
    best = pick(*map(code, ends))
    # once more with the ends that fit best to what was chosen
    share = np.array([1, 0, 2 / 3, 1 / 3], np.float32)[best[2]]; rest = 1 - share
    aa, bb, ab = (share ** 2).sum(1), (rest ** 2).sum(1), (share * rest).sum(1); det = aa * bb - ab ** 2
    x, y = np.einsum("ni,nij->nj", share, b), np.einsum("ni,nij->nj", rest, b); ok = det > 1e-3; det[~ok] = 1
    p = (x * bb[:, None] - y * ab[:, None]) / det[:, None]; q = (y * aa[:, None] - x * ab[:, None]) / det[:, None]
    p[~ok], q[~ok] = ends[0][~ok], ends[1][~ok]
    again = pick(code(p), code(q)); better = again[3] < best[3]
    p, q = np.where(better, again[0], best[0]), np.where(better, again[1], best[1]); n = np.where(better[:, None], again[2], best[2])
    out = np.zeros(len(b), dtype=[("p", "<u2"), ("q", "<u2"), ("n", "<u4")])
    out["p"], out["q"] = p, q; out["n"] = (n.astype(np.uint32) << (2 * np.arange(16, dtype=np.uint32))).sum(1, dtype=np.uint32)
    return out.tobytes()

# rgb: rows from top to bottom, 0 to 255; its sides are powers of two
def write(rgb, path):
    h, w, _ = rgb.shape; levels, first = [], None
    rgb = rgb.astype(np.float32)
    while True:
        levels.append(blocks(rgb))
        if rgb.shape[0] == 1 and rgb.shape[1] == 1: break
        a, b = rgb.shape[0] // 2 or 1, rgb.shape[1] // 2 or 1
        rgb = rgb[:a * 2 or 1, :b * 2 or 1].reshape(a, -1, b, rgb.shape[1] // b, 3).mean((1, 3))
    head = struct.pack("<7I44x", 124, 0xA1007, h, w, len(levels[0]), 0, len(levels))
    with open(path, "wb") as f:
        f.write(b"DDS " + head + struct.pack("<2I", 32, 4) + b"DXT1" + bytes(20) + struct.pack("<I", 0x401008) + bytes(16) + b"".join(levels))

if __name__ == "__main__":
    from PIL import Image
    for name in sys.argv[1:]: write(np.asarray(Image.open(name).convert("RGB")), name.rsplit(".", 1)[0] + ".dds")
