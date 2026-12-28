"""Draws the icons of the later things into `game/icons`, out of the painted ones and simple shapes.

    python island_icons.py [NAME...]

Every shape is a mask that is lit as if it bulged, with a grain and a dark edge, so that it sits
well beside the painted icons that `icons.py` cuts.
"""

import math
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

SIDE = 512
OUT = Path(__file__).resolve().parent.parent / "game/icons"
WOOD = [(48, 28, 18), (122, 76, 44), (196, 142, 92)]
CLAY = [(52, 36, 28), (142, 98, 72), (214, 172, 136)]
STONE = [(40, 40, 42), (112, 110, 108), (196, 194, 186)]
BRONZE = [(56, 28, 10), (178, 112, 42), (255, 222, 134)]
COPPER = [(64, 20, 12), (196, 94, 58), (255, 200, 160)]
BONE = [(92, 74, 52), (206, 188, 152), (252, 244, 222)]
AMBER = [(110, 38, 2), (226, 122, 14), (255, 224, 120)]
TAR = [(6, 5, 6), (28, 24, 25), (112, 108, 116)]
RED = [(66, 6, 8), (172, 26, 24), (248, 130, 100)]
STEEL = [(18, 18, 20), (52, 48, 46), (150, 142, 132)]
ICE = [(74, 112, 142), (170, 206, 226), (250, 254, 255)]


def blank():
    return Image.new("RGBA", (SIDE, SIDE))


def ramp(value, colors):
    """Dark, middle and light colour of a brightness between 0 and 1."""
    value = np.clip(value, 0, 1)[..., None]
    a, b, c = (np.array(v, np.float32) for v in colors)
    return np.where(value < 0.5, a + (b - a) * value * 2, b + (c - b) * (value * 2 - 1))


def blur(field, radius):
    f = np.fft.rfftfreq(SIDE), np.fft.fftfreq(SIDE)[:, None]
    gauss = np.exp(-2 * (math.pi * radius) ** 2 * (f[0] ** 2 + f[1] ** 2))
    return np.fft.irfft2(np.fft.rfft2(field) * gauss, (SIDE, SIDE)).astype(np.float32)


def grain(seed, size, stretch=1.0):
    """Smooth noise about 0 with features of `size` pixels, drawn out along x by `stretch`."""
    random = np.random.default_rng(seed)
    small = random.normal(size=(max(int(SIDE / size), 2), max(int(SIDE / size / stretch), 2))).astype(np.float32)
    image = Image.fromarray(small, "F").resize((SIDE, SIDE), Image.Resampling.BICUBIC)
    return np.asarray(image) / 2


def lit(mask, colors, seed=1, bulge=26, rough=0.10, size=26, stretch=1.0, shine=0.0, facets=0.0, edge=True):
    """A shape, lit from the upper left."""
    m = np.asarray(mask, np.float32) / 255
    # Inside the shape only, a blurred mask is a dome.
    height = (blur(m, bulge) * 1.0 + blur(m, bulge * 0.4) * 0.5) * m
    if facets:
        points = np.random.default_rng(seed).uniform(0, SIDE, (int(facets), 2))
        y, x = np.mgrid[0:SIDE, 0:SIDE]
        near = np.argmin(np.stack([(x - p[0]) ** 2 + (y - p[1]) ** 2 for p in points]), 0)
        tilt = np.random.default_rng(seed + 1).normal(size=len(points))[near] * 0.17
    else:
        tilt = 0.0
    gy, gx = np.gradient(blur(height, 3))
    slope = (gx * 0.65 + gy * 0.9) * bulge * 0.95
    light = 0.50 + slope + tilt + rough * grain(seed, size, stretch) + rough * 0.6 * grain(seed + 7, size / 4, stretch)
    rgb = ramp(light, colors)
    if shine:
        spot = np.clip((slope - 0.16) * 5, 0, 1) ** 2 * shine
        rgb = rgb + (255 - rgb) * spot[..., None]
    if edge:
        # Painted icons have a thin dark line around them.
        line = np.clip(1.6 * (1 - blur(m, 5)) - 0.35, 0, 1)[..., None] * 0.75
        rgb = rgb * (1 - line)
    return Image.fromarray(np.dstack([np.clip(rgb, 0, 255), m * 255]).astype(np.uint8), "RGBA")


