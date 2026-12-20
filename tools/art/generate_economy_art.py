#!/usr/bin/env python3
"""Procedural PLACEHOLDER pixel art for Milestone 2: warehouse, house, farm
(field + shed), rock rubble, carried stone/food, stone/food/population icons.

Run from tools/art:  python3 generate_economy_art.py
"""
import random

from PIL import Image

from generate_placeholder_art import SHADOW, STONE, draw_shadow, new_sprite, pal, rgb
from generate_settlement_art import (
    BEAM_L, BEAM_R, GLASS, GOLD, BURGUNDY, OUT_BUILD, OUT_ENV, OUT_UI, OUT_UNITS,
    ROOF_B, ROOF_F, STONE_L, STONE_R, IsoCanvas, _sub, door, flat, gable_roof_x,
    gable_roof_y, overlay, shingle_tex, stone_tex, wall_shadow, window,
)

PLANK_L = pal("#5a3d24", "#8a6238", "#7d5832", "#94693d")
PLANK_R = pal("#422c1a", "#6a4a2a", "#5f4226", "#73512e")
THATCH_F = pal("#6e5526", "#a08038", "#b8963f", "#d0b05a")
THATCH_B = pal("#544019", "#80652a", "#927531", "#a88a40")


def plank_tex(tones, width=4):
    def tex(s, t, la, lb):
        si, ti = int(s), int(t)
        if ti < 2 or ti >= int(lb) - 1:
            return tones[0]
        if si % width == 0:
            return tones[0]
        return tones[1 + (si // width) % (len(tones) - 1)]
    return tex


def thatch_tex(tones, rng):
    noise = {}

    def tex(s, t, la, lb):
        si, ti = int(s), int(t)
        if ti % 5 == 0:
            return tones[0]
        k = (si, ti)
        if k not in noise:
            noise[k] = rng.random()
        if noise[k] < 0.18:
            return tones[1]
        if noise[k] > 0.9:
            return tones[3]
        return tones[2]
    return tex


def crate(c, x, y, size=0.22, h=7):
    c.box_faces(x, y, x + size, y + size, 0, h, plank_tex(PLANK_L, 3), plank_tex(PLANK_R, 3),
                flat(PLANK_L[3]))


def build_warehouse():
    """2x2 timber storehouse: wide doors, awning, crates and sacks."""
    rng = random.Random(91)
    W, H, OX, OY = 148, 132, 74, 60
    c = IsoCanvas(W, H, OX, OY)
    x0, y0, x1, y1 = 0.22, 0.22, 1.78, 1.78
    # stone footing + plank walls
    c.box_faces(x0, y0, x1, y1, 0, 4, stone_tex(STONE_L, rng, 6, 4), stone_tex(STONE_R, rng, 6, 4))
    big_door = lambda s, t, w, h: (PLANK_L[0] if s < 1 or s >= w - 1 or t >= h - 1 or int(s) == int(w // 2)
                                  else (PLANK_L[0] if int(t) % 4 == 0 else rgb("#4a3220")))
    left = overlay(plank_tex(PLANK_L), [(15, 0, 35, 16, big_door), (39, 8, 45, 14, window(PLANK_L[0], GLASS))])
    right = overlay(plank_tex(PLANK_R), [(12, 8, 18, 14, window(PLANK_R[0], GLASS)),
                                          (32, 8, 38, 14, window(PLANK_R[0], GLASS))])
    c.box_faces(x0, y0, x1, y1, 4, 28, left, right)
    gable = lambda s, t, la, lb: PLANK_L[0] if t < 2 or int(s) % 4 == 0 else PLANK_L[2]
    gable_roof_y(c, x0, x1, y0, y1, 28, 52,
                 shingle_tex(ROOF_F), shingle_tex(ROOF_B), gable, ROOF_F[0], eave=0.12)
    # awning over the door (lean-to on two posts)
    ax0, ax1 = 0.6, 1.3
    o = c.P(ax0, y1, 20)
    c.face(o, _sub(c.P(ax1, y1, 20), o), _sub(c.P(ax0, y1 + 0.35, 14), o), shingle_tex(ROOF_F))
    for px_ in (ax0 + 0.02, ax1 - 0.04):
        p = c.P(px_, y1 + 0.33, 0)
        for yy in range(int(p[1]) - 14, int(p[1])):
            c.px[int(p[0]), yy] = BEAM_L + (255,)
    # goods outside: crates, sacks, a log pile on the right side
    crate(c, 1.86, 0.45)
    crate(c, 1.86, 0.75, 0.2, 6)
    for (sx, sy) in ((1.95, 1.15), (2.02, 1.32)):
        p = c.P(sx, sy, 0)
        for dy in range(-6, 0):
            for dx in range(-4, 5):
                if (dx / 4.5) ** 2 + ((dy + 3) / 3.5) ** 2 <= 1:
                    col = rgb("#c4ad7c") if dx < 0 else rgb("#a08a5c")
                    c.px[int(p[0]) + dx, int(p[1]) + dy] = col + (255,)
    wall_shadow(c, x1, y0 + 0.1, y1)
    c.img.save(OUT_BUILD / "warehouse.png")
    return c.img.size, (OX, OY + 32)


def build_house():
    """2x2 cottage: plank walls, thatched roof, chimney. Lower than the hall."""
    rng = random.Random(55)
    W, H, OX, OY = 148, 118, 74, 50
    c = IsoCanvas(W, H, OX, OY)
    x0, y0, x1, y1 = 0.38, 0.38, 1.62, 1.62
    c.box_faces(x0, y0, x1, y1, 0, 3, stone_tex(STONE_L, rng, 5, 3), stone_tex(STONE_R, rng, 5, 3))
    left = overlay(plank_tex(PLANK_L, 5), [
        (17, 0, 25, 13, door(rgb("#6b4a2c"), rgb("#4f3420"), PLANK_L[0], GOLD[1])),
        (6, 6, 12, 12, window(PLANK_L[0], GLASS)), (30, 6, 36, 12, window(PLANK_L[0], GLASS)),
    ])
    right = overlay(plank_tex(PLANK_R, 5), [(16, 6, 22, 12, window(PLANK_R[0], GLASS))])
    c.box_faces(x0, y0, x1, y1, 3, 20, left, right)
    gable = lambda s, t, la, lb: PLANK_R[0] if t < 2 or int(s) % 5 == 0 else PLANK_R[1]
    gable_roof_x(c, x0, x1, y0, y1, 20, 44,
                 thatch_tex(THATCH_F, rng), thatch_tex(THATCH_B, rng), gable, THATCH_F[0], eave=0.14)
    c.box_faces(0.62, 1.05, 0.8, 1.23, 38, 52, stone_tex(STONE_L, rng, 4, 3),
                stone_tex(STONE_R, rng, 4, 3), flat(rgb("#2a2624")))
    wall_shadow(c, x1, y0 + 0.1, y1)
    c.img.save(OUT_BUILD / "house.png")
    return c.img.size, (OX, OY + 32)


SOIL = pal("#3e2c1e", "#523a27", "#664a31", "#7a5a3b")
CROP = pal("#3f6a24", "#5b8a2e", "#86ab3a", "#c9b250", "#e0cb6a")
FENCE = pal("#3a2818", "#6a4a2c", "#8a6238")


def build_farm_field():
    """3x3 tilled field with crop rows and a low fence (drawn under units)."""
    rng = random.Random(33)
    W, H, OX, OY = 200, 108, 100, 6
    c = IsoCanvas(W, H, OX, OY)
    x0, y0, x1, y1 = 0.08, 0.08, 2.92, 2.92

    def soil(s, t, la, lb):
        if int(t) % 6 in (0, 1):
            return SOIL[1] if int(s) % 3 else SOIL[0]
        return SOIL[2] if (int(s) // 4 + int(t)) % 5 else SOIL[3]

    o = c.P(x0, y0, 0)
    c.face(o, _sub(c.P(x1, y0, 0), o), _sub(c.P(x0, y1, 0), o), soil)
    # crop tufts along the furrow ridges (skip the shed corner cell)
    for row in range(16):
        gy = y0 + 0.12 + row * 0.172
        for k in range(46):
            gx = x0 + 0.1 + k * 0.06
            if gx < 1.0 and gy < 1.0:
                continue
            if gx > x1 - 0.05 or gy > y1 - 0.05:
                continue
            p = c.P(gx, gy, 0)
            xx, yy = int(p[0]), int(p[1])
            ripe = (row // 4) % 2 == 1
            h = 2 + rng.randrange(2)
            for dz in range(h):
                col = CROP[3 + (dz == h - 1)] if ripe else CROP[1 + (dz == h - 1)]
                if 0 <= yy - dz < H:
                    c.px[xx, yy - dz] = col + (255,)
            c.px[xx, yy] = (CROP[0] if not ripe else rgb("#8a7a34")) + (255,)
    # low fence along the two front edges
    for (a, b) in ((c.P(x0, y1, 0), c.P(x1, y1, 0)), (c.P(x1, y1, 0), c.P(x1, y0, 0))):
        n = int(abs(b[0] - a[0]))
        for i in range(n + 1):
            x = a[0] + (b[0] - a[0]) * i / n
            y = a[1] + (b[1] - a[1]) * i / n
            xi, yi = int(x), int(y)
            c.px[xi, yi - 3] = FENCE[2] + (255,)
            c.px[xi, yi - 1] = FENCE[1] + (255,)
            if i % 10 == 0:
                for dz in range(5):
                    c.px[xi, yi - dz] = FENCE[0 if dz < 2 else 1] + (255,)
    c.img.save(OUT_BUILD / "farm_field.png")
    return c.img.size, (OX, OY + 48)


def build_farm_shed():
    """Small lean-to shed standing on the farm's top cell (y-sorted)."""
    rng = random.Random(12)
    W, H, OX, OY = 72, 64, 36, 26
    c = IsoCanvas(W, H, OX, OY)
    x0, y0, x1, y1 = 0.15, 0.15, 0.85, 0.85
    left = overlay(plank_tex(PLANK_L, 3), [(8, 0, 15, 10, lambda s, t, w, h: rgb("#2c1f14"))])
    c.box_faces(x0, y0, x1, y1, 0, 16, left, plank_tex(PLANK_R, 3))
    o = c.P(x0 - 0.08, y0 - 0.08, 26)
    c.face(o, _sub(c.P(x1 + 0.08, y0 - 0.08, 26), o), _sub(c.P(x0 - 0.08, y1 + 0.1, 15), o),
           thatch_tex(THATCH_F, rng))
    o = c.P(x1 + 0.08, y1 + 0.1, 15)
    c.face(o, _sub(c.P(x1 + 0.08, y0 - 0.08, 26), o), (0, 0.01), flat(THATCH_B[0]))
    # right wall top triangle under the sloped roof
    g0 = c.P(x1, y1, 16)
    c.face(g0, _sub(c.P(x1, y0, 16), g0), _sub(c.P(x1, y0, 25), g0), plank_tex(PLANK_R, 3), tri=True)
    # a hay bale and a pitchfork leaning on the left wall
    p = c.P(0.55, 1.0, 0)
    for dy in range(-6, 0):
        for dx in range(-5, 6):
            if abs(dx) / 5.5 + abs(dy + 3) / 3.5 <= 1.2:
                c.px[int(p[0]) + dx, int(p[1]) + dy] = (THATCH_F[2] if dy < -3 else THATCH_F[1]) + (255,)
    wall_shadow(c, x1, y0 + 0.05, y1, depth=0.25)
    c.img.save(OUT_BUILD / "farm_shed.png")
    return c.img.size, (OX, OY + 16)


def build_rubble():
    img, px = new_sprite(20, 12)
    bx, by = 10, 8
    draw_shadow(px, 20, 12, bx + 2, by, 8, 2.5)
    rng = random.Random(4)
    for (cx, cy, r) in ((7, 7, 2.2), (12, 7, 2.6), (10, 5, 1.8), (15, 8, 1.4), (4, 8, 1.3)):
        for y in range(12):
            for x in range(20):
                d = ((x + 0.5 - cx) / r) ** 2 + ((y + 0.5 - cy) / (r * 0.75)) ** 2
                if d <= 1:
                    idx = 4 if y < cy - 0.5 and x < cx else 3 if y < cy else 1
                    px[x, y] = STONE[idx] + (255,)
    img.save(OUT_ENV / "rock_rubble.png")
    return img.size, (bx, by)


def outline_icon(img, col="#1a120c"):
    px = img.load()
    w, h = img.size
    filled = {(x, y) for y in range(h) for x in range(w) if px[x, y][3]}
    for (x, y) in filled:
        for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
            n = (x + dx, y + dy)
            if n not in filled and 0 <= n[0] < w and 0 <= n[1] < h:
                px[n] = rgb(col) + (255,)


def build_stone_icon():
    img, px = new_sprite(16, 16)
    for (cx, cy, rx, ry) in ((6, 10, 4.5, 3.5), (10.5, 9.5, 4, 3.5), (8, 6, 3.5, 3)):
        for y in range(16):
            for x in range(16):
                dx, dy = (x + 0.5 - cx) / rx, (y + 0.5 - cy) / ry
                if dx * dx + dy * dy <= 1:
                    idx = 5 if dx < -0.2 and dy < -0.2 else 3 if dy < 0.3 else 1
                    px[x, y] = STONE[idx] + (255,)
    outline_icon(img)
    img.save(OUT_UI / "icon_stone.png")


def build_food_icon():
    """Wheat sheaf + bread loaf."""
    img, px = new_sprite(16, 16)
    loaf = pal("#7a4a20", "#b07a3a", "#d6a35a", "#ecc47e")
    for y in range(16):
        for x in range(16):
            dx, dy = (x + 0.5 - 9) / 6, (y + 0.5 - 11) / 3.5
            if dx * dx + dy * dy <= 1:
                idx = 3 if dy < -0.4 and dx < 0.2 else 2 if dy < 0.2 else 1
                if dy > 0.6:
                    idx = 0
                px[x, y] = loaf[idx] + (255,)
    for x in (6, 9, 12):
        px[x, 9] = loaf[0] + (255,)
    wheat = pal("#9a7a28", "#d0b04a", "#eed27a")
    for i, sx in enumerate((3, 5)):
        for y in range(2, 9):
            px[sx, y] = wheat[0 if y > 5 else 1] + (255,)
        for y in range(2, 6, 1):
            px[sx - 1, y] = wheat[2 if y % 2 else 1] + (255,)
    outline_icon(img)
    img.save(OUT_UI / "icon_food.png")


def build_population_icon():
    img, px = new_sprite(16, 16)
    hood, tunic, skin = rgb("#7a2b30"), rgb("#a88a5a"), rgb("#e0aa80")
    for (ox, oy, s) in ((2, 3, 0.85), (8, 2, 1.0)):
        for y in range(16):
            for x in range(16):
                lx, ly = x - ox, y - oy
                if 1 <= lx <= 4 and 0 <= ly <= 1:
                    px[x, y] = hood + (255,)
                elif 1 <= lx <= 4 and 2 <= ly <= 3:
                    px[x, y] = skin + (255,)
                elif 0 <= lx <= 5 and 4 <= ly <= 10:
                    px[x, y] = tunic + (255,)
    outline_icon(img)
    img.save(OUT_UI / "icon_population.png")


def build_carry(name, tones):
    img, px = new_sprite(10, 7)
    for y in range(7):
        for x in range(10):
            dx, dy = (x + 0.5 - 5) / 4.8, (y + 0.5 - 3.8) / 3.2
            if dx * dx + dy * dy <= 1:
                idx = 2 if dy < -0.3 and dx < 0.2 else 1 if dy < 0.4 else 0
                px[x, y] = tones[idx] + (255,)
    img.save(OUT_UNITS / name)


def build_academy():
    """2x2 Academy: stone hall with a slim tower, slate roof, blue-gold
    banner of learning, lectern books at the door."""
    from generate_settlement_art import GOLD, timber_tex, PLASTER_L, PLASTER_R
    rng = random.Random(87)
    W, H, OX, OY = 148, 150, 74, 82
    c = IsoCanvas(W, H, OX, OY)
    x0, y0, x1, y1 = 0.3, 0.3, 1.7, 1.7
    c.box_faces(x0, y0, x1, y1, 0, 4, stone_tex(STONE_L, rng, 6, 4), stone_tex(STONE_R, rng, 6, 4))
    left = overlay(stone_tex(STONE_L, rng, 7, 5), [
        (18, 0, 27, 14, door(rgb("#5a3d26"), rgb("#3e2a1a"), STONE_L[0], GOLD[2])),
        (5, 7, 11, 15, window(STONE_L[0], rgb("#3a5a7a"))), (33, 7, 39, 15, window(STONE_L[0], rgb("#3a5a7a"))),
    ])
    right = overlay(stone_tex(STONE_R, rng, 7, 5), [(14, 7, 20, 15, window(STONE_R[0], rgb("#2e4a66")))])
    c.box_faces(x0, y0, x1, y1, 4, 24, left, right)
    gable = lambda s, t, la, lb: STONE_R[0] if t < 2 else STONE_R[2]
    gable_roof_x(c, x0, x1, y0, y1, 24, 44, shingle_tex(pal("#24303a", "#34444f", "#45566a", "#5f748a")),
                 shingle_tex(pal("#1c262f", "#2a3740", "#384756", "#4b5d70")), gable, rgb("#1c262f"), eave=0.12)
    # slim tower on the back corner, timber top, pointed slate roof
    tx0, ty0, tx1, ty1 = 0.25, 0.25, 0.75, 0.75
    c.box_faces(tx0, ty0, tx1, ty1, 24, 56, stone_tex(STONE_L, rng, 5, 4), stone_tex(STONE_R, rng, 5, 4))
    c.box_faces(tx0, ty0, tx1, ty1, 56, 66, timber_tex(PLASTER_L, rgb("#5a3d26"), posts=8, brace=False),
                timber_tex(PLASTER_R, rgb("#432d1c"), posts=8, brace=False))
    apex = c.P((tx0 + tx1) / 2, (ty0 + ty1) / 2, 84)
    for (a0, a1, col) in ((c.P(tx0 - 0.05, ty1 + 0.05, 66), c.P(tx1 + 0.05, ty1 + 0.05, 66), rgb("#45566a")),
                          (c.P(tx1 + 0.05, ty1 + 0.05, 66), c.P(tx1 + 0.05, ty0 - 0.05, 66), rgb("#2a3740"))):
        o = a0
        c.face(o, _sub(a1, o), _sub(apex, o), lambda s, t, la, lb, col=col: col, tri=True)
    # banner: deep blue with a gold book
    top = (int(apex[0]), int(apex[1]))
    for y in range(top[1] - 12, top[1] + 1):
        c.px[top[0], y] = rgb("#432d1c") + (255,)
    for y in range(top[1] - 11, top[1] - 3):
        for x in range(top[0] + 1, top[0] + 7):
            c.px[x, y] = (GOLD[1] if x == top[0] + 6 or y == top[1] - 11 else rgb("#2a4a7a")) + (255,)
    for (dx, dy) in ((3, -8), (4, -8), (3, -7), (4, -7)):
        c.px[top[0] + dx, top[1] + dy] = GOLD[2] + (255,)
    wall_shadow(c, x1, y0 + 0.1, y1)
    c.img.save(OUT_BUILD / "academy.png")
    return c.img.size, (OX, OY + 32)


if __name__ == "__main__":
    print("warehouse", build_warehouse())
    print("house", build_house())
    print("farm_field", build_farm_field())
    print("farm_shed", build_farm_shed())
    print("rock_rubble", build_rubble())
    build_stone_icon()
    build_food_icon()
    build_population_icon()
    build_carry("carry_stone.png", [STONE[1], STONE[3], STONE[5]])
    build_carry("carry_food.png", pal("#8a7448", "#c4ad7c", "#e0cc9c"))
    print("academy", build_academy())
    print("done")
