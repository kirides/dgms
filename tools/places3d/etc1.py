# Writes a texture as ETC1 with all its smaller pictures, in a .ktx file that LÖVE loads: as large as the .dds of bc1.py, for
# phones whose graphics chip does not know BC1. For the compressed textures of whole areas (needs numpy and Pillow):
#   python tools/places3d/etc1.py PACK/area...     from the .jpg beside each .dds, puts the .ktx in its place in area.lua
import os, re, struct, sys
import numpy as np

STEPS = np.array([[2, 8], [5, 17], [9, 29], [13, 42], [18, 60], [24, 80], [33, 106], [47, 183]], np.float32)
STEPS = np.concatenate([STEPS, -STEPS], 1)  # in the order of their two bits
HALF = np.arange(16).reshape(4, 4)  # row, column
HALVES = [(HALF[:, :2].ravel(), HALF[:, 2:].ravel()), (HALF[:2].ravel(), HALF[2:].ravel())]  # beside each other, above each other


def wide(q, bits): return q << 3 | q >> 2 if bits == 5 else q << 4 | q


def half(px, base):
    """the table and the step of each px that come nearest: px n 8 3, base n 3"""
    far = np.stack([((px[:, :, None] - np.clip(base[:, None, None] + s[None, None, :, None], 0, 255)) ** 2).sum(-1) for s in STEPS], 1)
    pick = far.argmin(-1); err = far.min(-1).sum(-1); t = err.argmin(1); n = np.arange(len(px))
    return t, pick[n, t], err[n, t]


def some(b):
    best = np.full(len(b), np.inf, np.float32); out = np.zeros((len(b), 2), np.uint32); n = len(b)
    for flip, parts in enumerate(HALVES):
        px = [b[:, w] for w in parts]; mean = [x.mean(1) for x in px]
        five = [np.clip(np.round(m * 31 / 255), 0, 31).astype(int) for m in mean]; d = five[1] - five[0]
        near = ((d >= -4) & (d <= 3)).all(1)[:, None]  # else each has 4 bits a channel
        four = [np.clip(np.round(m * 15 / 255), 0, 15).astype(int) for m in mean]
        got = [half(px[k], np.where(near, wide(five[k], 5), wide(four[k], 4)).astype(np.float32)) for k in (0, 1)]
        byte = np.where(near, five[0] << 3 | d & 7, four[0] << 4 | four[1]).astype(np.uint32)
        high = byte[:, 0] << 24 | byte[:, 1] << 16 | byte[:, 2] << 8 | got[0][0].astype(np.uint32) << 5 | got[1][0].astype(np.uint32) << 2 | near[:, 0].astype(np.uint32) << 1 | flip
        low = np.zeros(n, np.uint32)
        for k in (0, 1):
            for i, w in enumerate(parts[k]):
                at = int(w % 4 * 4 + w // 4); v = got[k][1][:, i].astype(np.uint32)  # column by column
                low |= (v & 1) << at | (v >> 1) << (16 + at)
        err = got[0][2] + got[1][2]; ok = err < best
        best[ok] = err[ok]; out[ok, 0], out[ok, 1] = high[ok], low[ok]
    return out.astype(">u4").tobytes()


def blocks(rgb):
    h, w, _ = rgb.shape; rgb = np.pad(rgb, ((0, -h % 4), (0, -w % 4), (0, 0)), mode="edge"); H, W, _ = rgb.shape
    b = rgb.reshape(H // 4, 4, W // 4, 4, 3).transpose(0, 2, 1, 3, 4).reshape(-1, 16, 3)
    return b"".join(some(b[k:k + 8192]) for k in range(0, len(b), 8192))


# rgb: rows from top to bottom, 0 to 255; its sides are powers of two
def write(rgb, path):
    h, w, _ = rgb.shape; levels = []; rgb = rgb.astype(np.float32)
    while True:
        levels.append(blocks(rgb))
        if rgb.shape[0] == 1 and rgb.shape[1] == 1: break
        a, b = rgb.shape[0] // 2 or 1, rgb.shape[1] // 2 or 1
        rgb = rgb.reshape(a, -1, b, rgb.shape[1] // b, 3).mean((1, 3))
    with open(path, "wb") as f:
        f.write(b"\xabKTX 11\xbb\r\n\x1a\n" + struct.pack("<13I", 0x04030201, 0, 1, 0, 0x8D64, 0x1907, w, h, 0, 0, 1, len(levels), 0))
        for l in levels: f.write(struct.pack("<I", len(l)) + l)


def one(name):
    from PIL import Image
    write(np.asarray(Image.open(name + ".jpg").convert("RGB")), name + ".ktx"); os.remove(name + ".dds")


if __name__ == "__main__":
    from concurrent.futures import ProcessPoolExecutor
    names = [f"{a}/{n[:-4]}" for a in sys.argv[1:] for n in os.listdir(a) if n.endswith(".dds")]
    with ProcessPoolExecutor(8) as pool: list(pool.map(one, names))
    for a in sys.argv[1:]:
        path = a + "/area.lua"; text = open(path, encoding="utf8", newline="").read()
        open(path, "w", encoding="utf8", newline="").write(re.sub(r'(compressed = "[^"]+)\.dds"', r'\1.ktx"', text))
    print(len(names), "textures")
