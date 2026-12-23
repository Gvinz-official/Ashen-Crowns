#!/usr/bin/env python3
"""Interface frames, selection rings and the main-menu backdrop (2x art
rework).

- selection_ring / enemy_ring: 48x24 (shown at scale 0.5 under units);
- icon_poi: 9x9 star on the minimap (1 px per cell, kept small);
- console_frame 32x32 (9-slice margin 10), slot_frame 16x16 (margin 4),
  button_* 16x16 (margin 3): screen-space frames, drawn 1:1;
- menu_background: 1280x720, the full viewport, shown 1:1: an ember dusk
  over Asterion with the Town Hall on a hill under the hovering ash crown.
Run after generate_buildings_art.py (the backdrop reuses the Town Hall):
    python3 tools/art/generate_ui_art.py
"""
import math
import random

import numpy as np
from PIL import Image

from ac_kit import BAYER4, OUT_BUILD, OUT_UI, P, ramp, rgb, save
from generate_buildings_art import crown_sprite


def ring(color_hi, color_lo, name):
    w, h = 48, 24
    img = Image.new("RGBA", (w, h))
    px = img.load()
    for y in range(h):
        for x in range(w):
            d = ((x + 0.5 - 24) / 22.5) ** 2 + ((y + 0.5 - 12) / 10.5) ** 2
            if 0.74 <= d <= 1.0:
                top = y < 12
                edge = d > 0.93 or d < 0.79
                c = color_hi if top else color_lo
                if edge:
                    c = tuple(int(v * 0.7) for v in c)
                px[x, y] = c + (255,)
    save(img, OUT_UI / name)


def poi_icon():
    img = Image.new("RGBA", (9, 9))
    px = img.load()
    gold, dark = rgb("#e8cc78"), rgb("#6b4a1e")
    pts = [(4, 0), (4, 1), (3, 2), (4, 2), (5, 2), (0, 3), (1, 3), (2, 3), (3, 3), (4, 3), (5, 3), (6, 3), (7, 3), (8, 3),
           (2, 4), (3, 4), (4, 4), (5, 4), (6, 4), (3, 5), (4, 5), (5, 5), (2, 6), (3, 6), (5, 6), (6, 6), (1, 7), (2, 7),
           (6, 7), (7, 7), (1, 8), (7, 8)]
    for p in pts:
        px[p] = gold + (255,)
    for p in ((4, 3), (4, 4)):
        px[p] = dark + (255,)
    save(img, OUT_UI / "icon_poi.png")


