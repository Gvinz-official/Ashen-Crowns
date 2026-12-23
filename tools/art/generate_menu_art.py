#!/usr/bin/env python3
"""Procedural PLACEHOLDER backdrop for the main menu: 640x360 pixel art
(shown x2): an ember dusk over Asterion — banded sky, a pale moon, three
mountain ridges, the Town Hall's silhouette on a hill with lit windows,
a hovering ash crown and drifting ash.

Run from tools/art:  python3 generate_menu_art.py
"""
import math
import random

from PIL import Image

from generate_placeholder_art import rgb
from generate_settlement_art import OUT_UI

W, H = 640, 360
SKY = [rgb(c) for c in ("#120c18", "#1c1222", "#2a1626", "#3e1c24", "#5a2420", "#7a3420", "#a04a22", "#c86a2a")]
RIDGES = [rgb("#2a1a24"), rgb("#1e1218"), rgb("#140c10")]
GOLD = (rgb("#8a6a2e"), rgb("#c9a44a"), rgb("#e8cc78"))
EMBER = (rgb("#d0541e"), rgb("#ff9a3a"), rgb("#ffe0a0"))


def ridge(px, rng, base, amp, color, seed_freq):
    phase = rng.random() * 10
    for x in range(W):
        h = base - (math.sin(x / seed_freq + phase) * amp * 0.6 + math.sin(x / (seed_freq * 0.37) + phase * 2) * amp * 0.4)
        h = int(round(h / 2) * 2)   # chunky steps
        for y in range(max(0, h), H):
            px[x, y] = color + (255,)


def main():
    rng = random.Random(4)
    img = Image.new("RGBA", (W, H), (0, 0, 0, 255))
    px = img.load()
    for y in range(H):
        band = min(int(y / (H * 0.62) * len(SKY)), len(SKY) - 1)
        for x in range(W):
            # dithered band edges
            b = band
            if band > 0 and (x + y) % 2 == 0 and (y % int(H * 0.62 / len(SKY))) < 2:
                b = band - 1
            px[x, y] = SKY[b] + (255,)
    for _ in range(90):   # stars in the upper sky
        x, y = rng.randrange(W), rng.randrange(int(H * 0.3))
        px[x, y] = rgb("#d8c8b0") + (255,)
    mx, my, mr = 70, 60, 18   # moon (left: the title stands on the right)
    for y in range(my - mr, my + mr):
        for x in range(mx - mr, mx + mr):
            d = math.hypot(x - mx, y - my)
            if d < mr:
                px[x, y] = (rgb("#e8dcc0") if d < mr - 3 or (x + y) % 3 else rgb("#c8b898")) + (255,)
    ridge(px, rng, 230, 40, RIDGES[0], 70)
    ridge(px, rng, 270, 30, RIDGES[1], 50)
    # the hill with the Town Hall silhouette
    for x in range(W):
        h = int(300 - 46 * math.exp(-((x - 200) / 120) ** 2))
        for y in range(h, H):
            px[x, y] = RIDGES[2] + (255,)
    hall = [(150, 254, 250, 254), (160, 214, 240, 254), (168, 196, 232, 214), (176, 184, 224, 196), (186, 176, 214, 184)]
    for x0, y0, x1, y1 in hall:
        for y in range(y0, y1):
            for x in range(x0, x1):
                px[x, y] = RIDGES[2] + (255,)
    for x in range(222, 228):   # chimney
        for y in range(170, 196):
            px[x, y] = RIDGES[2] + (255,)
    for wx in (172, 190, 208, 226):   # lit windows
        for y in range(226, 236):
            for x in range(wx, wx + 5):
                px[x, y] = (EMBER[1] if y > 228 else EMBER[2]) + (255,)
    for y in range(240, 254):   # the door
        for x in range(196, 206):
            px[x, y] = EMBER[0] + (255,)
    # hovering ash crown over the hill
    crown = [
        "....y.......y.......y....",
        "...yGy.....yGy.....yGy...",
        "...GgG.....GgG.....GgG...",
        "...GggG...GGgGG...GggG...",
        "..GGgggGGGGgggGGGGgggGG..",
        "..GgggggggggeggggggggggG.",
        "..GoooGooooGaGooooGoooG..",
        "..GGGGGGGGGGGGGGGGGGGGG..",
        "...ooooooooooooooooooo...",
    ]
    cols = {"y": EMBER[2], "g": GOLD[2], "G": GOLD[1], "o": rgb("#3a2f2a"), "e": EMBER[2], "a": EMBER[1]}
    cx, cy, s = 200 - 25, 116, 2
    for yy, row in enumerate(crown):
        for xx, ch in enumerate(row):
            if ch in cols:
                for dy in range(s):
                    for dx in range(s):
                        px[cx + xx * s + dx, cy + yy * s + dy] = cols[ch] + (255,)
    for i in range(-16, 17):   # glow under the crown
        y = cy + len(crown) * s + 4 + abs(i) // 5
        px[200 + i, y] = EMBER[0] + (255,)
    for _ in range(260):   # drifting ash and embers
        x, y = rng.randrange(W), rng.randrange(H)
        c = EMBER[rng.randrange(3)] if rng.random() < 0.25 else rgb("#8a7c70")
        px[x, y] = c + (255,)
    img.save(OUT_UI / "menu_background.png")
    print("menu backdrop written")


if __name__ == "__main__":
    main()
