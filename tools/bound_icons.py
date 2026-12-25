"""Puts the icons of the bandage and the anchor stone together from painted ones in `game/icons`."""

from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

D = str(Path(__file__).resolve().parent.parent / "game/icons") + "/"
cloth = Image.open(D + "cloth.png").convert("RGBA")
stone = Image.open(D + "stone.png").convert("RGBA")
rope = Image.open(D + "rope.png").convert("RGBA")
S = 512
tex = cloth.crop((40, 45, 80, 75)).convert("RGB").resize((S, S), Image.Resampling.BICUBIC)
grain = np.asarray(tex, np.float32)
rng = np.random.default_rng(1)
y, x = np.mgrid[0:S, 0:S]
weave = 1 + 0.07 * np.sin(x * 0.9) * np.sin(y * 0.9)
base = np.clip(grain / grain.mean((0, 1)) * np.array([206, 190, 158]) * weave[..., None], 0, 255)


def blob(mask, shade):
    im = Image.fromarray((np.clip(base * shade[..., None], 0, 255)).astype(np.uint8)).convert("RGBA")
    im.putalpha(mask)
    return im


def ell(box):
    m = Image.new("L", (S, S), 0)
    ImageDraw.Draw(m).ellipse(box, fill=255)
    return m


out = Image.new("RGBA", (S, S))
# body of the roll, lying
m = Image.new("L", (S, S), 0)
d = ImageDraw.Draw(m)
d.rectangle((150, 140, 380, 372), fill=255)
d.ellipse((310, 140, 450, 372), fill=255)
sh = 1.12 - 0.75 * np.abs((y - 225) / 160.0) ** 2.2
sh = np.clip(sh, 0.45, 1.15)
out.alpha_composite(blob(m, sh))
# loose end
m = Image.new("L", (S, S), 0)
ImageDraw.Draw(m).polygon([(200, 340), (400, 330), (470, 430), (270, 446)], fill=255)
out2 = Image.new("RGBA", (S, S))
out2.alpha_composite(blob(m, np.clip(1.02 - 0.25 * (y - 330) / 110.0, 0.6, 1.1)))
out2.alpha_composite(out)
out = out2
# face with its turns
f = ell((80, 140, 220, 372))
r = np.hypot((x - 150) / 70.0, (y - 256) / 116.0)
a = np.arctan2(y - 256, x - 150)
sh = 0.86 + 0.16 * np.sin((r * 6 + a / (2 * np.pi)) * 2 * np.pi)
out.alpha_composite(blob(f, sh))
edge = out.getchannel("A").filter(ImageFilter.MaxFilter(9))
dark = Image.new("RGBA", (S, S), (62, 44, 34, 255))
dark.putalpha(edge)
dark.alpha_composite(out)
box = dark.getbbox()
ic = dark.crop(box)
k = 120 / max(ic.size)
ic = ic.convert("RGBa").resize([round(v * k) for v in ic.size], Image.Resampling.LANCZOS).convert("RGBA")
q = Image.new("RGBA", (128, 128))
q.paste(ic, ((128 - ic.width) // 2, (128 - ic.height) // 2))
q.save(D + "bandage.png")
# anchor: a stone bound with rope, a coil on it
q = Image.new("RGBA", (128, 128))
big = stone.resize((112, 112), Image.Resampling.LANCZOS)
q.alpha_composite(big, (8, 20))
band = np.asarray(rope.crop((22, 58, 92, 74)).resize((112, 15), Image.Resampling.LANCZOS))
al = np.asarray(big.getchannel("A"))
for vertical in (0, 1):
    lay = np.zeros((112, 112, 4), np.uint8)
    for i in range(112):
        bow = int(9 * np.sin(i / 111 * np.pi))
        s = 48 + bow - 4 if not vertical else 46 + bow
        lay[s : s + 15, i] = band[:, i]
    if vertical:
        lay = lay.transpose(1, 0, 2).copy()
    lay[..., 3] = np.minimum(lay[..., 3], al)
    q.alpha_composite(Image.fromarray(lay), (8, 20))
q.alpha_composite(rope.resize((66, 66), Image.Resampling.LANCZOS), (34, 0))
q.save(D + "anchor.png")