def console_frame():
    """48x48 9-slice, margins 10: iron rim, gold bevel, and a 28x28 centre of
    dark planks that tiles seamlessly (UiStyle tiles it, so big windows get
    an even wood surface instead of stretched blotches)."""
    size, m = 48, 10
    img = Image.new("RGBA", (size, size))
    px = img.load()
    wood = [rgb("#1b130c"), rgb("#21170e"), rgb("#271b11"), rgb("#2d2014")]
    iron = [rgb("#2a2826"), rgb("#45413b"), rgb("#5e5850")]
    gold = [rgb("#6e5326"), rgb("#b08a44"), rgb("#d8b86a")]
    rng = random.Random(5)
    grain = {}
    for y in range(size):
        for x in range(size):
            edge = min(x, y, size - 1 - x, size - 1 - y)
            if edge == 0:
                c = rgb("#0c0806")
            elif edge == 1:
                c = gold[2] if (y == 1 or x == 1) else gold[0]
            elif edge <= 4:
                c = iron[1] if (x + y) % 7 else iron[2]
                if edge == 4:
                    c = iron[0]
            elif edge == 5:
                c = gold[1]
            elif edge < m:
                c = rgb("#0f0a07")
            else:
                # planks 7 px tall (28 = 4 planks), seams dark, grain flecks;
                # everything periodic over the 28 px centre
                u, v = (x - m) % 28, (y - m) % 28
                plank = v // 7
                if v % 7 == 0:
                    c = rgb("#120c07")
                else:
                    key = (u // 2, v)
                    if key not in grain:
                        grain[key] = rng.random()
                    g = grain[key]
                    base = 1 + (plank % 2)
                    c = wood[base + 1] if g > 0.86 else (wood[base - 1] if g < 0.12 else wood[base])
                    if v % 7 == 1:
                        c = wood[min(3, base + 1)]
            px[x, y] = c + (255,)
    for (x, y) in ((3, 3), (size - 4, 3), (3, size - 4), (size - 4, size - 4)):
        px[x, y] = gold[2] + (255,)
    save(img, OUT_UI / "console_frame.png")


def slot_frame():
    size = 16
    img = Image.new("RGBA", (size, size))
    px = img.load()
    for y in range(size):
        for x in range(size):
            edge = min(x, y, size - 1 - x, size - 1 - y)
            if edge == 0:
                c = rgb("#8a6a2e") if (x == size - 1 or y == size - 1) else rgb("#3a2c1a")
            elif edge == 1:
                c = rgb("#080504")
            elif edge == 2:
                c = rgb("#140e0a")
            else:
                c = rgb("#0f0b08")
            px[x, y] = c + (255,)
    save(img, OUT_UI / "slot_frame.png")


BUTTON_STATES = {
    "normal": ("#2b1f15", "#7a6038", "#100b07", "#4a3a22"),
    "hover": ("#3a2a1a", "#c9a44a", "#140e09", "#8a6a2e"),
    "pressed": ("#1a120c", "#100b07", "#a08040", "#e8cc78"),
    "disabled": ("#1a140f", "#3a3024", "#0c0907", "#2a221a"),
}


def button_frames():
    size = 16
    for state, (fill, light, dark, rim) in BUTTON_STATES.items():
        img = Image.new("RGBA", (size, size))
        px = img.load()
        for y in range(size):
            for x in range(size):
                edge = min(x, y, size - 1 - x, size - 1 - y)
                if edge == 0:
                    c = rim
                elif edge == 1:
                    c = light if (x == 1 or y == 1) and x < size - 2 and y < size - 2 else dark
                else:
                    c = fill
                px[x, y] = rgb(c) + (255,)
        save(img, OUT_UI / f"button_{state}.png")


# ---------------------------------------------------------------------------
# menu backdrop
# ---------------------------------------------------------------------------
W, H = 1280, 720
SKY = ["#0e0a16", "#160e1e", "#1e1224", "#2a1626", "#3a1a26", "#4e2024", "#682a22", "#843822", "#a44c24", "#c4662a", "#de8a3a"]


def plateau(arr, by, origin, r0=-0.45, r1=3.45, drop=260):
    """Grassy hilltop under the Town Hall: an iso plateau around the hall's
    footprint (P(0,0) at `origin`, cells 64x32 texels) with a dirt path from
    the door, and an earth slope below its front edges fading into the hill."""
    ox, oy = origin
    rng = random.Random(21)
    grass = np.array([rgb(c) for c in ("#140f12", "#1c1416", "#261b1b", "#30221e", "#3c2b22", "#4a3526")], np.uint8)
    dirt = np.array([rgb(c) for c in ("#1e1412", "#2a1c16", "#3a281c", "#4a3422")], np.uint8)
    slope = np.array([rgb(c) for c in ("#0e080b", "#0e080b", "#120a0d", "#2a1418")], np.uint8)
    h, w = arr.shape[:2]
    ys, xs = np.mgrid[0:h, 0:w]
    sx, sy = xs + 0.5 - ox, ys + 0.5 - oy
    gx = (sx / 64 + sy / 32) / 2
    gy = (sy / 32 - sx / 64) / 2
    noise = np.array([[rng.random() for _ in range(w // 6 + 2)] for _ in range(h // 6 + 2)])
    nz = noise[ys // 6, xs // 6]
    edge = 0.12 * nz
    top = (gx > r0 + edge) & (gx < r1 - edge) & (gy > r0 + edge) & (gy < r1 - edge)
    # slope: pixels below the two front edges (gx = r1 side and gy = r1 side)
    below = np.zeros_like(top)
    for k in range(1, drop):
        up_gx = ((sx) / 64 + (sy - k) / 32) / 2
        up_gy = ((sy - k) / 32 - sx / 64) / 2
        wd = k * 0.0075 * (0.8 + 0.4 * nz)     # widen with depth: sloped hillsides
        hit = (up_gx > r0 - wd) & (up_gx < r1 + wd) & (up_gy > r0 - wd) & (up_gy < r1 + wd) & ~top
        below |= hit
    # grass: darker towards the front, lit rim along the far edges (sunset behind)
    shade = 0.5 - 0.07 * (gx + gy - 3) + (nz - 0.5) * 0.3 + (by - 0.5) * 0.3
    rim = np.minimum(gx - r0, gy - r0) < 0.18
    gi = np.clip((shade * len(grass)).astype(int), 0, len(grass) - 1)
    gi[rim] = len(grass) - 1
    path = (gx > 1.25) & (gx < 1.75) & (gy > 2.8) & ((gx - 1.5) ** 2 * 6 < (gy - 2.6))
    di = np.clip(((0.5 + (nz - 0.5) * 0.6 + (by - 0.5) * 0.4) * len(dirt)).astype(int), 0, len(dirt) - 1)
    # the slope is the hill itself: dark, with a thin lit lip under the edge
    lip = np.zeros_like(top)
    for k in range(1, 4):
        up_gx = (sx / 64 + (sy - k) / 32) / 2
        up_gy = ((sy - k) / 32 - sx / 64) / 2
        lip |= (up_gx > r0) & (up_gx < r1) & (up_gy > r0) & (up_gy < r1)
    si = np.where(lip, 3, np.where(by < 0.15 * nz, 2, 0))
    out = arr[..., :3]
    out[below] = slope[si[below]]
    out[top] = grass[gi[top]]
    out[top & path] = dirt[di[top & path]]
    # grass tufts and a few stones on the plateau
    for _ in range(260):
        x, y = rng.randrange(w), rng.randrange(h)
        if top[y, x] and not path[y, x]:
            c = grass[min(len(grass) - 1, gi[y, x] + 2)]
            for k in range(rng.randint(2, 4)):
                if 0 <= y - k < h:
                    out[y - k, x] = c if k else grass[gi[y, x]]
    for _ in range(14):
        x, y = rng.randrange(w), rng.randrange(h)
        if top[y, x]:
            for dy in range(-2, 2):
                for dx in range(-3, 4):
                    if dx * dx / 9 + dy * dy / 4 <= 1 and 0 <= y + dy < h and 0 <= x + dx < w:
                        out[y + dy, x + dx] = rgb("#4a3e3a") if dy < 0 else rgb("#2a2224")


def menu_background():
    rng = random.Random(4)
    ys, xs = np.mgrid[0:H, 0:W]
    by = BAYER4[ys % 4, xs % 4]
    sky = np.array([rgb(c) for c in SKY], np.uint8)
    f = np.clip(ys / (H * 0.66), 0, 0.999) * len(SKY) + (by - 0.5) * 1.1
    # warm glow around the setting sun behind the hill (right of centre)
    f += np.clip(1 - np.hypot((xs - 400) / 520, (ys - 470) / 260), 0, 1) * 2.2
    img = sky[np.clip(np.floor(f), 0, len(SKY) - 1).astype(int)]
    arr = np.dstack([img, np.full((H, W), 255, np.uint8)])

    def put(x, y, c, a=255):
        if 0 <= x < W and 0 <= y < H:
            arr[y, x, :3] = c
            arr[y, x, 3] = 255

    for _ in range(260):                                   # stars
        x, y = rng.randrange(W), rng.randrange(int(H * 0.32))
        c = rgb("#d8c8b0") if rng.random() < 0.8 else rgb("#fff4dc")
        put(x, y, c)
        if rng.random() < 0.1:
            for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                put(x + dx, y + dy, rgb("#8a7c80"))
    mx, my, mr = 120, 96, 34                              # moon with craters
    for y in range(my - mr, my + mr):
        for x in range(mx - mr, mx + mr):
            d = math.hypot(x - mx, y - my)
            if d < mr:
                lit = (x - mx) * -0.5 + (y - my) * -0.6
                c = rgb("#efe4c8") if lit > -mr * 0.3 else rgb("#d0c2a2")
                if d > mr - 3:
                    c = rgb("#b8a888")
                for (cx, cy, cr) in ((-12, -8, 7), (10, 6, 9), (-4, 18, 5), (16, -16, 4)):
                    if math.hypot(x - mx - cx, y - my - cy) < cr:
                        c = rgb("#c4b494")
                put(x, y, c)
    for y in range(my - mr - 30, my + mr + 30):            # halo
        for x in range(mx - mr - 30, mx + mr + 30):
            d = math.hypot(x - mx, y - my)
            if mr <= d < mr + 30 and (x + y) % 3 == 0 and by[y % H, x % W] < (1 - (d - mr) / 30) * 0.6:
                put(x, y, rgb("#6a4a5a"))

    def ridge(base, amp, freq, color, snow=None, seed=0):
        r = random.Random(seed)
        ph = r.random() * 10
        tops = []
        for x in range(W):
            h = base - (math.sin(x / freq + ph) * amp * 0.55 + math.sin(x / (freq * 0.37) + ph * 2) * amp * 0.3
                        + abs(math.sin(x / (freq * 0.13) + ph * 3)) * amp * 0.15)
            h = int(round(h / 2) * 2)
            tops.append(h)
        for x, h in enumerate(tops):
            for y in range(max(0, h), H):
                c = color
                if snow and y < h + snow[1] and (tops[min(W - 1, x + 2)] > h or by[y % H, x % W] < 0.6):
                    c = snow[0]
                # light from the sunset side: lit left slopes
                if x > 0 and tops[x - 1] > h and y < h + 6:
                    c = tuple(min(255, int(v * 1.25)) for v in c)
                arr[y, x, :3] = c
        return tops

    ridge(390, 110, 140, rgb("#3a2230"), (rgb("#8a6a70"), 10), 1)
    ridge(450, 80, 100, rgb("#2a1824"), (rgb("#5e4450"), 6), 2)
    ridge(520, 50, 70, rgb("#1e1219"), None, 3)
    # forest silhouette with pines
    rr = random.Random(9)
    for k in range(140):
        x0 = rr.randrange(-20, W + 20)
        base = 590 + int(30 * math.sin(x0 / 160)) + rr.randrange(-6, 10)
        hgt = rr.randint(40, 90)
        for y in range(base - hgt, base + 1):
            half = int((y - (base - hgt)) / hgt * hgt * 0.22) + 1
            if ((y - (base - hgt)) % 10) < 3:
                half = max(1, half - 3)
            for x in range(x0 - half, x0 + half + 1):
                put(x, y, rgb("#140c11"))
    for y in range(560, H):                                # the hill
        for x in range(W):
            h = 640 - 120 * math.exp(-((x - 400) / 300) ** 2) - 18 * math.sin(x / 90)
            if y >= h:
                arr[y, x, :3] = rgb("#0e080b") if y > h + 3 else rgb("#2a1418")
    # the Town Hall on the hill: the real sprite, darkened to a dusk silhouette
    hall = Image.open(OUT_BUILD / "town_hall.png").convert("RGBA")
    ha = np.array(hall).astype(float)
    lum = ha[..., :3].mean(-1)
    warm = (ha[..., 0] > 190) & (ha[..., 1] > 110) & (ha[..., 2] < 120)     # lit windows
    out = ha.copy()
    out[..., 0] = ha[..., 0] * 0.22 + 12
    out[..., 1] = ha[..., 1] * 0.16 + 6
    out[..., 2] = ha[..., 2] * 0.2 + 10
    out[warm, :3] = ha[warm, :3]
    rim = (lum > 90) & ~warm                               # sunset rim light on the lit faces
    out[rim, 0] = np.minimum(255, out[rim, 0] + 40)
    out[rim, 1] = np.minimum(255, out[rim, 1] + 14)
    out[ha[..., 3] < 255] = 0
    hall_img = Image.fromarray(out.clip(0, 255).astype(np.uint8), "RGBA")
    hx, hy = 400 - 208, 528 - 356   # the hall's pivot (208, 356) on the hilltop
    plateau(arr, by, (hx + 208, hy + 264))   # P(0, 0) of the hall canvas
    base = Image.fromarray(arr, "RGBA")
    base.alpha_composite(hall_img, (hx, hy))
    arr = np.array(base)
    # crown with glow
    cr, cp = crown_sprite()
    cr = cr.resize((cr.width * 3, cr.height * 3), Image.NEAREST)
    cx, cy = 400, 170
    for y in range(cy - 80, cy + 80):
        for x in range(cx - 140, cx + 140):
            d = math.hypot((x - cx) / 140, (y - cy) / 80)
            if d < 1 and by[y % H, x % W] < (1 - d) * 0.55:
                c = arr[y, x, :3].astype(int)
                arr[y, x, :3] = np.minimum(255, c + np.array([70, 34, 8]))
    base = Image.fromarray(arr, "RGBA")
    base.alpha_composite(cr, (int(cx - cp[0] * 3), int(cy - cp[1] * 3 + 40)))
    arr = np.array(base)
    for _ in range(700):                                   # drifting ash and embers
        x, y = rng.randrange(W), rng.randrange(H)
        if rng.random() < 0.3:
            c = [rgb("#d0541e"), rgb("#ff9a3a"), rgb("#ffe0a0")][rng.randrange(3)]
            put(x, y, c)
            if rng.random() < 0.3:
                put(x + 1, y, c)
        else:
            put(x, y, rgb("#8a7c70"))
    save(Image.fromarray(arr, "RGBA"), OUT_UI / "menu_background.png")


def app_icon():
    """256x256 application icon: the ash crown on a dark carved tile."""
    from generate_buildings_art import crown_sprite
    from ac_kit import ROOT
    S = 64
    img = Image.new("RGBA", (S, S))
    px = img.load()
    for y in range(S):
        for x in range(S):
            edge = min(x, y, S - 1 - x, S - 1 - y)
            corner = min(x, S - 1 - x) + min(y, S - 1 - y)
            if corner < 5:
                continue
            if edge == 0:
                c = rgb("#0c0806")
            elif edge == 1:
                c = rgb("#d8b86a") if (x == 1 or y == 1) else rgb("#6e5326")
            else:
                d = math.hypot(x - 32, y - 34) / 32
                c = rgb("#4a1a10") if d < 0.45 else (rgb("#2a120c") if d < 0.75 else rgb("#170c08"))
            px[x, y] = c + (255,)
    cr, cp = crown_sprite()
    img.alpha_composite(cr, (int(32 - cr.width / 2), int(36 - cp[1] + 6)))
    save(img.resize((256, 256), Image.NEAREST), ROOT / "assets" / "icon.png")


def main():
    app_icon()
    ring(rgb("#e8cc78"), rgb("#8a6a2e"), "selection_ring.png")
    ring(rgb("#e0503c"), rgb("#8a2a20"), "enemy_ring.png")
    poi_icon()
    console_frame()
    slot_frame()
    button_frames()
    menu_background()
    print("UI frames, rings and the menu backdrop written")


if __name__ == "__main__":
    main()
