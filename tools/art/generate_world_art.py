#!/usr/bin/env python3
"""Procedural PLACEHOLDER pixel art for Milestone 5+: dead trees, ancient
ruins, abandoned mine entrance, POI / gold icons, gold sack. The gold
mine itself lives in generate_gold_mine.py (called from here too).

Run from tools/art:  python3 generate_world_art.py
"""
import math
import random

from generate_placeholder_art import (
    BARK, OUT_PROPS, STONE, draw_shadow, new_sprite, pal, rgb, shade_index,
)
from generate_settlement_art import OUT_UI, IsoCanvas, _sub, flat, stone_tex, STONE_L, STONE_R
from generate_gold_mine import GOLD_ORE, make_gold_mine

ORE = pal("#7a3a1e", "#a8562a", "#cf7a3c", "#eaa060")
DEAD = pal("#2a2422", "#3e3532", "#544844", "#6b5e58")


def make_dead_tree(seed):
    """Bare, ashen tree (36x56, pivot 18x50)."""
    rng = random.Random(seed)
    w, h = 36, 56
    img, px = new_sprite(w, h)
    bx, by = 18, 50
    draw_shadow(px, w, h, bx + 4, by, 11, 3.5)

    def branch(x, y, ang, length, width, depth):
        for i in range(int(length)):
            xx = x + math.cos(ang) * i
            yy = y - math.sin(ang) * i
            for k in range(max(1, int(width - i / length * width))):
                xi, yi = int(xx) + k, int(yy)
                if 0 <= xi < w and 0 <= yi < h:
                    col = DEAD[3] if k == 0 else DEAD[2] if k == 1 else DEAD[1]
                    px[xi, yi] = col + (255,)
        if depth > 0:
            ex, ey = x + math.cos(ang) * length, y - math.sin(ang) * length
            for d in (-0.55, 0.5):
                branch(ex, ey, ang + d + (rng.random() - 0.5) * 0.3, length * 0.62, max(1, width - 1), depth - 1)

    branch(bx - 1, by, math.pi / 2 + (rng.random() - 0.5) * 0.2, 20, 4, 3)
    for x in range(bx - 3, bx + 3):
        px[x, by] = DEAD[0] + (255,)
    img.save(OUT_PROPS / f"dead_tree_{'a' if seed % 2 else 'b'}.png")
    return img.size, (bx, by)