def mask(draw):
    image = Image.new("L", (SIDE, SIDE))
    draw(ImageDraw.Draw(image))
    return image.filter(ImageFilter.GaussianBlur(1.2))


def polygon(*points):
    return mask(lambda d: d.polygon(points, fill=255))


def ellipse(x, y, rx, ry):
    return mask(lambda d: d.ellipse((x - rx, y - ry, x + rx, y + ry), fill=255))


def lump(x, y, rx, ry, seed, wild=0.12, count=11):
    """An uneven round shape."""
    random = np.random.default_rng(seed)
    points = []
    for k in range(count):
        a = k * math.tau / count
        r = 1 + random.uniform(-wild, wild)
        points.append((x + math.cos(a) * rx * r, y + math.sin(a) * ry * r))
    return polygon(*points)


def taper(points, wide):
    """A line through points, `wide(t)` thick from its start to its end."""

    def draw(d):
        steps = 160
        for k in range(steps + 1):
            t = k / steps
            # Bezier curve of any degree.
            row = [np.array(p, float) for p in points]
            while len(row) > 1:
                row = [a + (b - a) * t for a, b in zip(row, row[1:])]
            r = wide(t)
            x, y = row[0]
            d.ellipse((x - r, y - r, x + r, y + r), fill=255)

    return mask(draw)


def over(*layers):
    out = blank()
    for layer in layers:
        out.alpha_composite(layer)
    return out


def old(name):
    return Image.open(OUT / f"{name}.png").convert("RGBA").resize((SIDE, SIDE), Image.Resampling.LANCZOS)


def tint(icon, colors, gain=1.0, lift=0.0, part=None):
    """The icon in other colours; `part` says how much of each pixel changes."""
    a = np.asarray(icon, np.float32)
    grey = a[..., :3] @ np.array([0.30, 0.59, 0.11], np.float32) / 255
    rgb = ramp(grey * gain + lift, colors)
    if part is not None:
        rgb = a[..., :3] + (rgb - a[..., :3]) * part[..., None]
    return Image.fromarray(np.dstack([rgb, a[..., 3]]).astype(np.uint8), "RGBA")


def grey_part(icon):
    """Where an icon is of stone: hardly any colour."""
    a = np.asarray(icon, np.float32)[..., :3]
    return np.clip((22 - blur(a.max(2) - a.min(2), 3)) / 9, 0, 1)


def put(icon, x, y, scale=1.0, turn=0.0, flip=False):
    """The icon with its middle at a place, smaller and turned."""
    if flip:
        icon = icon.transpose(Image.Transpose.FLIP_LEFT_RIGHT)
    side = round(SIDE * scale)
    icon = icon.convert("RGBa").resize((side, side), Image.Resampling.LANCZOS)
    icon = icon.rotate(turn, Image.Resampling.BICUBIC, expand=True).convert("RGBA")
    out = blank()
    out.paste(icon, (round(x - icon.width / 2), round(y - icon.height / 2)))
    return out


def spots(icon, colors, seed, share, size, shine=0.0):
    """Stains of another colour on an icon."""
    where = np.clip((grain(seed, size) + grain(seed + 3, size / 2.5) * 0.6 - share) * 9, 0, 1)
    alpha = np.asarray(icon, np.float32)[..., 3] / 255
    layer = tint(icon, colors, 1.15)
    layer.putalpha(Image.fromarray((where * alpha * 255).astype(np.uint8)))
    return over(icon, layer)


def bowl(colors, inside, seed, wide=190, top=210, deep=200, shine=0.0, rim=26):
    """An open vessel, seen a little from above, with something in it."""
    x = 256

    def body(d):
        d.pieslice((x - wide, top - deep, x + wide, top + deep), 0, 180, fill=255)
        d.ellipse((x - wide, top - wide * 0.34, x + wide, top + wide * 0.34), fill=255)

    r = wide - rim
    return over(
        lit(mask(body), colors, seed, 34, 0.09, 40, shine=shine),
        lit(ellipse(x, top, wide, wide * 0.34), [colors[1], colors[2], colors[2]], seed, 8),
        lit(ellipse(x, top + 5, r, r * 0.33), inside, seed + 2, 16, 0.06, 40, 3.0, shine=0.5),
    )


