"""Draws art/icon.png (400x400): an original painted warlock icon in the style of the game's
spell icons: a horned skull with fel-green eyes over purple shadow and green fel fire, in a
beveled icon frame. Needs Pillow and numpy. Run: py art/make_icon.py"""
import os
import numpy as np
from PIL import Image, ImageDraw, ImageFilter

S = 512          # work size; saved at 400
OUT = 400
rng = np.random.default_rng(666)
yy, xx = np.mgrid[0:S, 0:S].astype(np.float32)


def noise(scale, octaves=5, seed=0):
    """Smooth fractal noise in 0..1 (upsampled random grids)."""
    r = np.random.default_rng(seed)
    total = np.zeros((S, S), np.float32)
    amp, norm = 1.0, 0.0
    for o in range(octaves):
        n = max(2, int(scale * 2 ** o))
        g = (r.random((n, n)) * 255).astype(np.uint8)
        up = np.asarray(Image.fromarray(g).resize((S, S), Image.BICUBIC), np.float32) / 255
        total += up * amp
        norm += amp
        amp *= 0.5
    return total / norm


def blur(a, r):
    img = Image.fromarray(np.clip(a * 255, 0, 255).astype(np.uint8))
    return np.asarray(img.filter(ImageFilter.GaussianBlur(r)), np.float32) / 255


def mask(draw_fn, ss=4):
    """Draw a shape at ss x size and shrink it for smooth edges. Returns 0..1."""
    m = Image.new("L", (S * ss, S * ss), 0)
    draw_fn(ImageDraw.Draw(m), ss)
    return np.asarray(m.resize((S, S), Image.LANCZOS), np.float32) / 255


def mix(a, b, t):
    t = t[..., None] if np.ndim(t) == 2 else t
    return a * (1 - t) + b * t


def col(*c):
    return np.array(c, np.float32) / 255


# ------------------------------------------------------------------ background: shadow swirl
cx, cy = S / 2, S / 2
dist = np.hypot(xx - cx, yy - cy) / (S / 2)
ang = np.arctan2(yy - cy, xx - cx)
swirl_n = noise(3, 5, 1)
swirl = np.sin(ang * 3 + dist * 9 + swirl_n * 6) * 0.5 + 0.5
smoke = noise(4, 6, 2)
bg_t = np.clip(swirl * 0.6 + smoke * 0.75 - dist * 0.35, 0, 1)
img = mix(col(14, 4, 30), col(110, 40, 175), bg_t)
img = mix(img, col(190, 110, 255), np.clip(bg_t - 0.6, 0, 1) * 2.0)

# ------------------------------------------------------------------ fel fire rising behind the skull
fn = noise(4, 5, 3)
warp = (noise(6, 4, 4) - 0.5) * 70
flame = np.zeros((S, S), np.float32)
base = 300.0
# (x offset, height, half width at the base)
for ox, h, w in [(-150, 170, 34), (-105, 230, 40), (-55, 280, 46), (0, 300, 52), (55, 270, 46),
                 (108, 225, 40), (152, 165, 34), (-80, 140, 28), (82, 150, 28)]:
    up = np.clip((base - yy) / h, 0, 1)                              # 0 at the base, 1 at the tip
    sway = np.sin(yy / 31 + ox) * 18 * up + warp * up
    half = w * (1 - up) ** 0.8 + 0.5
    t = np.clip(1 - np.abs(xx - (cx + ox) - sway) / half, 0, 1) * np.clip(half / 5, 0, 1)
    flame = np.maximum(flame, t * (0.75 + 0.5 * fn))
flame *= np.clip((base + 10 - yy) / 90, 0, 1) ** 0.7  # fades out softly at the bottom
flame = np.clip(flame * 1.15, 0, 1)
img = mix(img, col(30, 120, 20), np.clip(blur(flame, 8) * 1.3, 0, 0.8))
img = mix(img, col(60, 180, 25), np.clip(flame * 1.4, 0, 0.9))
img = mix(img, col(150, 255, 70), np.clip(flame * 2.2 - 0.9, 0, 1))
img = mix(img, col(235, 255, 190), np.clip(flame * 3.0 - 2.1, 0, 1))


# rising embers
for _ in range(70):
    x, y = rng.uniform(40, S - 40), rng.uniform(30, 300)
    r = rng.uniform(1.2, 3.2)
    d = np.hypot(xx - x, yy - y)
    e = np.clip(1 - d / (r * 3), 0, 1) ** 2
    c = col(170, 255, 90) if rng.random() < 0.7 else col(200, 150, 255)
    img = np.clip(img + e[..., None] * c * 0.8, 0, 1)

# ------------------------------------------------------------------ horns
def bezier(p0, p1, p2, t):
    return ((1 - t) ** 2 * p0[0] + 2 * (1 - t) * t * p1[0] + t * t * p2[0],
            (1 - t) ** 2 * p0[1] + 2 * (1 - t) * t * p1[1] + t * t * p2[1])


def horns(d, ss):
    for side in (-1, 1):
        p0 = (cx + side * 92, 190)
        p1 = (cx + side * 210, 150)
        p2 = (cx + side * 150, 22)
        for i in range(120):
            t = i / 119
            x, y = bezier(p0, p1, p2, t)
            r = 34 * (1 - t) ** 0.9 + 2
            d.ellipse([(x - r) * ss, (y - r) * ss, (x + r) * ss, (y + r) * ss], fill=255)