def make_ruins():
    """Ancient ruins: broken columns and a wall stub on a cracked floor
    (2x2 cells, 120x96, pivot at footprint centre 60x64)."""
    rng = random.Random(13)
    W, H, OX, OY = 120, 96, 60, 32
    c = IsoCanvas(W, H, OX, OY)
    floor = pal("#3e3a36", "#5a554e", "#6d675f", "#7e786e")

    def floor_tex(s, t, la, lb):
        if int(s) % 10 == 0 or int(t) % 10 == 0:
            return floor[0]
        return floor[1 + (int(s) // 10 + int(t) // 10) % 3]

    o = c.P(0.15, 0.15, 0)
    c.face(o, _sub(c.P(1.85, 0.15, 0), o), _sub(c.P(0.15, 1.85, 0), o), floor_tex)
    # missing floor slabs (holes show ash)
    for _ in range(5):
        gx, gy = rng.uniform(0.3, 1.6), rng.uniform(0.3, 1.6)
        o = c.P(gx, gy, 0)
        c.face(o, _sub(c.P(gx + 0.2, gy, 0), o), _sub(c.P(gx, gy + 0.2, 0), o), flat(rgb("#2c2928")))
    # wall stub along the back edge, broken tops
    c.box_faces(0.2, 0.2, 1.7, 0.45, 0, 18, stone_tex(STONE_L, rng, 7, 4), stone_tex(STONE_R, rng, 7, 4))
    for (gx, height) in ((0.35, 30), (1.05, 22), (1.55, 34)):
        c.box_faces(gx, 0.5, gx + 0.2, 0.7, 0, height, stone_tex(pal("#77736a", "#b3ae9f", "#a7a294", "#bdb8a9"), rng, 4, 5),
                    stone_tex(STONE_R, rng, 4, 5), flat(rgb("#c9c4b4")))
    # fallen column drum
    c.box_faces(1.2, 1.3, 1.6, 1.5, 0, 7, flat(rgb("#a7a294")), flat(rgb("#77736a")), flat(rgb("#bdb8a9")))
    # faint aether glow pixels (lore hint of ancient magic)
    for _ in range(6):
        p = c.P(rng.uniform(0.4, 1.6), rng.uniform(0.6, 1.6), rng.uniform(2, 12))
        c.px[int(p[0]), int(p[1])] = rgb("#7fd6d0") + (255,)
    c.img.save(OUT_PROPS / "ruins.png")
    return c.img.size, (OX, OY + 32)


def make_mine_entrance():
    """Abandoned mine: timber-framed hole in a rock mound (64x52, pivot 32x40)."""
    rng = random.Random(29)
    w, h = 64, 52
    img, px = new_sprite(w, h)
    bx, by = 32, 40
    draw_shadow(px, w, h, bx + 4, by, 26, 6)
    for y in range(h):
        for x in range(w):
            dx, dy = (x + 0.5 - bx) / 27, (y + 0.5 - (by - 10)) / 18
            d = dx * dx + dy * dy
            if d <= 1 and y <= by:
                n = (dx, dy - 0.3, math.sqrt(max(0.0, 1 - d)))
                px[x, y] = STONE[shade_index(n, STONE, -0.35 + (rng.random() - 0.5) * 0.2)] + (255,)
    # dark opening with timber frame
    for y in range(by - 16, by):
        for x in range(bx - 7, bx + 7):
            px[x, y] = rgb("#141110") + (255,)
    for y in range(by - 18, by):
        for x in (bx - 9, bx - 8, bx + 7, bx + 8):
            px[x, y] = (BARK[2] if x in (bx - 9, bx + 7) else BARK[1]) + (255,)
    for x in range(bx - 10, bx + 10):
        px[x, by - 18] = BARK[3] + (255,)
        px[x, by - 17] = BARK[1] + (255,)
    # broken cart rail and a few ore lumps
    for x in range(bx - 4, bx + 4):
        px[x, by + 2] = BARK[0] + (255,)
    for (ox, oy) in ((bx + 12, by), (bx + 15, by - 1), (bx - 14, by + 1)):
        px[ox, oy] = ORE[2] + (255,)
        px[ox + 1, oy] = ORE[1] + (255,)
    img.save(OUT_PROPS / "mine_entrance.png")
    return img.size, (bx, by)


def make_poi_icon():
    """Small gold star for discovered points of interest (minimap / HUD)."""
    img, px = new_sprite(9, 9)
    gold, dark = rgb("#e8cc78"), rgb("#6b4a1e")
    pts = [(4, 0), (4, 1), (3, 2), (4, 2), (5, 2), (0, 3), (1, 3), (2, 3), (3, 3), (4, 3), (5, 3), (6, 3), (7, 3), (8, 3),
           (2, 4), (3, 4), (4, 4), (5, 4), (6, 4), (3, 5), (4, 5), (5, 5), (2, 6), (3, 6), (5, 6), (6, 6), (1, 7), (2, 7),
           (6, 7), (7, 7), (1, 8), (7, 8)]
    for p in pts:
        px[p] = gold + (255,)
    for p in ((4, 3), (4, 4)):
        px[p] = dark + (255,)
    img.save(OUT_UI / "icon_poi.png")


def make_gold_icon():
    img, px = new_sprite(16, 16)
    for (cx, cy) in ((6, 11), (10, 11), (8, 7)):
        for y in range(16):
            for x in range(16):
                dx, dy = (x + 0.5 - cx) / 3.6, (y + 0.5 - cy) / 2.3
                if dx * dx + dy * dy <= 1:
                    idx = 3 if dy < -0.3 and dx < 0.2 else 2 if dy < 0.4 else 1
                    px[x, y] = GOLD_ORE[idx] + (255,)
    filled = {(x, y) for y in range(16) for x in range(16) if px[x, y][3]}
    for (x, y) in filled:
        for ddx, ddy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
            n = (x + ddx, y + ddy)
            if n not in filled and 0 <= n[0] < 16 and 0 <= n[1] < 16:
                px[n] = rgb("#1a120c") + (255,)
    img.save(OUT_UI / "icon_gold.png")


def make_carry_gold():
    from generate_settlement_art import OUT_UNITS
    img, px = new_sprite(10, 7)
    for y in range(7):
        for x in range(10):
            dx, dy = (x + 0.5 - 5) / 4.8, (y + 0.5 - 3.8) / 3.2
            if dx * dx + dy * dy <= 1:
                px[x, y] = (rgb("#8a7448") if dy > 0.3 else rgb("#b09a68")) + (255,)
    for (x, y) in ((4, 1), (5, 1), (6, 2), (3, 2)):
        px[x, y] = GOLD_ORE[3] + (255,)
    img.save(OUT_UNITS / "carry_gold.png")


if __name__ == "__main__":
    print("dead_tree_a", make_dead_tree(1))
    print("dead_tree_b", make_dead_tree(4))
    print("ruins", make_ruins())
    print("mine_entrance", make_mine_entrance())
    make_poi_icon()
    print("gold_mine", make_gold_mine())
    print("gold_mine_depleted", make_gold_mine(True))
    make_gold_icon()
    make_carry_gold()
    print("done")