def flame(x, y, scale):
    fire = old("campfire").crop((100, 0, 412, 330))
    square = blank()
    square.paste(fire, (100, 90))
    return put(square, x, y, scale)


def coloured(icon, tone, gain=1.0, lift=0.0):
    return tint(old(icon), tone, gain, lift)


def pick():
    head = taper([(70, 235), (190, 80), (330, 90), (465, 250)], lambda t: 8 + 44 * math.sin(math.pi * t) ** 0.8)
    haft = put(old("stick"), 262, 300, 0.92, 0)
    bind = [lit(taper([(258 + 14 * k, 118 + 16 * k), (306 + 14 * k, 164 + 16 * k)], lambda t: 9), [(60, 42, 20), (164, 126, 74), (222, 190, 132)], k, 7) for k in range(3)]
    return over(put(haft, 230, 285, 1.0), put(lit(head, STONE, 3, 20, 0.05, facets=46), 285, 235, 1.0, -8), *[put(b, 270, 285, 1.0) for b in bind])


def clay():
    tone = [(48, 36, 30), (138, 112, 94), (204, 178, 154)]
    return over(*[lit(lump(x, y, r, r * 0.72, k, 0.10), tone, k, 34, 0.10, 60, shine=0.25) for k, (x, y, r) in enumerate([(170, 190, 118), (345, 205, 125), (250, 325, 150)])])


def bear_hide():
    return coloured("hide", [(14, 9, 7), (62, 42, 30), (150, 112, 80)], 0.95)


def fat():
    """A square block, white as butter."""
    def block(x, y, w, d, h, seed):
        # Seen from above one corner: `w` to the right, `d` to the left, `h` high.
        a, r, l, b = (x, y), (x + w, y + w * 0.5), (x - d, y + d * 0.5), (x + w - d, y + (w + d) * 0.5)
        low = lambda p: (p[0], p[1] + h)
        sides = [([a, r, b, l], (255, 252, 240)), ([l, b, low(b), low(l)], (240, 230, 200)), ([b, r, low(r), low(b)], (214, 198, 160))]
        whole = blank()
        for k, (corners, tone) in enumerate(sides):
            dark = tuple(int(v * 0.88) for v in tone)
            whole = over(whole, lit(polygon(*corners), [dark, tone, (255, 255, 250)], seed + k, 8, 0.05, 60, edge=False))
        return whole
    return block(270, 88, 190, 200, 140, 3)


def great_claw():
    shape = taper([(110, 420), (90, 150), (300, 40), (450, 190)], lambda t: 78 * (1 - t) ** 0.75 + 3)
    root = lump(118, 412, 88, 68, 3, 0.14)
    return over(lit(shape, STEEL, 5, 34, 0.09, 22, 5.0, shine=0.8), lit(root, [(40, 24, 16), (106, 70, 48), (180, 136, 100)], 6, 24, 0.2, 10))


def pine_root():
    tone = [(48, 14, 6), (158, 66, 24), (240, 160, 84)]
    stick = coloured("stick", tone)
    drops = [lit(ellipse(x, y, 15, 24), AMBER, x, 10, shine=0.9) for x, y in [(196, 330), (300, 236), (352, 330)]]
    return over(put(stick, 230, 270, 0.75, 40), put(stick, 266, 250, 0.78, -28), put(stick, 256, 262, 0.85, 5), *drops)


def tar():
    drip = taper([(150, 235), (146, 300), (150, 350)], lambda t: 20 + 6 * t)
    return over(bowl(CLAY, TAR, 11), lit(drip, TAR, 2, 12, shine=0.9))


def charcoal():
    tone = [(4, 4, 5), (34, 32, 33), (130, 126, 126)]
    log = coloured("timber", tone, 0.85, -0.02)
    return over(log, put(coloured("flint", tone, 0.9), 380, 390, 0.42, 60))