horn_m = mask(horns)
# ridges along the horn
ridges = 0.5 + 0.5 * np.sin(np.hypot(xx - cx, yy - 120) / 5.5)
h_height = blur(horn_m, 9)
gy, gx = np.gradient(h_height)
h_light = np.clip(0.55 + (-gx * 0.7 - gy * 0.9) * 22, 0, 1.3)
tipward = np.clip((200 - yy) / 170, 0, 1)
horn_col = mix(col(30, 14, 26), col(150, 118, 104), np.clip(h_light * (0.65 + 0.35 * ridges), 0, 1))
horn_col = mix(horn_col, col(225, 205, 180), (tipward * np.clip(h_light - 0.4, 0, 1))[..., None] * 0.8)
horn_col = mix(horn_col, col(20, 8, 18), np.clip((yy - 40) / 200, 0, 1)[..., None] * 0.0 + 0)
# dark drop shadow, then the horns
img = mix(img, col(5, 0, 10), blur(horn_m, 10) * 0.7)
img = mix(img, horn_col, horn_m)


# ------------------------------------------------------------------ skull
def skull(d, ss):
    s = lambda v: [c * ss for c in v]
    d.ellipse(s([cx - 112, 128, cx + 112, 340]), fill=255)                  # cranium
    d.polygon(s([cx - 86, 300, cx + 86, 300, cx + 66, 412, cx - 66, 412]), fill=255)  # jaw
    d.ellipse(s([cx - 104, 270, cx - 40, 330]), fill=255)                   # cheekbones
    d.ellipse(s([cx + 40, 270, cx + 104, 330]), fill=255)


def holes(d, ss):
    s = lambda v: [c * ss for c in v]
    # angry slanted eye sockets
    d.polygon(s([cx - 96, 236, cx - 22, 262, cx - 30, 300, cx - 70, 306, cx - 98, 278]), fill=255)
    d.polygon(s([cx + 96, 236, cx + 22, 262, cx + 30, 300, cx + 70, 306, cx + 98, 278]), fill=255)
    d.polygon(s([cx, 302, cx - 17, 342, cx + 17, 342]), fill=255)           # nose
    d.rounded_rectangle(s([cx - 66, 350, cx + 66, 396]), radius=10 * ss, fill=255)  # mouth


def teeth(d, ss):
    s = lambda v: [c * ss for c in v]
    for i in range(-3, 4):
        x = cx + i * 18
        top = 352 + abs(i) * 2
        d.rounded_rectangle(s([x - 7.5, top, x + 7.5, 371]), radius=4 * ss, fill=255)   # upper
        d.rounded_rectangle(s([x - 7.5, 376, x + 7.5, 394 - abs(i) * 2]), radius=4 * ss, fill=255)  # lower
    for side in (-1, 1):  # fangs
        x = cx + side * 45
        d.polygon(s([x - 8, 360, x + 8, 360, x + side * 2, 388]), fill=255)


sk = mask(skull)
hl = mask(holes)
tm = mask(teeth) * sk
bone = np.clip(np.maximum(sk - hl, tm), 0, 1)
height = blur(bone, 10) + blur(sk, 22) * 0.6
gy, gx = np.gradient(height)
light = np.clip(0.55 + (-gx * 0.9 - gy * 1.1) * 34, 0, 1.4)
grain = noise(14, 3, 7)
bone_col = mix(col(70, 52, 60), col(236, 222, 196), np.clip(light * (0.85 + grain * 0.3), 0, 1))
bone_col = mix(bone_col, col(255, 250, 235), np.clip(light - 1.05, 0, 1) * 2)
# green fel light from below on the jaw and cheeks
bone_col = mix(bone_col, col(120, 220, 60), np.clip((yy - 300) / 160, 0, 1)[..., None] * 0.25)
img = mix(img, col(4, 0, 8), blur(sk, 14) * 0.75)                            # drop shadow
rim = np.clip(blur(bone, 3) - blur(bone, 9), 0, 1) * np.clip((cx - xx) / 120, 0, 1)
img = mix(img, bone_col, bone)
img = np.clip(img + (rim * 1.8)[..., None] * col(170, 90, 255), 0, 1)
# inside the holes: deep dark
inner = sk * hl * (1 - tm)
img = mix(img, col(12, 2, 14), inner)

# ------------------------------------------------------------------ glowing fel eyes
for ex in (cx - 58, cx + 58):
    d = np.hypot((xx - ex) / 1.25, yy - 278)
    glow = np.clip(1 - d / 34, 0, 1) ** 1.6
    hot = np.clip(1 - d / 11, 0, 1)
    img = mix(img, col(90, 255, 40), glow * 0.95)
    img = mix(img, col(240, 255, 200), hot)
    halo = np.clip(1 - d / 70, 0, 1) ** 2 * 0.45
    img = np.clip(img + halo[..., None] * col(60, 200, 30), 0, 1)

# ------------------------------------------------------------------ icon frame (beveled, vignette)
edge = np.minimum(np.minimum(xx, yy), np.minimum(S - 1 - xx, S - 1 - yy))
vign = np.clip(1 - dist * 0.55, 0.35, 1) ** 1.2
img = img * vign[..., None]
bevel = np.clip(1 - edge / 14, 0, 1)
tl = ((xx + yy) < S).astype(np.float32)
img = mix(img, col(205, 175, 255), bevel * tl * 0.35)
img = mix(img, col(0, 0, 0), bevel * (1 - tl) * 0.55)
img = mix(img, col(0, 0, 0), (edge < 4).astype(np.float32))

out = Image.fromarray((np.clip(img, 0, 1) * 255).astype(np.uint8)).resize((OUT, OUT), Image.LANCZOS)
here = os.path.dirname(os.path.abspath(__file__))
out.save(os.path.join(here, "icon.png"))
print("saved", os.path.join(here, "icon.png"))
