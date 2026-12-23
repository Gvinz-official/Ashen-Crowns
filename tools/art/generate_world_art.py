#!/usr/bin/env python3
"""World objects (2x art rework): the neutral gold mine (full / depleted),
ancient ruins, the abandoned mine entrance and the carried-load sprites.

Sizes (2x the old ones, shown at scale 0.5):
  gold_mine(_depleted) 424x360, pivot (212, 244) -- footprint centre
  ruins 240x192, pivot (120, 128) | mine_entrance 128x104, pivot (64, 80)
  carry_logs 20x12 | carry_gold 20x14
Run:  python3 tools/art/generate_world_art.py
"""
import math
import random

from PIL import Image

from ac_iso import (save_fx, LIT, SHADE, TOP, Iso, _h, _sub, flagstones, flat, overlay, stone, tone)
from ac_kit import OUT_ENV, OUT_UNITS, P, Raster, ramp, rgb, save, shadow_ellipse
from generate_terrain_art import faceted_rock

GOLD_ORE = ramp("#5a3a10", "#7a5418", "#b8862c", "#e2b84a", "#fbe08a", "#fff6cf")
ROCK = ramp("#1e1a16", "#2e2822", "#463e36", "#5e554a", "#776c5e", "#8e8372", "#a69a88", "#bcb19e")
BEAM = ramp("#22160c", "#3a2718", "#563a24", "#71502f", "#8a6640", "#a07a50")
STEEL = P["steel"]
DARK = ramp("#060504", "#0f0b09", "#1b1511", "#2a201a")

W, H = 212, 180
OX, OY = 106, 74
STEP = 0.32
PEAK = (1.05, 0.85)
LANE = (0.82, 2.02, 1.58)