def crucible():
    side = polygon((120, 150), (392, 150), (340, 440), (172, 440))
    lip = lit(ellipse(256, 150, 146, 52), CLAY, 4, 12)
    hole = lit(ellipse(256, 156, 112, 36), [(20, 10, 8), (66, 38, 28), (120, 78, 56)], 5, 14, edge=False)
    spout = lit(taper([(380, 150), (420, 140), (436, 130)], lambda t: 26 - 12 * t), CLAY, 6, 12)
    return over(spots(lit(side, CLAY, 9, 40, 0.12, 34), [(20, 14, 12), (70, 50, 42), (130, 100, 84)], 5, 0.35, 90), spout, lip, hole)


def copper_ore():
    return spots(coloured("stone", [(38, 30, 26), (128, 108, 90), (212, 194, 170)]), [(4, 44, 34), (24, 142, 108), (148, 232, 190)], 12, 0.12, 74)


def tin_ore():
    return spots(coloured("stone", [(52, 48, 46), (170, 162, 150), (242, 238, 226)]), [(2, 2, 4), (28, 26, 32), (140, 136, 150)], 31, 0.30, 34)


def bars(tone, seed):
    def bar(x, y):
        top = polygon((x - 130, y), (x + 40, y - 56), (x + 160, y - 14), (x - 10, y + 48))
        front = polygon((x - 130, y), (x - 10, y + 48), (x - 4, y + 118), (x - 146, y + 62))
        side = polygon((x - 10, y + 48), (x + 160, y - 14), (x + 176, y + 48), (x - 4, y + 118))
        dark = [tone[0], tuple((a + b) // 2 for a, b in zip(tone[0], tone[1])), tone[1]]
        return over(lit(front, tone, seed + x, 14, 0.10, 40, 2.0), lit(side, dark, seed + y, 14, 0.10, 40, 2.0), lit(top, [tone[1], tone[2], tone[2]], seed + x + y, 14, 0.10, 40, 2.0, shine=0.4))

    return over(bar(160, 290), bar(330, 330), bar(256, 160))


def cotton():
    leaf = [(44, 26, 14), (124, 84, 46), (196, 152, 98)]
    out = [lit(taper([(256, 500), (240, 400), (250, 300)], lambda t: 13), leaf, 1, 9)]
    for a in (-150, -100, -40, 20, 200):
        x, y = 256 + 190 * math.cos(math.radians(a)), 250 + 175 * math.sin(math.radians(a))
        out.append(lit(taper([(256, 290), (x, y)], lambda t: 34 * (1 - t) + 4), leaf, a % 90, 14))
    puff = [(150, 146, 142), (236, 233, 226), (255, 255, 252)]
    for k, (x, y, r) in enumerate([(165, 235, 92), (345, 230, 95), (256, 150, 98), (205, 320, 82), (315, 318, 84), (256, 238, 84)]):
        out.append(lit(lump(x, y, r, r * 0.92, 50 + k, 0.08, 9), puff, k, 32, 0.12, 16))
    return over(*out)


def abaca():
    return over(put(coloured("fibre", [(92, 62, 26), (214, 184, 124), (255, 246, 214)], 1.25), 256, 256, 1.0, -8))


def cloth(tone, gain=1.0, lift=0.0):
    return coloured("cloth", tone, gain, lift)


def bark():
    return coloured("leather", [(46, 18, 8), (150, 84, 44), (226, 172, 116)], 1.1)


def dyewood():
    return coloured("timber", [(34, 4, 4), (150, 34, 24), (246, 120, 78)], 0.95)


def dye():
    drip = taper([(362, 238), (368, 290), (362, 336)], lambda t: 18 + 6 * t)
    return over(bowl([(34, 24, 20), (120, 92, 70), (204, 176, 146)], RED, 21), lit(drip, RED, 2, 12, shine=0.9))


def resin():
    strip = lit(taper([(190, 40), (150, 250), (200, 470)], lambda t: 86 + 8 * math.sin(t * 9)), WOOD, 8, 34, 0.34, 40, 0.25)
    gum = [taper([(250, 110), (300, 230), (286, 330)], lambda t: 20 + 34 * t), ellipse(210, 250, 40, 58), taper([(180, 330), (196, 400), (190, 440)], lambda t: 14 + 20 * t)]
    return over(strip, *[lit(g, AMBER, k, 26, 0.05, 40, shine=1.0) for k, g in enumerate(gum)])


def amber():
    big = lump(230, 250, 165, 135, 8, 0.16, 9)
    small = lump(400, 380, 70, 56, 5, 0.16, 8)
    fly = lit(taper([(214, 262), (250, 246)], lambda t: 12 - 4 * t), TAR, 1, 6, edge=False)
    fly.putalpha(fly.getchannel("A").point(lambda v: v * 0.55))
    return over(lit(big, AMBER, 5, 46, 0.10, 70, shine=0.25, facets=14), fly, lit(small, AMBER, 6, 24, 0.10, 50, shine=0.25, facets=30))


def whale_bone():
    ribs = [taper([(120 + 90 * k, 420), (60 + 90 * k, 160), (190 + 90 * k, 40), (330 + 60 * k, 100)], lambda t: 27 * (1 - t) + 9) for k in range(2)]
    joint = [lump(130 + 95 * k, 412, 62, 48, 60 + k, 0.12) for k in range(3)]
    return over(*[lit(m, BONE, k, 18, 0.14, 30, 2.0) for k, m in enumerate(ribs + joint)])


def salve():
    lid = lit(taper([(330, 120), (440, 300)], lambda t: 17), WOOD, 4, 10, 0.2, 30, 3.0)
    return over(bowl(CLAY, [(82, 66, 30), (178, 156, 92), (244, 232, 178)], 31, 170, 230, 170), lid)


def draught():
    shell = [(30, 16, 10), (98, 62, 38), (172, 126, 84)]
    steam = [lit(taper([(200 + 70 * k, 150), (160 + 70 * k, 100), (250 + 70 * k, 70), (210 + 70 * k, 10)], lambda t: 9 * (1 - t) + 3), [(190, 190, 190), (225, 225, 225), (250, 250, 250)], k, 6, edge=False) for k in range(2)]
    for s in steam:
        s.putalpha(s.getchannel("A").point(lambda v: v * 0.45))
    return over(bowl(shell, [(26, 18, 4), (104, 78, 22), (196, 168, 80)], 41, 185, 230, 215), *steam)


def pot(inside=None):
    ring = mask(lambda d: d.arc((90, 10, 422, 400), 180, 360, fill=255, width=17))
    body = bowl(COPPER, inside or [(30, 10, 8), (96, 42, 28), (150, 82, 56)], 51, 180, 215, 230, shine=0.5)
    return over(lit(ring, STEEL, 3, 9), body)


def stew():
    base = bowl(WOOD, [(60, 24, 8), (142, 76, 30), (214, 146, 74)], 61, 205, 230, 210)
    bits = [(190, 222, 34, RED), (300, 214, 38, WOOD), (250, 250, 30, [(90, 60, 20), (208, 170, 90), (250, 230, 170)]), (342, 246, 26, RED), (158, 248, 26, [(24, 40, 8), (84, 122, 34), (160, 196, 90)])]
    return over(base, *[lit(lump(x, y, r, r * 0.6, x, 0.15), c, x, 12, 0.1, 20) for x, y, r, c in bits])


def metal(name):
    icon = old(name)
    return tint(icon, BRONZE, 1.25, 0.04, grey_part(icon))


def light_clothes():
    linen = [(110, 92, 66), (220, 206, 176), (255, 252, 238)]
    straw = [(104, 72, 24), (214, 172, 88), (255, 236, 168)]
    shirt = coloured("coat", linen, 1.25, 0.05)
    a = np.asarray(shirt).copy()
    # The hood goes: a hat takes its place.
    a[:118, :, 3] = 0
    hat = [lit(ellipse(256, 128, 170, 44), straw, 3, 16, 0.2, 12, 3.0), lit(mask(lambda d: d.pieslice((176, 20, 336, 220), 180, 360, fill=255)), straw, 4, 24, 0.2, 12, 3.0), lit(taper([(178, 116), (256, 134), (334, 116)], lambda t: 9), RED, 2, 6)]
    return over(put(Image.fromarray(a, "RGBA"), 256, 262, 0.98), *hat)


def bear_coat():
    fur = [(12, 8, 6), (66, 44, 30), (158, 118, 84)]
    random = np.random.default_rng(3)
    coat = coloured("coat", fur, 1.3, 0.04)
    alpha = np.asarray(coat)[..., 3]
    hair = Image.new("L", (SIDE, SIDE))
    light = Image.new("L", (SIDE, SIDE))
    for image, count in ((hair, 1500), (light, 900)):
        d = ImageDraw.Draw(image)
        for x, y in random.integers(0, SIDE, (count * 2, 2)):
            if alpha[y, x] > 200:
                long = random.uniform(10, 22)
                lean = random.normal(0, 0.35) + (x - 256) / 700
                d.line((x, y, x + long * math.sin(lean), y + long * math.cos(lean)), fill=255, width=3)
    dark = Image.new("RGBA", (SIDE, SIDE), (20, 12, 8, 255))
    dark.putalpha(hair.filter(ImageFilter.GaussianBlur(1)).point(lambda v: v * 0.5))
    pale = Image.new("RGBA", (SIDE, SIDE), (150, 108, 72, 255))
    pale.putalpha(light.filter(ImageFilter.GaussianBlur(1)).point(lambda v: v * 0.5))
    rim = lit(mask(lambda d: d.arc((176, 8, 336, 200), 140, 400, fill=255, width=30)), [(40, 26, 18), (140, 100, 68), (214, 172, 128)], 5, 12, 0.35, 10)
    return over(coat, dark, pale, rim)


def crampons():
    sole = lit(lump(256, 226, 200, 92, 4, 0.05, 14), [(34, 18, 10), (116, 68, 40), (192, 134, 92)], 3, 26, 0.12, 30)
    claws = [lit(taper([(x, y), (x + 4, y + 90), (x + 34, y + 160)], lambda t: 25 * (1 - t) + 2), STEEL, x, 12, 0.08, 20, shine=0.8) for x, y in [(110, 250), (186, 290), (270, 296), (350, 278), (412, 240)]]
    strap = [lit(taper([(x, 270), (x + 10, 80), (x + 110, 60), (x + 120, 230)], lambda t: 15), [(60, 40, 20), (160, 122, 72), (222, 190, 134)], x, 9, 0.15, 14) for x in (120, 262)]
    return over(*claws, sole, *strap)


def lamp():
    ring = lit(mask(lambda d: d.arc((186, 8, 326, 148), 150, 390, fill=255, width=15)), BRONZE, 1, 8)
    glass = lit(polygon((176, 180), (336, 180), (362, 400), (150, 400)), AMBER, 2, 60, 0.05, 60, edge=False)
    glow = np.exp(-(((np.mgrid[0:SIDE, 0:SIDE][1] - 256) / 74) ** 2 + ((np.mgrid[0:SIDE, 0:SIDE][0] - 310) / 92) ** 2))
    light = Image.new("RGBA", (SIDE, SIDE), (255, 246, 190, 255))
    light.putalpha(Image.fromarray((glow * 235).astype(np.uint8)))
    frame = [polygon((206, 96), (306, 96), (372, 190), (140, 190)), polygon((132, 392), (380, 392), (398, 460), (114, 460))]
    posts = [taper([(172, 186), (146, 398)], lambda t: 10), taper([(340, 186), (366, 398)], lambda t: 10), taper([(256, 186), (256, 398)], lambda t: 6)]
    return over(ring, glass, light, *[lit(m, BRONZE, k, 14, 0.08, 30, shine=0.6) for k, m in enumerate(posts + frame)])


def karve(rows, tone, gain=1.0):
    """The sailing boat with the part between two heights in other colours."""
    icon = old("karve")
    y = np.mgrid[0:SIDE, 0:SIDE][0]
    part = np.clip((y - rows[0]) / 14, 0, 1) * np.clip((rows[1] - y) / 14, 0, 1)
    return tint(icon, tone, gain, 0.0, part.astype(np.float32))


def tar_hull():
    return karve((300, 520), TAR, 1.15)


def storm_sail():
    ochre = [(66, 36, 10), (182, 120, 46), (248, 212, 140)]
    sail = lit(polygon((92, 100), (420, 100), (446, 200), (432, 320), (400, 420), (256, 392), (112, 420), (80, 320), (66, 200)), ochre, 4, 70, 0.10, 60)
    seams = [lit(taper([(92 + 82 * k, 104), (86 + 85 * k, 250), (112 + 72 * k, 408)], lambda t: 3.5), [ochre[0], ochre[0], ochre[1]], k, 4, edge=False) for k in range(1, 4)]
    reef = [lit(taper([(80 - 6 * k, 190 + 90 * k), (256, 206 + 88 * k), (432 + 6 * k, 190 + 90 * k)], lambda t: 5), BONE, k, 5) for k in range(2)]
    yard = lit(taper([(50, 96), (462, 96)], lambda t: 15), WOOD, 8, 11, 0.2, 40, 4.0)
    ropes = [lit(taper([(p, 412), (q, 492)], lambda t: 6), [(70, 48, 24), (176, 138, 84), (232, 202, 146)], p, 5) for p, q in [(112, 70), (400, 442)]]
    mast = lit(taper([(256, 20), (256, 500)], lambda t: 14), WOOD, 9, 10, 0.2, 40, 0.3)
    return over(mast, sail, *seams, *reef, *ropes, yard)


def pennant():
    pole = lit(taper([(110, 500), (130, 20)], lambda t: 13 - 4 * t), WOOD, 3, 9, 0.2, 40, 0.3)
    flag = polygon(*[(128 + 340 * t, 60 + 26 * math.sin(t * 7) + 74 * t) for t in np.linspace(0, 1, 30)], *[(122 + 346 * t, 250 + 26 * math.sin(t * 7) - 112 * t) for t in np.linspace(1, 0, 30)])
    folds = lit(flag, RED, 5, 60, 0.05, 60)
    x = np.mgrid[0:SIDE, 0:SIDE][1]
    a = np.asarray(folds, np.float32).copy()
    a[..., :3] *= (1 + 0.24 * np.cos((x - 128) / 340 * 7))[..., None]
    return over(Image.fromarray(np.clip(a, 0, 255).astype(np.uint8), "RGBA"), pole)


def stones(rows, tone, seed):
    """Courses of stones: (y, middle, half width, height, count)."""
    out = []
    random = np.random.default_rng(seed)
    for y, x, half, high, count in rows:
        for k in range(count):
            at = x - half + (k + 0.5) * 2 * half / count + random.uniform(-6, 6)
            out.append(lit(lump(at, y, half / count * 1.12, high, int(random.integers(999)), 0.12, 9), tone, int(random.integers(999)), 15, 0.1, 24))
    return over(*out)


def mouth(x, y, wide, high):
    hole = mask(lambda d: (d.pieslice((x - wide, y - high, x + wide, y + high), 180, 360, fill=255), d.rectangle((x - wide, y, x + wide, y + high * 0.5), fill=255)))
    return over(lit(hole, [(16, 6, 4), (70, 18, 6), (190, 70, 20)], 2, 30, 0.1, 30), flame(x, y + high * 0.02, wide / 230))


def kiln():
    dome = mask(lambda d: (d.pieslice((56, 60, 456, 700), 180, 360, fill=255), d.rectangle((56, 378, 456, 420), fill=255)))
    top = lit(ellipse(256, 74, 52, 20), [(8, 5, 4), (40, 24, 18), (90, 60, 44)], 3, 9)
    foot = stones([(430, 256, 220, 38, 8)], STONE, 4)
    return over(lit(dome, CLAY, 6, 70, 0.16, 50), top, foot, mouth(256, 370, 84, 104))


def furnace():
    rows = [(110 + 58 * k, 256, 92 + 17 * k, 36, 3 + k // 3) for k in range(7)]
    chimney = lit(ellipse(256, 76, 88, 28), [(20, 6, 2), (190, 72, 14), (255, 206, 90)], 3, 12)
    return over(lit(polygon((170, 90), (342, 90), (452, 480), (60, 480)), STONE[:1] * 2 + [STONE[1]], 3), stones(rows, [(44, 34, 30), (128, 104, 90), (208, 184, 162)], 8), chimney, mouth(256, 400, 66, 86))


def great_loom():
    return over(put(coloured("loom", [(30, 18, 12), (120, 82, 52), (240, 218, 178)], 1.05), 256, 256, 1.0))


def resin_works():
    return over(put(old("campfire"), 256, 330, 0.72), put(pot(AMBER), 256, 200, 0.68), lit(taper([(50, 490), (150, 40)], lambda t: 13), WOOD, 4, 10, 0.2, 30, 0.3), lit(taper([(462, 490), (362, 40)], lambda t: 13), WOOD, 5, 10, 0.2, 30, 0.3), lit(taper([(110, 62), (402, 62)], lambda t: 13), WOOD, 6, 10, 0.2, 30, 3.0))


def ice_workshop():
    rows = [(400, 256, 210, 40, 6), (330, 256, 200, 38, 5), (262, 256, 176, 36, 5), (198, 256, 138, 34, 4), (142, 256, 84, 28, 3)]
    ribs = [lit(taper([(256 + s * 236, 470), (256 + s * 250, 160), (256 + s * 60, 50)], lambda t: 21 * (1 - t) + 7), BONE, 3, 14, 0.12, 30) for s in (-1, 1)]
    base = lit(mask(lambda d: d.pieslice((52, 106, 460, 760), 180, 360, fill=255)), [ICE[0], ICE[0], ICE[1]], 2, 40)
    return over(base, stones(rows, ICE, 5), mouth(256, 384, 62, 84), *ribs)


ALL = {
    "pick": pick, "clay": clay, "bear_hide": bear_hide, "fat": fat, "great_claw": great_claw, "pine_root": pine_root,
    "tar": tar, "charcoal": charcoal, "crucible": crucible, "copper_ore": copper_ore, "tin_ore": tin_ore,
    "copper": lambda: bars(COPPER, 3), "bronze": lambda: bars(BRONZE, 5), "cotton": cotton, "abaca": abaca,
    "sailcloth": lambda: cloth([(120, 108, 88), (228, 220, 200), (255, 255, 248)], 1.15, 0.05), "bark": bark,
    "dyewood": dyewood, "dye": dye, "resin": resin, "amber": amber,
    "proofed": lambda: cloth([(56, 30, 8), (176, 116, 44), (252, 218, 146)], 1.05), "whale_bone": whale_bone,
    "salve": salve, "draught": draught, "pot": pot, "stew": stew, "bronze_axe": lambda: metal("axe"),
    "bronze_spear": lambda: metal("spear"), "light_clothes": light_clothes, "bear_coat": bear_coat,
    "crampons": crampons, "lamp": lamp, "tar_hull": tar_hull, "storm_sail": storm_sail, "pennant": pennant,
    "kiln": kiln, "furnace": furnace, "great_loom": great_loom, "resin_works": resin_works, "ice_workshop": ice_workshop,
}


def fit(icon):
    """The icon in the middle of a square of 128, with a thin margin."""
    icon = icon.crop(icon.getchannel("A").point(lambda v: 255 if v > 24 else 0).getbbox())
    scale = 120 / max(icon.size)
    size = [max(round(v * scale), 1) for v in icon.size]
    icon = icon.convert("RGBa").resize(size, Image.Resampling.LANCZOS).convert("RGBA")
    square = Image.new("RGBA", (128, 128))
    square.paste(icon, ((128 - size[0]) // 2, (128 - size[1]) // 2))
    return square


if __name__ == "__main__":
    for name in sys.argv[1:] or ALL:
        fit(ALL[name]()).save(OUT / f"{name}.png", optimize=True)
