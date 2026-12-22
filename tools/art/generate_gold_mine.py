#!/usr/bin/env python3
"""Procedural PLACEHOLDER pixel art: the neutral gold mine (3x3 cells).

Drawn with the same isometric technique as the settlement buildings
(IsoCanvas, flat faces, light from the top-left, hard pixel edges):
- a rocky outcrop of stacked, chamfered rock blocks with layered strata;
- gold veins and glints on the rock faces;
- a timber-framed adit (mine entrance) in the front-left face, a lantern;
- a timber hoist (A-frame, wheel, rope, bucket) over a shaft on top;
- rails out of the adit and an ore cart heaped with gold.
Depleted: no veins, boarded entrance, broken hoist, tipped empty cart.

Run from tools/art:  python3 generate_gold_mine.py
"""
import random

from generate_placeholder_art import BARK, OUT_PROPS, pal, rgb
from generate_settlement_art import IsoCanvas, _drop_shadow, _sub, draw_board, overlay

GOLD_ORE = pal("#7a5418", "#b8862c", "#e2b84a", "#fbe08a")
GLINT = rgb("#fff6cf")
# Warm grey rock, a little browner than the building stone so the mine
# reads as nature, not masonry. 0 = cracks/outline.
ROCK_L = pal("#3a342e", "#6e665b", "#7d7468", "#8b8275")   # front-left faces
ROCK_R = pal("#2a2622", "#544e46", "#5f584f", "#6a6258")   # front-right faces
ROCK_T = pal("#4a443c", "#958c7e", "#a39a8b", "#b2a998")   # tops
MOSS = pal("#3f5a2a", "#56763a", "#6f9448")
BEAM = pal("#3a2718", "#563a24", "#71502f", "#8a6640")
STEEL = pal("#3c3f42", "#6d7376", "#a7adb0")
DARK = pal("#060504", "#0f0b09", "#1b1511", "#2a201a")

W, H = 212, 180
OX, OY = 106, 74          # P(0, 0, 0): back corner of the footprint
PIVOT = (OX, OY + 48)     # P(1.5, 1.5, 0): footprint centre


def rock_tex(tones, rng, seam=0):
    """Layered rock: strata 4-7 px high, split into slabs of random length,
    dark cracks between them. Deterministic per face."""
    rows = []
    t = 0
    while t < 200:
        hgt = rng.randint(4, 7)
        cuts, s = [], rng.randint(-8, 0)
        while s < 260:
            cuts.append((s, rng.randrange(1, len(tones))))
            s += rng.randint(12, 26)
        rows.append((t, hgt, cuts))
        t += hgt

    def tex(s, t, la, lb):
        tt = t + seam                 # t grows upwards: strata from the bottom
        for (t0, hgt, cuts) in rows:
            if t0 <= tt < t0 + hgt:
                if int(tt) == t0:
                    return tones[0]
                tone = cuts[0][1]
                for (c0, ci) in cuts:
                    if s >= c0:
                        tone = ci
                        if int(s) == int(c0):
                            return tones[0]
                return tones[tone]
        return tones[1]
    return tex


