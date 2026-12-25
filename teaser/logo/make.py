"""Draws the Embrume logo: tile, wordmark and lockups, as SVG with a PNG of each. The tree and the letters are in shapes.json."""
import json, sys, resvg_py
BG, INK, PALE = "#222222", "#222222", "#f1eee4"
FOG, MIST, HAZE = "#97aaaf", "#b0c2c6", "#c5d8dc"
DEEP, SWELL = "#4b636b", "#718990"
SH = json.load(open("shapes.json"))
SIDE = 730

def path(contours):
    return " ".join({"moveTo": "M", "lineTo": "L", "curveTo": "C", "closePath": "Z"}[op] + " ".join(f"{x:g} {y:g}" for x, y in p)
                    for c in contours for op, p in c)

# The fog, from the darker band behind to the paler one before it.
BACK = ("M-10 596 C40 588 90 572 222 551 C300 556 390 592 480 589 C560 586 612 556 611 522 L611 500 L740 500 L740 146 "
        "C700 136 660 132 620 144 C480 184 470 98 330 98 C262 100 220 116 151 131 C108 142 84 176 80 214 L-10 300 Z")
FRONT = ("M-10 233 C48 206 100 202 170 203 C270 206 300 236 390 230 C470 222 520 202 610 204 C668 204 686 214 704 236 "
         "C712 246 722 248 740 254 L740 522 C700 508 678 500 610 508 C560 516 520 520 470 519 C430 516 412 508 411 490 "
         "L543 447 C490 432 440 436 380 446 C330 454 280 452 200 446 C140 436 90 418 50 426 C30 428 10 426 -10 422 Z")
# One sea breaks against the foot of the trunk, before a lower swell.
BEHIND = "M-10 640 C70 628 180 640 270 628 C350 616 400 598 480 604 C570 612 640 632 740 610 L740 740 L-10 740 Z"
WAVE = ("M-10 690 C34 682 64 654 88 620 C108 592 142 578 186 594 C158 596 146 612 152 632 C162 660 214 672 280 666 "
        "C360 658 430 640 520 654 C600 666 670 672 740 658 L740 740 L-10 740 Z")
FOAM = "M-10 690 C34 682 64 654 88 620 C108 592 142 578 186 594 C150 590 128 604 112 634 C88 680 44 712 -10 718 Z"

def tile():
    s = f'<rect width="{SIDE}" height="{SIDE}" fill="{FOG}"/><path d="{BACK}" fill="{MIST}"/><path d="{FRONT}" fill="{HAZE}"/>'
    s += f'<path d="{BEHIND}" fill="{SWELL}"/><path d="{path([SH["tree"]])}" fill="{INK}"/>'
    return s + f'<path d="{WAVE}" fill="{DEEP}"/><path d="{FOAM}" fill="{PALE}"/>'

CAP = 387.1; FOOT = 98.5; HIGH = CAP - FOOT
def e(first, kind=1):
    """The first E begins with the sloping cut, the last ends with the slanted foot."""
    top = {0: "M0 0 L101.5 0", 1: "M0 13 L101.5 -21", 2: "M0 0 L101.5 0", 3: "M0 0 L38.4 -13 L38.4 0 L101.5 0"}[kind] if first else "M0 0 L101.5 0"
    foot = "L98.4 252.7 L98.4 288.6" if first and kind != 2 else "L107.4 252.7 L101.8 288.6"
    return f"{top} L101.5 36.3 L38.4 36.3 L38.4 118.6 L97 118.6 L97 154.1 L38.4 154.1 L38.4 252.7 {foot} L0 288.6 Z"

def word(gap=33, kind=1):
    """The letters as (path, x), their foot at zero, and the width."""
    c, out, x = SH["contours"], [], 0
    for i, l in enumerate("EMBRUME"):
        if l == "E":
            out.append((e(i == 0, kind), x, -HIGH)); x += 101.5 if i else 101.5
        else:
            cs = {"M": [c[10]], "B": c[4:7], "R": c[7:9], "U": [c[9]]}[l]
            xs = [p[0] for k in cs for _, ps in k for p in ps]
            out.append((path(cs), x - min(xs), FOOT)); x += max(xs) - min(xs)
        x += gap
    return out, x - gap + 6

def letters(x, y, fill, **k):
    g, wide = word(**k)
    return f'<g transform="translate({x} {y})" fill="{fill}">' + "".join(f'<path transform="translate({a:.2f} {b:.2f})" d="{d}"/>' for d, a, b in g) + "</g>", wide

def svg(w, h, body):
    return f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 {w:g} {h:g}" width="{w:g}" height="{h:g}"><title>Embrume</title>{body}</svg>'

def save(name, s, scale=1.0):
    open(name + ".svg", "w", encoding="utf-8").write(s)
    open(name + ".png", "wb").write(bytes(resvg_py.svg_to_bytes(svg_string=s, zoom=scale)))

T = f'<defs><clipPath id="t"><rect width="{SIDE}" height="{SIDE}"/></clipPath></defs><g clip-path="url(#t)">{tile()}</g>'
if __name__ == "__main__":
    save("embrume-tile", svg(SIDE, SIDE, T))
    m, wide = letters(20, 320, PALE); save("embrume-word", svg(round(wide) + 40, 340, m))
    x, y = SIDE + 158, 518  # beside the tile, at the height that the letters have in the family's mark
    W = round(x + wide)
    save("embrume-logo-dark", svg(W, SIDE, T + letters(x, y, PALE)[0]))
    save("embrume-logo-light", svg(W, SIDE, T + letters(x, y, BG)[0]))
    save("embrume-logo", svg(W + 200, SIDE + 200, f'<rect width="{W + 200}" height="{SIDE + 200}" fill="{BG}"/><g transform="translate(100 100)">{T}{letters(x, y, PALE)[0]}</g>'))