def rock_tex(shade, seed, vein=None):
    """Layered rock: strata 8-14 texels, slabs of random length, dark cracks,
    a lit top edge per slab and optional gold veins."""
    rng = random.Random(seed)
    rows = []
    t = 0
    while t < 420:
        hgt = rng.randint(8, 14)
        cuts, s = [], rng.randint(-16, 0)
        while s < 520:
            cuts.append((s, 2 + rng.randrange(4)))
            s += rng.randint(22, 50)
        rows.append((t, hgt, cuts))
        t += hgt

    def tex(s, t, la, lb):
        if vein:
            s0, s1, t0, slope = vein
            if s0 <= s < s1:
                y = t0 + slope * (s - s0) + (2 if (int(s - s0) // 6) % 2 else 0)
                if abs(t - y) < 1.2:
                    return GOLD_ORE[4] if int(s) % 9 == 2 else GOLD_ORE[3]
                if 1.2 <= y - t < 2.6:
                    return GOLD_ORE[1]
        if t > lb - 2:
            return tone(ROCK, 6, shade)
        for (r0, hgt, cuts) in rows:
            if r0 <= t < r0 + hgt:
                if int(t) == r0:
                    return tone(ROCK, 0, shade)
                ci = cuts[0][1]
                for (c0, cc) in cuts:
                    if s >= c0:
                        ci = cc
                        if int(s) in (int(c0), int(c0) + 1):
                            return tone(ROCK, 1, shade)
                if int(t) == r0 + hgt - 1:
                    ci += 1
                if _h(seed, int(s), int(t)) < 0.05:
                    ci -= 1
                return tone(ROCK, ci, shade)
        return tone(ROCK, 3, shade)
    return tex


def top_tex(seed, moss=True):
    def tex(s, t, la, lb):
        k = (int(s) // 8, int(t) // 6)
        r = _h(seed, *k)
        if moss and r < 0.14:
            return P["moss"][2 + (_h(seed + 1, int(s), int(t)) > 0.5)]
        if int(s) % 8 == 0 and _h(seed + 2, int(t)) < 0.3:
            return ROCK[3]
        return ROCK[5 + (r > 0.6)]
    return tex


def adit(depleted):
    def f(s, t, w, h):
        si, ti = int(s), int(h - 1 - t)
        post = si < 6 or si >= w - 6
        lintel = ti < 6
        if post or lintel:
            if lintel:
                return BEAM[4] if ti < 2 else BEAM[2] if ti < 5 else BEAM[0]
            return BEAM[4] if si in (0, 1, int(w) - 6, int(w) - 5) else BEAM[2] if si % 6 < 4 else BEAM[1]
        if depleted:
            if (ti - 8) % 12 in (0, 1, 2, 3) or abs((si - 6) - (ti - 6) * (w - 12) / (h - 6)) < 2.0:
                return BEAM[3] if (ti - 8) % 12 == 0 else BEAM[2]
            if ti > h - 9:
                return ROCK[3 + (si * 7 + ti * 3) % 3]
            return DARK[2]
        depth = min(si - 6, w - 7 - si, ti - 6)
        return DARK[3] if depth < 2 else DARK[2] if depth < 6 else DARK[1] if depth < 10 else DARK[0]
    return f


def hill_columns(rng):
    cols = []
    y = 0.1
    while y < 2.9 - 1e-6:
        x = 0.1
        while x < 2.9 - 1e-6:
            cx, cy = x + STEP / 2, y + STEP / 2
            d = ((cx - PEAK[0]) ** 2 + ((cy - PEAK[1]) * 1.15) ** 2) ** 0.5
            h = 60 * max(0.0, 1 - d / 2.05) + rng.uniform(-5, 6)
            if cx + cy > 4.4:
                h *= 0.6
            h = int(max(rng.choice((3, 5, 7, 9)), h) // 3 * 3)
            in_lane = LANE[0] <= cx <= LANE[1] and cy >= LANE[2]
            if not in_lane:
                cols.append((x, y, h))
            x += STEP
        y += STEP
    return cols


def draw_rails(c, x0, x1, y0, y1, depleted):
    y = y0
    while y < y1:
        c.line(c.P(x0 - 0.08, y), c.P(x1 + 0.08, y), BEAM[2] if not depleted else BEAM[1], 3)
        y += 0.13
    if not depleted:
        for x in (x0, x1):
            c.line(c.P(x, y0), c.P(x, y1), STEEL[4], 1)
            c.line((c.P(x, y0)[0], c.P(x, y0)[1] + 1), (c.P(x, y1)[0], c.P(x, y1)[1] + 1), STEEL[1], 1)


def gold_heap(c, center, rx=18, hgt=12, seed=1):
    R = Raster(int(rx * 2 + 6), int(hgt * 2 + 6))
    g = R.m(GOLD_ORE)
    rng = random.Random(seed)
    cx, by = R.w / 2, R.h - 3
    for k in range(int(rx * 1.6)):
        a = rng.random()
        x = cx + rng.uniform(-rx, rx) * (1 - a * 0.7)
        y = by - a * hgt - rng.uniform(0, 2)
        R.ellipse(x, y, rng.uniform(1.6, 3.0), rng.uniform(1.3, 2.4), g)
    img = R.to_image(outline=False)
    c.paste(img, center, (cx, by))


def draw_cart(c, x0, y0, depleted):
    x1, y1 = x0 + 0.42, y0 + 0.3
    if depleted:
        c.box(x0, y0, x1, y1, 0, 6, lambda s, t, la, lb: BEAM[2] if int(s) % 8 else BEAM[0],
              lambda s, t, la, lb: BEAM[1], flat(DARK[3]), ao=False)
        return
    for (wx, wy) in ((x0 + 0.08, y1), (x1 - 0.08, y1)):
        p = c.P(wx, wy, 2)
        for dy in range(-3, 4):
            for dx in range(-3, 4):
                d = dx * dx + dy * dy
                if d <= 10:
                    c.put(p[0] + dx, p[1] + dy, STEEL[3] if d <= 2 else STEEL[0])
    pl = lambda shade: (lambda s, t, la, lb: tone(BEAM, 1, shade) if int(t) in (0, 1) or int(s) % 10 == 0 else tone(BEAM, 3 + (int(t) > lb - 3), shade))
    c.box(x0, y0, x1, y1, 2, 9, pl(LIT), pl(SHADE), flat(DARK[3]), ao=False)
    for z in (3, 8):
        c.line(c.P(x0, y1, z), c.P(x1, y1, z), STEEL[2], 1)
    top = c.P((x0 + x1) / 2, (y0 + y1) / 2, 9)
    gold_heap(c, (top[0], top[1] + 4), 19, 12, 5)


def draw_hoist(c, x, y, z, depleted):
    base_l, base_r = c.P(x - 0.25, y + 0.05, z), c.P(x + 0.25, y - 0.05, z)
    apex = c.P(x, y, z + 34)
    o = c.P(x - 0.14, y - 0.14, z)
    c.face(o, _sub(c.P(x + 0.14, y - 0.14, z), o), _sub(c.P(x - 0.14, y + 0.14, z), o),
           lambda s, t, la, lb: DARK[0] if 2 < s < la - 2 and 2 < t < lb - 2 else BEAM[2])
    if depleted:
        c.line(base_l, (apex[0] - 4, apex[1] + 12), BEAM[2], 4)
        c.line(base_r, (base_r[0] + 28, base_r[1] - 8), BEAM[1], 4)
        return
    c.line(base_l, apex, BEAM[4], 4)
    c.line(base_r, apex, BEAM[2], 4)
    mid_l = ((base_l[0] + apex[0]) / 2, (base_l[1] + apex[1]) / 2)
    mid_r = ((base_r[0] + apex[0]) / 2, (base_r[1] + apex[1]) / 2)
    c.line(mid_l, mid_r, BEAM[1], 2)
    ax, ay = int(apex[0]), int(apex[1])
    for dx in range(-7, 8):
        for dy in range(-7, 8):
            r = dx * dx + dy * dy
            if 25 <= r <= 45:
                c.put(ax + dx, ay + dy, BEAM[4] if dy < 0 else BEAM[1])
            elif r <= 3:
                c.put(ax + dx, ay + dy, STEEL[3])
            elif (dx == 0 or dy == 0) and r < 25:
                c.put(ax + dx, ay + dy, BEAM[2])
    sx = ax + 6
    for yy in range(ay, ay + 44):
        c.put(sx, yy, rgb("#a08a60"))
    for yy in range(ay + 28, ay + 38):
        for xx in range(sx - 4, sx + 5):
            c.put(xx, yy, GOLD_ORE[3] if yy < ay + 30 else (BEAM[3] if xx < sx + 1 else BEAM[1]))


def nugget(c, p, seed):
    gold_heap(c, p, 6, 4, seed)


def lantern(c, p):
    x, y = int(p[0]), int(p[1])
    c.vline((x, y), 6, BEAM[1], 2)
    for dy in range(1, 9):
        for dx in range(-3, 4):
            frame = abs(dx) == 3 or dy in (1, 8)
            c.put(x + dx, y + dy, STEEL[1] if frame else (GOLD_ORE[5] if abs(dx) < 2 and 3 < dy < 7 else GOLD_ORE[3]))
    for yy in range(y - 10, y + 22):
        for xx in range(x - 16, x + 17):
            d = math.hypot(xx - x, (yy - y - 5) * 1.3) / 16
            if d < 1 and (xx + yy) % 2 == 0 and 0 <= xx < c.w and 0 <= yy < c.h and c.px[xx, yy][3] == 0:
                c.put(xx, yy, GOLD_ORE[4], int(60 * (1 - d)))


def make_gold_mine(depleted=False):
    shape_rng = random.Random(91)
    c = Iso(W, H, OX, OY)
    draw_rails(c, 1.25, 1.5, 1.95, 3.15, depleted)
    cols = hill_columns(shape_rng)
    peak = max(cols, key=lambda col: col[2])
    items = [((x + y + STEP * 2), "rock", (x, y, h)) for (x, y, h) in cols]
    items.append((1.7 + 1.95, "portal", None))
    items.sort(key=lambda it: it[0])
    seed = 0
    nuggets = []
    for _, kind, data in items:
        seed += 1
        if kind == "portal":
            x0, x1, y0, y1 = 1.05, 1.7, 1.62, 1.95
            plank = lambda shade: (lambda s, t, la, lb: tone(BEAM, 1, shade) if int(s) % 10 == 0 or int(t) % 14 == 0 else tone(BEAM, 3, shade))
            c.box(x0, y0, x1, y1, 0, 24, overlay(plank(LIT), [(0, 0, 23, 22, adit(depleted))]), plank(SHADE))
            o = c.P(x0 - 0.06, y0 - 0.05, 30)
            c.face(o, _sub(c.P(x1 + 0.06, y0 - 0.05, 30), o), _sub(c.P(x0 - 0.06, y1 + 0.12, 23), o),
                   lambda s, t, la, lb: BEAM[4] if int(t) % 8 == 0 else BEAM[3] if int(s) % 12 else BEAM[1])
            c.line(c.P(x0 - 0.06, y1 + 0.12, 23), c.P(x1 + 0.06, y1 + 0.12, 23), BEAM[0], 2)
            continue
        x, y, h = data
        vl = vr = None
        if not depleted and h >= 9 and shape_rng.random() < 0.55:
            vl = (2, 22, max(4, h * 2 * shape_rng.uniform(0.3, 0.7)), shape_rng.choice((-0.4, 0.3)))
        if not depleted and h >= 9 and shape_rng.random() < 0.4:
            vr = (2, 20, max(4, h * 2 * shape_rng.uniform(0.3, 0.7)), shape_rng.choice((-0.3, 0.4)))
        c.box(x, y, x + STEP, y + STEP, 0, h, rock_tex(LIT, seed, vl), rock_tex(SHADE, seed + 500, vr),
              top_tex(seed, moss=h < 40))
        if not depleted and 9 <= h < 50 and shape_rng.random() < 0.22:
            nuggets.append((c.P(x + STEP * 0.5, y + STEP * 0.5, h), seed))
    for p, s in nuggets:
        nugget(c, p, s)
    draw_hoist(c, peak[0] + STEP / 2, peak[1] + STEP / 2, peak[2], depleted)
    if not depleted:
        lantern(c, c.P(1.02, 1.97, 21))
        c.mark("lamp", _sub(c.P(1.02, 1.97, 21), (0, -5)))
    draw_cart(c, 1.17, 2.55, depleted)
    if not depleted:   # glints on bright gold
        rng = random.Random(7)
        golds = [(x, y) for y in range(c.h) for x in range(c.w) if c.px[x, y][:3] == GOLD_ORE[4]]
        rng.shuffle(golds)
        for (x, y) in golds[:22]:
            for (dx, dy) in ((0, 0), (1, 0), (-1, 0), (0, 1), (0, -1), (2, 0), (-2, 0), (0, -2), (0, 2)):
                if c.px[x + dx, y + dy][3] if 0 <= x + dx < c.w and 0 <= y + dy < c.h else False:
                    c.put(x + dx, y + dy, GOLD_ORE[5])
    c.ground_shadow(2.9, 0.2, 2.7)
    img = c.finish()
    name = "gold_mine_depleted" if depleted else "gold_mine"
    save(img, OUT_ENV / f"{name}.png")
    save_fx(name, c.fx)
    return img


def make_ruins():
    c = Iso(120, 96, 60, 32)
    floor = ramp("#2e2a26", "#3e3a36", "#5a554e", "#6d675f", "#7e786e", "#948e82")
    o = c.P(0.15, 0.15, 0)
    c.face(o, _sub(c.P(1.85, 0.15, 0), o), _sub(c.P(0.15, 1.85, 0), o), flagstones(floor, 0, 4, 18))
    rng = random.Random(13)
    for _ in range(5):
        gx, gy = rng.uniform(0.3, 1.6), rng.uniform(0.3, 1.6)
        o = c.P(gx, gy, 0)
        c.face(o, _sub(c.P(gx + 0.2, gy, 0), o), _sub(c.P(gx, gy + 0.2, 0), o),
               lambda s, t, la, lb: P["moss"][2] if _h(3, int(s), int(t)) < 0.3 else rgb("#2c2928"))
    stone_r = P["stone_warm"]

    def broken(tex, seed, jag=6):
        def f(s, t, la, lb):
            if t > lb - jag * _h(seed, int(s) // 5):
                return None
            return tex(s, t, la, lb)
        return f
    c.box(0.2, 0.2, 1.7, 0.45, 0, 18, broken(stone(stone_r, LIT, 1, 14, 8, mossy=0.4), 1, 12),
          broken(stone(stone_r, SHADE, 2, 14, 8), 2, 12))
    for k, (gx, height) in enumerate(((0.35, 30), (1.05, 22), (1.55, 34))):
        def fl(shade, k=k):
            def f(s, t, la, lb):
                if int(s) % 6 == 0:
                    return tone(stone_r, 2, shade)
                if int(t) % 16 == 0:
                    return tone(stone_r, 1, shade)
                return tone(stone_r, 4 + (int(s) % 6 < 2), shade)
            return f
        c.box(gx, 0.5, gx + 0.2, 0.7, 0, height, broken(fl(LIT), 10 + k, 8), broken(fl(SHADE), 20 + k, 8),
              flat(stone_r[6]))
    c.box(1.2, 1.3, 1.6, 1.5, 0, 7, flat(stone_r[5]), flat(stone_r[3]), flat(stone_r[6]))
    aether = P["aether"]
    for _ in range(10):
        p = c.P(rng.uniform(0.4, 1.6), rng.uniform(0.6, 1.6), rng.uniform(2, 14))
        c.put(p[0], p[1], aether[4]); c.put(p[0] + 1, p[1], aether[3]); c.put(p[0], p[1] + 1, aether[2])
    img = c.finish()
    save(img, OUT_ENV / "ruins.png")


def make_mine_entrance():
    w, h, bx, by = 128, 104, 64, 80
    R = Raster(w, h)
    rng = random.Random(29)
    st = R.m(P["stone_warm"])
    faceted_rock(R, rng, bx - 6, by - 6, 54, 22, st, 38, moss=R.m("moss"), facets=10)
    faceted_rock(R, rng, bx + 34, by - 2, 16, 8, st, 14, facets=7)
    img = R.to_image()
    out = Image.new("RGBA", (w, h))
    out.alpha_composite(shadow_ellipse(w, h, bx + 8, by, 54, 12))
    out.alpha_composite(img)
    c = Raster(w, h)
    beam = c.m(BEAM)
    dark = c.m(DARK, "glow")
    c.poly([(bx - 14, by), (bx + 14, by), (bx + 14, by - 30), (bx - 14, by - 30)], dark)
    c.rect(bx - 18, by - 34, bx - 13, by, beam, normal=(-0.5, 0, 0.8))
    c.rect(bx + 13, by - 34, bx + 18, by, beam, normal=(0.6, 0, 0.6))
    c.rect(bx - 20, by - 38, bx + 20, by - 33, beam, normal=(0, -0.7, 0.6))
    c.line((bx - 13, by - 32), (bx + 2, by - 18), beam, width=2.4)
    c.line((bx - 8, by + 4), (bx + 8, by + 4), beam, width=2)
    for (ox, oy) in ((bx + 24, by), (bx + 30, by - 2), (bx - 28, by + 2)):
        c.ellipse(ox, oy, 2.5, 2, c.m(GOLD_ORE))
    out.alpha_composite(c.to_image())
    save(out, OUT_ENV / "mine_entrance.png")


def make_carry():
    R = Raster(20, 12)
    w = R.m(P["wood"])
    for k, y in enumerate((8.0, 5.0, 8.0)):
        x = 4 + k * 4 if k < 2 else 10
        R.capsule((2, y + (k == 1) * 0), (17, y - 1), 2.2, 2.2, w)
    for x, y in ((2.2, 8.2), (2.2, 5.2)):
        R.ellipse(x, y, 1.8, 2.0, R.m(P["wood_pale"]), bulge=0.3)
    save(R.to_image(), OUT_UNITS / "carry_logs.png")
    R = Raster(20, 14)
    R.ellipse(10, 8, 8.5, 5.0, R.m(P["linen"]))
    R.ellipse(10, 3.5, 3.0, 2.0, R.m(P["linen"]))
    g = R.m(GOLD_ORE)
    for (x, y) in ((8, 4), (11, 3.5), (12.5, 5)):
        R.ellipse(x, y, 1.6, 1.3, g)
    save(R.to_image(), OUT_UNITS / "carry_gold.png")


def main():
    make_gold_mine(False)
    make_gold_mine(True)
    make_ruins()
    make_mine_entrance()
    make_carry()
    print("world objects written")


if __name__ == "__main__":
    main()
