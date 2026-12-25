"""Draws the icons of the great claw and of bear fat into `game/icons`."""

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

S = 512


def save(im, n):
    im.resize((128, 128), Image.LANCZOS).save(f"game/icons/{n}.png")


rng = np.random.default_rng(3)


def shade(mask, base, light, dark, grain=8):
    h = np.asarray(mask.filter(ImageFilter.GaussianBlur(34)), float) / 255
    a = np.asarray(mask.filter(ImageFilter.GaussianBlur(1.5)), float) / 255
    gy, gx = np.gradient(h)
    l = np.clip(0.5 + (-gx * 0.6 - gy) * -60 * -1, 0, 1)
    c = np.where(l[..., None] > 0.5, np.array(base) + (np.array(light) - base) * ((l - 0.5) * 2)[..., None], np.array(dark) + (np.array(base) - dark) * (l * 2)[..., None])
    n = np.asarray(Image.fromarray(rng.integers(0, 255, (64, 64)).astype(np.uint8)).resize((S, S), Image.BICUBIC), float) / 255 - 0.5
    c = c + n[..., None] * grain
    return Image.fromarray(np.dstack([np.clip(c, 0, 255), a * 255]).astype(np.uint8), "RGBA")


# claw: a crescent, thick at the root
m = Image.new("L", (S, S))
d = ImageDraw.Draw(m)
t = np.linspace(0, 1, 60)
p0, p1, p2 = map(np.array, ((130.0, 400.0), (120.0, 110.0), (430.0, 110.0)))
c = ((1 - t) ** 2)[:, None] * p0 + (2 * t * (1 - t))[:, None] * p1 + (t * t)[:, None] * p2
tg = np.gradient(c, axis=0)
nn = np.stack([-tg[:, 1], tg[:, 0]], 1) / np.linalg.norm(tg, axis=1)[:, None]
w = 62 * (1 - t) ** 0.75
d.polygon([tuple(x) for x in np.vstack([c + nn * w[:, None], (c - nn * w[:, None])[::-1]])], fill=255)
d.ellipse((66, 350, 196, 455), fill=255)
save(shade(m, (74, 62, 52), (196, 172, 136), (26, 21, 18)), "great_claw")
# fat: a few pale lumps
im = Image.new("RGBA", (S, S))
for box in ((70, 210, 300, 430), (230, 180, 450, 420), (150, 90, 370, 300)):
    m = Image.new("L", (S, S))
    d = ImageDraw.Draw(m)
    cx, cy = (box[0] + box[2]) / 2, (box[1] + box[3]) / 2
    a = np.linspace(0, 2 * np.pi, 60, endpoint=False)
    r = 1 + 0.10 * np.sin(3 * a + cx) + 0.06 * np.sin(5 * a + cy)
    d.polygon([(cx + (box[2] - box[0]) / 2 * q * np.cos(b), cy + (box[3] - box[1]) / 2 * q * np.sin(b)) for b, q in zip(a, r)], fill=255)
    im.alpha_composite(shade(m, (226, 206, 164), (250, 240, 214), (158, 118, 84)))
save(im, "bear_fat")