def top_tex(rng, moss=True):
    """Rock top: light slabs with a few moss tufts."""
    spots = {}

    def tex(s, t, la, lb):
        key = (int(s) // 6, int(t) // 4)
        if key not in spots:
            r = rng.random()
            spots[key] = (MOSS[rng.randrange(3)] if moss and r < 0.12 else
                          ROCK_T[1 + rng.randrange(3)])
        if int(s) % 6 == 0 and rng.random() < 0.15:
            return ROCK_T[0]
        return spots[key]
    return tex


def veins(tex, lines):
    """Gold veins over a face texture. lines: (s0, s1, t0, slope)."""
    def f(s, t, la, lb):
        for (s0, s1, t0, slope) in lines:
            if s0 <= s < s1:
                k = int(s - s0)
                y = t0 + slope * (s - s0) + (1 if (k // 3) % 2 else 0)
                if abs(t - y) < 0.7:
                    return GOLD_ORE[3] if k % 5 == 1 else GOLD_ORE[2]
                if 0.7 <= t - y < 1.6:
                    return GOLD_ORE[0]
        return tex(s, t, la, lb)
    return f


def rock_block(c, rng, x0, y0, x1, y1, z1, vein_l=(), vein_r=(), moss=True, left_extra=None):
    """A chamfered rock block: main body, then a 3 px inset cap."""
    cap = 3
    left = veins(rock_tex(ROCK_L, rng), vein_l)
    if left_extra:
        left = overlay(left, left_extra)
    right = veins(rock_tex(ROCK_R, rng), vein_r)
    c.box_faces(x0, y0, x1, y1, 0, z1 - cap, left, right, top_tex(rng, moss))
    d = 0.07
    c.box_faces(x0 + d, y0 + d, x1 - d, y1 - d, z1 - cap, z1,
                lambda s, t, la, lb: ROCK_L[3] if t > lb - 1.5 else ROCK_L[2],
                lambda s, t, la, lb: ROCK_R[3] if t > lb - 1.5 else ROCK_R[2],
                top_tex(rng, moss))


def adit(depleted):
    """Entrance overlay for a front-left face: timber frame, dark depth."""
    def f(s, t, w, h):
        si, ti = int(s), int(h - 1 - t)   # ti = 0 at the top of the opening
        post = si < 3 or si >= w - 3
        lintel = ti < 3
        if post or lintel:
            if lintel and (si < 1 or si >= w - 1):
                return BEAM[0]
            if post and not lintel:
                return BEAM[3] if si in (0, int(w) - 3) else BEAM[1]
            return BEAM[3] if ti == 0 else BEAM[2] if ti == 1 else BEAM[0]
        if depleted:
            # planks nailed across + rubble at the bottom
            if (ti - 4) % 6 in (0, 1) or abs((si - 3) - (ti - 3) * (w - 6) / (h - 3)) < 1.0:
                return BEAM[2] if (ti - 4) % 6 == 0 else BEAM[1]
            if ti > h - 5:
                return ROCK_L[1 + (si * 7 + ti * 3) % 3]
            return DARK[2]
        depth = min(si - 3, w - 4 - si, ti - 3)
        return DARK[3] if depth < 1 else DARK[2] if depth < 3 else DARK[1] if depth < 5 else DARK[0]
    return f


def draw_rails(c, x0, x1, y0, y1, depleted):
    """Two rails on the ground from (x, y0) to (x, y1) with sleepers."""
    y = y0
    while y < y1:
        a, b = c.P(x0 - 0.08, y), c.P(x1 + 0.08, y)
        draw_board(c, a, b, BEAM[1] if not depleted else BEAM[0], 1)
        y += 0.13
    if not depleted:
        for x in (x0, x1):
            draw_board(c, c.P(x, y0), c.P(x, y1), STEEL[2], 1)


def draw_cart(c, x0, y0, depleted):
    """Ore cart on the rails (iso box) with a heap of gold."""
    x1, y1 = x0 + 0.42, y0 + 0.3
    if depleted:
        # tipped on its side, empty
        c.box_faces(x0, y0, x1, y1, 0, 6, lambda s, t, la, lb: BEAM[1] if int(s) % 4 else BEAM[0],
                    lambda s, t, la, lb: BEAM[0], lambda s, t, la, lb: DARK[3])
        return
    for (wx, wy) in ((x0 + 0.08, y1), (x1 - 0.08, y1)):
        p = c.P(wx, wy, 2)
        for dx, dy in ((0, 0), (1, 0), (0, 1), (1, 1), (-1, 0), (0, -1)):
            c.px[int(p[0]) + dx, int(p[1]) + dy] = STEEL[0] + (255,)
    plank = lambda tones: (lambda s, t, la, lb: tones[0] if int(t) == 0 or int(s) % 5 == 0 else tones[1])
    c.box_faces(x0, y0, x1, y1, 2, 9, plank((BEAM[1], BEAM[3])), plank((BEAM[0], BEAM[2])),
                lambda s, t, la, lb: DARK[3])
    # gold heap: a little pyramid of nuggets above the rim
    top = c.P((x0 + x1) / 2, (y0 + y1) / 2, 9)
    tx, ty = int(top[0]), int(top[1])
    for dy in range(0, 6):
        half = 9 - dy * 2 + (1 if dy == 0 else 0)
        for dx in range(-half, half + 1):
            tone = GOLD_ORE[3] if dx < -half // 3 and dy > 1 else GOLD_ORE[2] if dx < half // 2 else GOLD_ORE[1]
            if (dx + dy) % 4 == 0:
                tone = GOLD_ORE[0] if dy < 2 else GOLD_ORE[1]
            c.px[tx + dx, ty - dy + 1] = tone + (255,)
    c.px[tx - 2, ty - 4] = GLINT + (255,)


def draw_hoist(c, x, y, z, depleted):
    """Timber A-frame hoist over a shaft on a rock top."""
    base_l, base_r = c.P(x - 0.25, y + 0.05, z), c.P(x + 0.25, y - 0.05, z)
    apex = c.P(x, y, z + 34)
    # shaft opening on the rock top
    o = c.P(x - 0.14, y - 0.14, z)
    c.face(o, _sub(c.P(x + 0.14, y - 0.14, z), o), _sub(c.P(x - 0.14, y + 0.14, z), o),
           lambda s, t, la, lb: DARK[0] if 1 < s < la - 1 and 1 < t < lb - 1 else BEAM[1])
    if depleted:
        draw_board(c, base_l, (apex[0] - 2, apex[1] + 6), BEAM[1], 2)
        draw_board(c, base_r, (base_r[0] + 14, base_r[1] - 4), BEAM[0], 2)   # fallen leg
        return
    draw_board(c, base_l, apex, BEAM[2], 2)
    draw_board(c, base_r, apex, BEAM[1], 2)
    mid_l = ((base_l[0] + apex[0]) / 2, (base_l[1] + apex[1]) / 2)
    mid_r = ((base_r[0] + apex[0]) / 2, (base_r[1] + apex[1]) / 2)
    draw_board(c, mid_l, mid_r, BEAM[0], 1)
    # wheel at the apex
    ax, ay = int(apex[0]), int(apex[1])
    for dx in range(-3, 4):
        for dy in range(-3, 4):
            r = dx * dx + dy * dy
            if 5 <= r <= 10:
                c.px[ax + dx, ay + dy] = (BEAM[3] if dy < 0 else BEAM[0]) + (255,)
            elif r <= 1:
                c.px[ax + dx, ay + dy] = STEEL[1] + (255,)
    # rope down into the shaft, bucket half-way
    sx = ax + 3
    for yy in range(ay, ay + 22):
        c.px[sx, yy] = rgb("#a08a60") + (255,)
    for yy in range(ay + 14, ay + 19):
        for xx in range(sx - 2, sx + 3):
            c.px[xx, yy] = (GOLD_ORE[2] if yy == ay + 14 else BEAM[2] if xx < sx + 1 else BEAM[0]) + (255,)


def nugget(c, p):
    """A small heap of gold ore lying on a rock ledge."""
    x, y = int(p[0]), int(p[1])
    for (dx, dy, col) in ((-2, 0, GOLD_ORE[1]), (-1, 0, GOLD_ORE[2]), (0, 0, GOLD_ORE[2]), (1, 0, GOLD_ORE[1]),
                          (2, 0, GOLD_ORE[0]), (-1, -1, GOLD_ORE[3]), (0, -1, GOLD_ORE[2]), (1, -1, GOLD_ORE[1]),
                          (0, -2, GOLD_ORE[3])):
        c.px[x + dx, y + dy] = col + (255,)
    c.px[x - 1, y + 1] = DARK[2] + (255,)
    c.px[x + 1, y + 1] = DARK[2] + (255,)


def draw_lantern(c, p):
    x, y = int(p[0]), int(p[1])
    for yy in range(y - 3, y + 1):
        c.px[x, yy] = BEAM[0] + (255,)
    for (dx, dy, col) in ((-1, 1, STEEL[0]), (0, 1, GOLD_ORE[3]), (1, 1, STEEL[0]),
                          (-1, 2, GOLD_ORE[2]), (0, 2, GLINT), (1, 2, GOLD_ORE[2]),
                          (-1, 3, STEEL[0]), (0, 3, STEEL[0]), (1, 3, STEEL[0])):
        c.px[x + dx, y + dy] = col + (255,)


def glints(c, rng, count):
    """Sparkles on bright gold pixels."""
    golds = [(x, y) for y in range(c.h) for x in range(c.w) if c.px[x, y][:3] == GOLD_ORE[3]]
    rng.shuffle(golds)
    for (x, y) in golds[:count]:
        for (dx, dy) in ((0, 0), (1, 0), (-1, 0), (0, 1), (0, -1)):
            if 0 <= x + dx < c.w and 0 <= y + dy < c.h and c.px[x + dx, y + dy][3]:
                c.px[x + dx, y + dy] = GLINT + (255,)


def outline(c):
    """1 px dark outline around the silhouette (not over the ground shadow)."""
    solid = {(x, y) for y in range(c.h) for x in range(c.w) if c.px[x, y][3] == 255}
    for (x, y) in solid:
        for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
            n = (x + dx, y + dy)
            if 0 <= n[0] < c.w and 0 <= n[1] < c.h and n not in solid:
                c.px[n] = DARK[1] + (255,)


def edge_lit(tones, base):
    """Face texture with a 1 px highlight along its top edge."""
    def f(s, t, la, lb):
        return tones[3] if t > lb - 1.5 else base(s, t, la, lb)
    return f


STEP = 0.32               # rock column size, in cells
PEAK = (1.05, 0.85)       # highest point of the outcrop
LANE = (0.82, 2.02, 1.58)   # x0, x1, y0: no rock here (portal, rails, cart)


def hill_columns(rng):
    """Heightmap of the outcrop: tall at the back, low at the front edge."""
    cols = []
    y = 0.1
    while y < 2.9 - 1e-6:
        x = 0.1
        while x < 2.9 - 1e-6:
            cx, cy = x + STEP / 2, y + STEP / 2
            d = ((cx - PEAK[0]) ** 2 + ((cy - PEAK[1]) * 1.15) ** 2) ** 0.5
            h = 60 * max(0.0, 1 - d / 2.05) + rng.uniform(-5, 6)
            if cx + cy > 4.4:
                h *= 0.6                      # the far front corner stays low
            h = int(max(rng.choice((3, 5, 7, 9)), h) // 3 * 3)
            in_lane = LANE[0] <= cx <= LANE[1] and cy >= LANE[2]
            if not in_lane:
                cols.append((x, y, h))
            x += STEP
        y += STEP
    return cols


def draw_portal(c, rng, depleted):
    """Timber portal of the adit, built into the hill front."""
    x0, x1, y0, y1 = 1.05, 1.7, 1.62, 1.95
    plank = lambda a, b: (lambda s, t, la, lb: a if int(s) % 5 == 0 or int(t) % 7 == 0 else b)
    face = overlay(plank(BEAM[0], BEAM[1]), [(0, 0, 23, 22, adit(depleted))])
    c.box_faces(x0, y0, x1, y1, 0, 24, face, plank(BEAM[0], BEAM[1]))
    # lean-to plank roof over the portal
    o = c.P(x0 - 0.06, y0 - 0.05, 30)
    c.face(o, _sub(c.P(x1 + 0.06, y0 - 0.05, 30), o), _sub(c.P(x0 - 0.06, y1 + 0.12, 23), o),
           lambda s, t, la, lb: BEAM[3] if int(t) % 4 == 0 else BEAM[2] if int(s) % 6 else BEAM[1])
    draw_board(c, c.P(x0 - 0.06, y1 + 0.12, 23), c.P(x1 + 0.06, y1 + 0.12, 23), BEAM[0], 1)
    return x0 + 11.5 / 35.78, y1      # bottom centre of the opening (cells)


def make_gold_mine(depleted=False):
    shape_rng = random.Random(91)             # same outcrop for both versions
    rng = random.Random(191 if not depleted else 192)
    c = IsoCanvas(W, H, OX, OY)
    # Ground first: rails out of the adit towards the viewer.
    draw_rails(c, 1.25, 1.5, 1.95, 3.15, depleted)
    cols = hill_columns(shape_rng)
    peak = max(cols, key=lambda col: col[2])
    items = [((x + y + STEP * 2), "rock", (x, y, h)) for (x, y, h) in cols]
    items.append((1.7 + 1.95, "portal", None))
    items.sort(key=lambda it: it[0])
    door = None
    for _, kind, data in items:
        if kind == "portal":
            door = draw_portal(c, rng, depleted)
            continue
        x, y, h = data
        lines_l = lines_r = ()
        has_vein_l = h >= 9 and shape_rng.random() < 0.55
        has_vein_r = h >= 9 and shape_rng.random() < 0.4
        if not depleted and has_vein_l:
            lines_l = ((1, 11, max(2, h * shape_rng.uniform(0.3, 0.7)), shape_rng.choice((-0.4, 0.3))),)
        if not depleted and has_vein_r:
            lines_r = ((1, 10, max(2, h * shape_rng.uniform(0.3, 0.7)), shape_rng.choice((-0.3, 0.4))),)
        left = edge_lit(ROCK_L, veins(rock_tex(ROCK_L, rng, shape_rng.randrange(6)), lines_l))
        right = edge_lit(ROCK_R, veins(rock_tex(ROCK_R, rng, shape_rng.randrange(6)), lines_r))
        c.box_faces(x, y, x + STEP, y + STEP, 0, h, left, right, top_tex(rng, moss=h < 40))
        if not depleted and 9 <= h < 50 and shape_rng.random() < 0.22:
            nugget(c, c.P(x + STEP * 0.5, y + STEP * 0.5, h))
    draw_hoist(c, peak[0] + STEP / 2, peak[1] + STEP / 2, peak[2], depleted)
    if not depleted:
        draw_lantern(c, c.P(1.02, 1.97, 21))
    draw_cart(c, 1.17, 2.55, depleted)
    if not depleted:
        glints(c, rng, 16)
    outline(c)
    _drop_shadow(c, 2.9, 0.2, 2.7)
    name = "gold_mine_depleted" if depleted else "gold_mine"
    c.img.save(OUT_PROPS / f"{name}.png")
    p = c.P(door[0], door[1], 0)
    return c.img.size, PIVOT, (round(p[0] - PIVOT[0]), round(p[1] - PIVOT[1]))


if __name__ == "__main__":
    print("gold_mine", make_gold_mine())
    print("gold_mine_depleted", make_gold_mine(True))
