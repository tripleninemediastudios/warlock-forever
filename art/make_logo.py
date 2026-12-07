"""Draws art/logo.png (400x400) for the CurseForge page: a glowing purple soul shard.
Pure Python (zlib + struct), no image library needed. Run: py -I art/make_logo.py"""
import math
import os
import struct
import zlib

W = H = 400
CX, CY = 200, 206


def shard(x, y):
    """Signed distance-ish test for a tall diamond (soul shard). <0 inside."""
    dx, dy = abs(x - CX) / 92.0, abs(y - CY) / 150.0
    return dx + dy - 1.0


def facet_shade(x, y):
    """Four facets lit from the top left."""
    left, top = x < CX, y < CY
    if top and left:
        return 1.00
    if top:
        return 0.78
    if left:
        return 0.62
    return 0.45


def mix(a, b, t):
    return tuple(a[i] + (b[i] - a[i]) * t for i in range(3))


def pixel(x, y):
    # background: deep violet to near black
    r = math.hypot(x - CX, y - CY) / 290.0
    bg = mix((46, 18, 72), (8, 5, 14), min(1.0, r))
    d = shard(x, y)
    # outer glow
    if d > 0:
        g = math.exp(-d * 5.5) * 0.85
        return mix(bg, (170, 90, 255), g)
    # inside the shard: violet to magenta from bottom to top, shaded by facet
    t = (y - (CY - 150)) / 300.0
    base = mix((215, 150, 255), (120, 40, 200), t)
    s = facet_shade(x, y)
    c = tuple(v * s for v in base)
    # bright core and a thin bright edge
    core = math.exp(-((x - CX) ** 2 + (y - CY + 30) ** 2) / 1800.0) * 0.55
    c = mix(c, (255, 235, 255), core)
    if d > -0.035:
        c = mix(c, (245, 215, 255), 0.75)
    # the facet ridges
    if abs(x - CX) < 1.2 or abs(y - CY) < 1.2:
        c = mix(c, (255, 240, 255), 0.35)
    return c


def sparkle(img, sx, sy, size):
    for k in range(-size, size + 1):
        for (px, py) in ((sx + k, sy), (sx, sy + k)):
            if 0 <= px < W and 0 <= py < H:
                a = 1.0 - abs(k) / (size + 1.0)
                o = img[py][px]
                img[py][px] = mix(o, (255, 240, 255), a)


def main():
    img = [[pixel(x + 0.5, y + 0.5) for x in range(W)] for y in range(H)]
    for sx, sy, size in ((112, 98, 9), (300, 300, 7), (318, 120, 5), (92, 318, 4)):
        sparkle(img, sx, sy, size)
    raw = b"".join(b"\x00" + bytes(max(0, min(255, int(round(v)))) for p in row for v in p) for row in img)

    def chunk(tag, data):
        c = struct.pack(">I", len(data)) + tag + data
        return c + struct.pack(">I", zlib.crc32(tag + data) & 0xFFFFFFFF)

    png = b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", W, H, 8, 2, 0, 0, 0))
    png += chunk(b"IDAT", zlib.compress(raw, 9)) + chunk(b"IEND", b"")
    out = os.path.join(os.path.dirname(os.path.abspath(__file__)), "logo.png")
    with open(out, "wb") as f:
        f.write(png)
    print("wrote", out)


if __name__ == "__main__":
    main()
