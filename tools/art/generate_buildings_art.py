#!/usr/bin/env python3
"""Buildings of Esterval and the Ashen Order (2x art rework) with their
construction stages.

Every building keeps its old footprint, silhouette and pivot; the canvas is
twice as large (Sprite2D.scale = 0.5, offset = 2x the old offset). Next to
each <name>.png a <name>_construction.png holds two frames side by side:
0 = staked foundation and materials, 1 = timber framework with scaffolding.
Run:  python3 tools/art/generate_buildings_art.py
"""
import math
import random

from PIL import Image

from ac_iso import (lit_windows, save_fx, GLASS_WARM, GLASS, LIT, SHADE, TOP, Iso, _h, construction_sheet, door, flagstones, flat,
                    gable_roof_x, gable_roof_y, logs, overlay, planks, pyramid_roof, rubble_stone,
                    shingles, stone, thatch, timber, tone, window, arch_dark, _sub)
from ac_kit import OUT_BUILD, P, Raster, ramp, rgb, save, shadow_ellipse

STONE = P["stone_warm"]
STONE_C = ramp("#2a2a2a", "#3c3b38", "#54524c", "#6c6a62", "#86837a", "#a29e94", "#bdb9ae")
PLASTER = ramp("#6e6250", "#9a8a6c", "#b8a682", "#d0c09a", "#e0d2ae", "#efe4c6")
BEAM = ramp("#1e140c", "#2e1f14", "#432d1c", "#5a3d26", "#6e4c30", "#86603e")
WOOD = P["wood"]
ROOF = ramp("#1a1311", "#271d1b", "#382a26", "#4a3832", "#5e4840", "#765c50", "#8e7262")
SLATE = ramp("#10161c", "#18212a", "#222e38", "#2e3d4a", "#3e5062", "#52677c", "#6a8096")
THATCH = ramp("#3a2c12", "#5e4720", "#806230", "#a0803c", "#bc9a4c", "#d6b662", "#e8cc80")
BASALT = ramp("#0e0c0c", "#181514", "#221e1d", "#2e2827", "#3c3432", "#4c4240", "#5e524e")
GOLD = P["gold"]
BURG = P["burgundy"]
IRON = P["iron"]
EMBER = P["ember"]


# ---------------------------------------------------------------------------
# small props drawn with the sprite raster and pasted on the canvas
# ---------------------------------------------------------------------------
def banner_sprite(field="burgundy", trim="gold", emblem="crown", pole_h=52, w=20, h=28, wave=1.0):
    W, H = w + 10, pole_h + 6
    R = Raster(W, H)
    px = 3
    pole = R.m(BEAM)
    R.capsule((px, H - 1), (px, 3), 1.2, 1.0, pole)
    R.ellipse(px, 2.5, 1.8, 1.8, R.m(trim))
    cloth = R.m(field)
    top = 6
    pts = []
    for i in range(9):
        x = px + 1 + w * i / 8
        pts.append((x, top + math.sin(i * 0.9) * wave))
    bottom = []
    for i in range(8, -1, -1):
        x = px + 1 + w * i / 8
        y = top + h + math.sin(i * 0.9 + 0.4) * wave
        if i in (2, 3, 5, 6):
            y -= 0
        bottom.append((x, y - (3 if i == 4 else 0)))
    R.poly(pts + bottom, cloth, cyl=0.0, normal=(0, 0, 1))
    # folds: alternate light/dark vertical bands
    for i in range(1, 8, 2):
        x = px + 1 + w * i / 8
        R.line((x, top + 1), (x, top + h - 2), cloth, width=1.6, normal=(0.7, 0, 0.5))
    tm = R.m(trim)
    R.line((px + 1, top), (px + 1 + w, top + math.sin(8 * 0.9) * wave), tm, width=1.2)
    cx, cy = px + 1 + w / 2, top + h * 0.45
    g = R.m(trim, "glow") if trim == "ember" else R.m(trim)
    if emblem == "crown":
        R.poly([(cx - 5, cy + 2), (cx + 5, cy + 2), (cx + 5, cy - 2), (cx + 3, cy), (cx, cy - 4),
                (cx - 3, cy), (cx - 5, cy - 2)], g, normal=(-0.3, -0.5, 0.8))
        R.line((cx - 5, cy + 3.5), (cx + 5, cy + 3.5), g, width=1.2)
    elif emblem == "book":
        R.rect(cx - 5, cy - 3, cx - 0.5, cy + 3, g)
        R.rect(cx + 0.5, cy - 3, cx + 5, cy + 3, g)
        R.line((cx, cy - 3), (cx, cy + 3), R.m(BEAM), width=1)
    elif emblem == "mountain":   # Stone Alliance: a peak with a snow cap
        R.poly([(cx - 6, cy + 4), (cx - 1.5, cy - 4), (cx + 1, cy - 1), (cx + 2.5, cy - 3), (cx + 6, cy + 4)], g,
               normal=(-0.3, -0.5, 0.8))
        R.poly([(cx - 3.2, cy - 1), (cx - 1.5, cy - 4), (cx + 0.2, cy - 1.8)], R.m(ramp("#c8d0d8", "#f4f8fc"), "glow"))
    elif emblem == "flame":
        R.poly([(cx - 4, cy + 4), (cx + 4, cy + 4), (cx + 2, cy - 1), (cx + 0.5, cy - 6), (cx - 1, cy - 1),
                (cx - 2.5, cy - 3)], g, normal=(0, -0.3, 1))
        R.ellipse(cx, cy + 1.5, 1.6, 2.0, R.m("ember", "glow"))
    img = R.to_image()
    return img, (px, H - 1)


def brazier_sprite(big=False):
    k = 1.4 if big else 1.0
    W, H = int(22 * k), int(34 * k)
    R = Raster(W, H)
    cx = W / 2
    iron = R.m(IRON)
    R.capsule((cx, H - 1), (cx, H - 14 * k), 1.6 * k, 1.2 * k, iron)
    R.line((cx - 5 * k, H - 1), (cx, H - 5 * k), iron, width=1.4)
    R.line((cx + 5 * k, H - 1), (cx, H - 5 * k), iron, width=1.4)
    R.ellipse(cx, H - 15 * k, 6.5 * k, 3.4 * k, iron, bulge=0.7)
    R.ellipse(cx, H - 16.5 * k, 5.0 * k, 1.8 * k, R.m(EMBER, "glow"))
    fl = R.m(EMBER)
    R.poly([(cx - 4.5 * k, H - 17 * k), (cx + 4.5 * k, H - 17 * k), (cx + 2 * k, H - 25 * k),
            (cx + 0.5 * k, H - 31 * k), (cx - 1.5 * k, H - 24 * k), (cx - 3.5 * k, H - 27 * k)], fl,
           normal=(0, -1, 0.4))
    R.ellipse(cx, H - 20 * k, 2.2 * k, 3.2 * k, R.m(EMBER, "glow"))
    return R.to_image(), (cx, H - 1)


def barrel_sprite():
    W, H = 18, 24
    R = Raster(W, H)
    w = R.m(WOOD)
    R.capsule((9, 19), (9, 7), 7.0, 7.0, w, flat=0.2)
    R.ellipse(9, 5.5, 6.4, 2.6, R.m(WOOD), bulge=0.2)
    hoop = R.m(IRON)
    for y in (8.5, 17):
        R.line((2.5, y), (15.5, y + 0.5), hoop, width=1.2)
    return R.to_image(), (9, 22)


def sack_sprite(seed=0):
    W, H = 18, 18
    R = Raster(W, H)
    m = R.m(P["linen"])
    R.ellipse(9, 11, 6.5, 5.5, m)
    R.ellipse(9, 6, 3.2, 2.6, m)
    R.line((6.5, 6.8), (11.5, 6.8), R.m(P["leather"]), width=1)
    return R.to_image(), (9, 16)


def spear_rack_sprite():
    W, H = 60, 50
    R = Raster(W, H)
    wood = R.m(BEAM)
    steel = R.m("steel")
    for i in range(5):
        x0 = 6 + i * 9
        y0 = H - 4 - i * 4.5
        R.line((x0, y0), (x0 + 2, y0 - 34), wood, width=1.6)
        R.poly([(x0 + 1, y0 - 34), (x0 + 3.4, y0 - 34), (x0 + 2.6, y0 - 41)], steel, normal=(-0.5, -0.5, 0.7))
    R.line((3, H - 16), (52, H - 37), wood, width=2.2)
    return R.to_image(), (6, H - 4)


def dummy_sprite():
    W, H = 30, 44
    R = Raster(W, H)
    wood = R.m(BEAM)
    straw = R.m(THATCH)
    R.capsule((15, H - 1), (15, 8), 1.4, 1.2, wood)
    R.line((4, 18), (26, 18), wood, width=2)
    R.ellipse(15, 24, 6.5, 8.0, straw)
    R.ellipse(15, 8, 4.5, 4.5, straw)
    R.line((10, 24), (20, 23), R.m("leather"), width=1.2)
    return R.to_image(), (15, H - 1)


def crown_sprite():
    W, H = 46, 34
    R = Raster(W, H)
    g = R.m(GOLD)
    cx, cy = W / 2, 20
    R.capsule((cx - 16, cy + 4), (cx + 16, cy + 4), 3.0, 3.0, g)
    for k, dx in enumerate((-15, -7.5, 0, 7.5, 15)):
        hgt = 11 if k == 2 else (8 if k % 2 == 0 else 6)
        R.poly([(dx + cx - 3.5, cy + 3), (dx + cx + 3.5, cy + 3), (dx + cx, cy + 3 - hgt)], g, normal=(-0.2, -0.4, 0.9))
        R.ellipse(dx + cx, cy + 2 - hgt, 1.7, 1.7, R.m(EMBER, "glow"))
    R.ellipse(cx, cy + 4, 2.0, 2.0, R.m("burgundy"))
    for dx in (-10, 10):
        R.ellipse(cx + dx, cy + 4, 1.4, 1.4, R.m(ramp("#0e3a3a", "#1f6262", "#3a9894", "#7fd6d0")))
    img = R.to_image()
    return img, (cx, cy + 8)


def glow(c, center, r, color, alpha=70):
    """Soft additive-looking glow made of dithered translucent pixels; also
    marks a light for the game (lamp for gold, fire for ember)."""
    c.mark("lamp" if tuple(color) == tuple(GOLD[4]) else "fire", center)
    x0, y0 = center
    for y in range(int(y0 - r), int(y0 + r) + 1):
        for x in range(int(x0 - r), int(x0 + r) + 1):
            d = math.hypot(x - x0, (y - y0) * 1.3) / r
            if d < 1 and (x + y) % 2 == 0 and 0 <= x < c.w and 0 <= y < c.h:
                old = c.px[x, y]
                if old[3] == 0:
                    c.px[x, y] = tuple(color) + (int(alpha * (1 - d)),)


def chimney(c, x0, y0, s, z0, z1, seed):
    c.box(x0, y0, x0 + s, y0 + s, z0, z1, stone(STONE, LIT, seed, 8, 5), stone(STONE, SHADE, seed, 8, 5),
          flat(rgb("#1a1614")), ao=False)
    c.box(x0 - 0.03, y0 - 0.03, x0 + s + 0.03, y0 + s + 0.03, z1, z1 + 2, flat(STONE[5]), flat(STONE[3]),
          flat(rgb("#141010")), ao=False)
    # wisps of smoke
    top = c.P(x0 + s / 2, y0 + s / 2, z1 + 2)
    c.mark("smoke", top)
    smoke = [(0, -6, 3.0), (3, -13, 3.6), (1, -21, 4.2)]
    for dx, dy, r in smoke:
        for yy in range(int(-r), int(r) + 1):
            for xx in range(int(-r * 1.3), int(r * 1.3) + 1):
                if (xx / (r * 1.3)) ** 2 + (yy / r) ** 2 <= 1 and (xx + yy) % 2 == 0:
                    X, Y = int(top[0] + dx + xx), int(top[1] + dy + yy)
                    if 0 <= X < c.w and 0 <= Y < c.h and c.px[X, Y][3] == 0:
                        c.put(X, Y, (150, 145, 140) if yy < 0 else (110, 106, 102), 110)


# ---------------------------------------------------------------------------
# Esterval
# ---------------------------------------------------------------------------
def hall_tower(c, x0, y0, s, z1, seed, roof_z=28, banner=None):
    """A square stone tower with arrow slits, a parapet and a slate spire."""
    slits = lambda shade: overlay(stone(STONE_C, shade, seed, 10, 7), [
        (int(s * 32) - 2, z1 - 22, int(s * 32) + 1, z1 - 12, lambda a, b, w, h: GLASS[0]),
        (int(s * 32) - 2, z1 - 48, int(s * 32) + 1, z1 - 38, lambda a, b, w, h: GLASS[0])])
    c.box(x0, y0, x0 + s, y0 + s, 0, z1, slits(LIT), slits(SHADE), ao=False)
    d = 0.04
    c.box(x0 - d, y0 - d, x0 + s + d, y0 + s + d, z1, z1 + 5, stone(STONE_C, LIT, seed + 1, 6, 5),
          stone(STONE_C, SHADE, seed + 1, 6, 5), flagstones(STONE_C, TOP, seed, 6), ao=False)
    apex = pyramid_roof(c, x0 - d, y0 - d, x0 + s + d, y0 + s + d, z1 + 5, z1 + 5 + roof_z,
                        shingles(SLATE, 0, seed, 4, 6), shingles(SLATE, -2, seed + 1, 4, 6))
    if banner:
        img, piv = banner_sprite(*banner, pole_h=26, w=12, h=16)
        c.paste(img, apex, piv)
    return apex


def build_town_hall(level=1):
    """Town Hall; level 2 (era «Возрождение») adds a keep tower, level 3
    («Железный век» and later) a stone upper floor and three towers."""
    W, H, OX, OY = 212, 236, 104, 132
    c = Iso(W, H, OX, OY)
    plat_r = STONE_C
    c.box(0.12, 0.12, 2.88, 2.88, 0, 4, stone(plat_r, LIT, 1, 18, 8), stone(plat_r, SHADE, 1, 18, 8),
          flagstones(plat_r, TOP, 2, 16))
    if level >= 2:   # the keep rises behind the hall
        hall_tower(c, 0.2, 0.2, 0.62, 100, 31, 30, ("burgundy", "gold", "crown"))
    gf_l = overlay(stone(STONE, LIT, 3, 14, 8, mossy=0.25), [
        (29, 0, 39, 17, door(WOOD, IRON, STONE, LIT, handle=GOLD[4])),
        (9, 8, 16, 16, window(STONE, LIT, lit=True)), (52, 8, 59, 16, window(STONE, LIT)),
    ])
    gf_r = overlay(stone(STONE, SHADE, 4, 14, 8, mossy=0.25), [
        (13, 8, 20, 16, window(STONE, SHADE)), (47, 8, 54, 16, window(STONE, SHADE, lit=True)),
    ])
    c.box(0.45, 0.45, 2.55, 2.55, 4, 28, gf_l, gf_r, record=True)
    # stone steps in front of the door, lantern posts
    c.box(1.25, 2.55, 1.75, 2.85, 0, 3, stone(STONE_C, LIT, 5, 10, 3), stone(STONE_C, SHADE, 5, 10, 3),
          flagstones(STONE_C, TOP, 5, 8))
    upper = (lambda shade: stone(STONE_C, shade, 61, 14, 8)) if level >= 3 else \
        (lambda shade: timber(PLASTER, BEAM, shade, posts=30))
    uf_l = overlay(upper(LIT), [
        (12, 6, 19, 16, window(BEAM, LIT, lit=True)), (31, 6, 38, 16, window(BEAM, LIT)),
        (50, 6, 57, 16, window(BEAM, LIT, lit=True)),
    ])
    uf_r = overlay(upper(SHADE), [
        (20, 6, 27, 16, window(BEAM, SHADE)), (46, 6, 53, 16, window(BEAM, SHADE, lit=True)),
    ])
    c.box(0.38, 0.38, 2.62, 2.62, 28, 50, uf_l, uf_r)
    # floor beam between the storeys
    c.box(0.37, 0.37, 2.63, 2.63, 27, 29, flat(BEAM[3]), flat(BEAM[1]), ao=False)
    zt, zr, ym = 50, 88, 1.5
    gable = timber(PLASTER, BEAM, SHADE, posts=26, brace=False)
    gable_roof_x(c, 0.38, 2.62, 0.38, 2.62, zt, zr, shingles(ROOF, 0, 6, mossy=0.03),
                 shingles(ROOF, -1, 7), lambda s, t, la, lb: BEAM[2] if t < 4 else gable(s, t, la, lb),
                 ROOF[0], eave=0.16)
    chimney(c, 0.75, 1.62, 0.28, 74, 98, 8)
    # dormer-like round window on the gable
    g = c.P(2.62, ym, 64)
    for dy in range(-6, 7):
        for dx in range(-5, 6):
            if dx * dx / 25 + dy * dy / 36 <= 1:
                c.put(g[0] + dx, g[1] + dy, BEAM[1] if dx * dx / 25 + dy * dy / 36 > 0.55 else (GLASS[2] if dx > 0 else GLASS[4]))
    top = c.P(2.56, ym, zr)
    img, piv = banner_sprite("burgundy", "gold", "crown", pole_h=58, w=22, h=30)
    c.paste(img, top, piv)
    # lanterns by the door
    for lx in (1.18, 1.82):
        p = c.P(lx, 2.6, 4)
        c.vline(p, 22, IRON[1], 2, IRON[3])
        for dy in range(-27, -21):
            for dx in range(-2, 3):
                c.put(p[0] + dx, p[1] + dy, GOLD[4] if abs(dx) < 2 and -26 < dy < -22 else IRON[2])
        glow(c, (p[0], p[1] - 24), 9, GOLD[4], 60)
    # barrels and sacks by the right wall
    b, bp = barrel_sprite()
    c.paste(b, c.P(2.75, 0.9, 4), bp)
    s_, sp = sack_sprite()
    c.paste(s_, c.P(2.78, 1.25, 4), sp)
    if level >= 3:   # corner towers in front: a castle
        hall_tower(c, 0.14, 2.24, 0.5, 64, 41, 22, ("burgundy", "gold", "crown"))
        hall_tower(c, 2.24, 0.14, 0.5, 64, 51, 22, ("burgundy", "gold", "crown"))
    c.ground_shadow(2.88, 0.12, 2.88)
    return c, dict(footprint=(0.12, 0.12, 2.88, 2.88), roof=("x", 50, 88))


def build_tower():
    """Watch tower (1x1): stone shaft with slits, a timber fighting platform
    with a parapet, a slate spire and a pennant."""
    W, H, OX, OY = 84, 150, 42, 108
    c = Iso(W, H, OX, OY)
    x0, y0, x1, y1 = 0.22, 0.22, 0.78, 0.78
    c.box(0.12, 0.12, 0.88, 0.88, 0, 4, rubble_stone(STONE, LIT, 3), rubble_stone(STONE, SHADE, 4),
          flagstones(STONE_C, TOP, 5, 8))
    slit = lambda w, h_: (lambda a, b, ww, hh: GLASS[0])
    left = overlay(stone(STONE_C, LIT, 6, 10, 7, mossy=0.3), [(7, 10, 10, 20, slit(0, 0)), (7, 34, 10, 44, slit(0, 0))])
    right = overlay(stone(STONE_C, SHADE, 7, 10, 7), [(7, 22, 10, 32, slit(0, 0))])
    c.box(x0, y0, x1, y1, 4, 58, left, right, record=True)
    # timber platform overhanging on beams, with a plank parapet
    c.box(x0 - 0.1, y0 - 0.1, x1 + 0.1, y1 + 0.1, 58, 61, flat(BEAM[3]), flat(BEAM[1]), planks(WOOD, TOP, 8, 6), ao=False)
    for k in range(4):
        t = 0.08 + k * 0.28
        p = c.P(x0 - 0.06 + t, y1 + 0.08, 58)
        c.line(p, (p[0] - 3, p[1] + 10), BEAM[1], 2)
    def parapet(shade):
        def f(s_, t, la, lb):
            if int(t) >= int(lb) - 4 and int(s_) % 12 < 5:
                return None
            return tone(WOOD, 1 if int(s_) % 6 == 0 else 3, shade)
        return f
    c.box(x0 - 0.1, y0 - 0.1, x1 + 0.1, y1 + 0.1, 61, 70, parapet(LIT), parapet(SHADE), ao=False)
    apex = pyramid_roof(c, x0 - 0.02, y0 - 0.02, x1 + 0.02, y1 + 0.02, 70, 96,
                        shingles(SLATE, 0, 9, 4, 6), shingles(SLATE, -2, 10, 4, 6))
    img, piv = banner_sprite("burgundy", "gold", "crown", pole_h=22, w=10, h=12)
    c.paste(img, apex, piv)
    c.mark("lamp", c.P(x1 + 0.1, y1 + 0.1, 66))
    c.ground_shadow(0.88, 0.12, 0.88)
    return c, dict(footprint=(0.1, 0.1, 0.9, 0.9), roof=None)


def build_warehouse():
    W, H, OX, OY = 148, 132, 74, 60
    c = Iso(W, H, OX, OY)
    x0, y0, x1, y1 = 0.22, 0.22, 1.78, 1.78
    c.box(x0, y0, x1, y1, 0, 4, rubble_stone(STONE, LIT, 1), rubble_stone(STONE, SHADE, 2))

    def big_door(s, t, w, h):
        si, ti = int(s), int(t)
        if si < 2 or si >= int(w) - 2 or ti >= int(h) - 2 or si in (int(w // 2) - 1, int(w // 2)):
            return BEAM[2]
        if abs((si - 2) * (h - 4) / (w / 2 - 3) - (ti - 2)) < 1.5 and si < w // 2:
            return BEAM[3]
        return tone(WOOD, 1 + (si % 6 == 0 and 0 or 1) + (ti % 8 == 0 and -1 or 0))
    left = overlay(planks(WOOD, LIT, 11, 8), [(15, 0, 35, 17, big_door), (39, 8, 45, 15, window(BEAM, LIT))])
    right = overlay(planks(WOOD, SHADE, 12, 8), [(12, 8, 18, 15, window(BEAM, SHADE)),
                                                 (32, 8, 38, 15, window(BEAM, SHADE))])
    c.box(x0, y0, x1, y1, 4, 28, left, right, record=True)
    # corner posts
    for (px_, py_) in ((x0, y1 - 0.06), (x1 - 0.06, y1 - 0.06), (x1 - 0.06, y0)):
        c.box(px_, py_, px_ + 0.06, py_ + 0.06, 4, 28, flat(BEAM[3]), flat(BEAM[1]), ao=False)
    gable = planks(WOOD, LIT, 14, 6)
    gable_roof_y(c, x0, x1, y0, y1, 28, 52, shingles(ROOF, -1, 15), shingles(ROOF, 0, 16),
                 lambda s, t, la, lb: BEAM[2] if t < 4 else gable(s, t, la, lb), ROOF[0], eave=0.12)
    # hoist beam with a pulley on the gable
    hp = c.P((x0 + x1) / 2, y1 + 0.04, 46)
    for k in range(18):
        c.put(hp[0] - 6 + k * 0.3, hp[1] + k * 0.15, BEAM[3])
    c.line((hp[0] - 1, hp[1] + 3), (hp[0] - 1, hp[1] + 22), rgb("#c8b088"))
    # awning over the door (lean-to on two posts)
    ax0, ax1 = 0.6, 1.3
    o = c.P(ax0, y1, 20)
    c.face(o, _sub(c.P(ax1, y1, 20), o), _sub(c.P(ax0, y1 + 0.35, 14), o), shingles(ROOF, 1, 17, 5, 7))
    for px_ in (ax0 + 0.02, ax1 - 0.04):
        c.vline(c.P(px_, y1 + 0.33, 0), 28, BEAM[2], 2, BEAM[4])
    # goods outside: crates, sacks, barrels, a log pile
    for (cx_, cy_, sz, hz) in ((1.86, 0.45, 0.22, 7), (1.86, 0.75, 0.2, 6), (1.9, 0.5, 0.16, 12)):
        c.box(cx_, cy_, cx_ + sz, cy_ + sz, 0 if hz < 10 else 7, hz if hz < 10 else 12,
              planks(WOOD, LIT, 20, 5), planks(WOOD, SHADE, 21, 5), planks(WOOD, TOP, 22, 5), ao=False)
    for (sx, sy) in ((1.95, 1.15), (2.02, 1.32)):
        s_, sp = sack_sprite()
        c.paste(s_, c.P(sx, sy, 0), sp)
    b, bp = barrel_sprite()
    c.paste(b, c.P(0.1, 1.95, 0), bp)
    c.ground_shadow(x1, y0 + 0.1, y1)
    return c, dict(footprint=(0.1, 0.1, 1.9, 1.9), roof=("y", 28, 52))


def build_house():
    W, H, OX, OY = 148, 118, 74, 50
    c = Iso(W, H, OX, OY)
    x0, y0, x1, y1 = 0.38, 0.38, 1.62, 1.62
    c.box(x0, y0, x1, y1, 0, 3, rubble_stone(STONE, LIT, 3), rubble_stone(STONE, SHADE, 4))
    left = overlay(logs(WOOD, LIT, 5, 7), [
        (17, 0, 25, 14, door(WOOD, IRON, BEAM, LIT, handle=GOLD[3])),
        (6, 6, 12, 13, window(BEAM, LIT, lit=True)), (30, 6, 36, 13, window(BEAM, LIT)),
    ])
    right = overlay(logs(WOOD, SHADE, 6, 7), [(16, 6, 22, 13, window(BEAM, SHADE, lit=True))])
    c.box(x0, y0, x1, y1, 3, 20, left, right, record=True)
    gable = planks(WOOD, SHADE, 7, 6)
    gable_roof_x(c, x0, x1, y0, y1, 20, 44, thatch(THATCH, 0, 8), thatch(THATCH, -1, 9),
                 lambda s, t, la, lb: BEAM[2] if t < 4 else gable(s, t, la, lb), THATCH[0], eave=0.14)
    chimney(c, 0.62, 1.05, 0.18, 38, 52, 10)
    # flower box under the lit window and a woodpile
    fb = c.P(0.5, y1, 9)
    for dx in range(0, 14):
        c.put(fb[0] + dx * 0.95, fb[1] + dx * 0.48, BEAM[3])
        c.put(fb[0] + dx * 0.95, fb[1] + dx * 0.48 + 1, BEAM[1])
        if dx % 2 == 0:
            col = [rgb("#e3c55a"), rgb("#b6475a"), rgb("#e8e2c8")][(dx // 2) % 3]
            c.put(fb[0] + dx * 0.95, fb[1] + dx * 0.48 - 1, col)
            c.put(fb[0] + dx * 0.95 + 1, fb[1] + dx * 0.48 - 1, P["moss"][3])
    for k in range(3):
        for j in range(2):
            p = c.P(1.75, 0.6 + j * 0.16 + k * 0.08, k * 3.0)
            for dy in range(-3, 4):
                for dx in range(-3, 4):
                    if dx * dx + dy * dy <= 10:
                        c.put(p[0] + dx, p[1] + dy, WOOD[4] if (dx * dx + dy * dy) % 5 else WOOD[2])
    c.ground_shadow(x1, y0 + 0.1, y1)
    return c, dict(footprint=(0.2, 0.2, 1.8, 1.8), roof=("x", 20, 44))


def build_academy():
    W, H, OX, OY = 148, 150, 74, 82
    c = Iso(W, H, OX, OY)
    x0, y0, x1, y1 = 0.3, 0.3, 1.7, 1.7
    c.box(x0, y0, x1, y1, 0, 4, stone(STONE_C, LIT, 1, 12, 8), stone(STONE_C, SHADE, 2, 12, 8))
    blue = ramp("#14243a", "#1e3452", "#2c4a70", "#3a6090", "#5a80b0", "#86a6cc")
    left = overlay(stone(STONE_C, LIT, 3, 14, 10), [
        (18, 0, 27, 15, door(WOOD, IRON, STONE_C, LIT, handle=GOLD[4])),
        (5, 7, 11, 16, window(STONE_C, LIT, glass=blue, arch=True)),
        (33, 7, 39, 16, window(STONE_C, LIT, glass=blue, arch=True, lit=True)),
    ])
    right = overlay(stone(STONE_C, SHADE, 4, 14, 10), [(14, 7, 20, 16, window(STONE_C, SHADE, glass=blue, arch=True))])
    c.box(x0, y0, x1, y1, 4, 24, left, right, record=True)
    gable = stone(STONE_C, SHADE, 5, 14, 10)
    gable_roof_x(c, x0, x1, y0, y1, 24, 44, shingles(SLATE, 0, 6, 5, 7), shingles(SLATE, -1, 7, 5, 7),
                 lambda s, t, la, lb: STONE_C[1] if t < 4 else gable(s, t, la, lb), SLATE[0], eave=0.12)
    tx0, ty0, tx1, ty1 = 0.25, 0.25, 0.75, 0.75
    c.box(tx0, ty0, tx1, ty1, 24, 56, stone(STONE_C, LIT, 8, 10, 8), stone(STONE_C, SHADE, 9, 10, 8), ao=False)
    c.box(tx0, ty0, tx1, ty1, 56, 66, overlay(timber(PLASTER, BEAM, LIT, posts=14, brace=False),
                                               [(6, 2, 12, 9, window(BEAM, LIT, lit=True))]),
          timber(PLASTER, BEAM, SHADE, posts=14, brace=False), ao=False)
    apex = pyramid_roof(c, tx0, ty0, tx1, ty1, 66, 86, shingles(SLATE, 0, 10, 4, 6), shingles(SLATE, -2, 11, 4, 6))
    img, piv = banner_sprite(blue, "gold", "book", pole_h=28, w=14, h=18)
    c.paste(img, apex, piv)
    # lectern with an open book by the door
    lp = c.P(0.45, y1 + 0.18, 0)
    c.vline(lp, 12, BEAM[2], 2, BEAM[4])
    for dx in range(-5, 6):
        c.put(lp[0] + dx, lp[1] - 13 - dx * 0.2, PLASTER[5] if dx != 0 else BEAM[1])
        c.put(lp[0] + dx, lp[1] - 12 - dx * 0.2, PLASTER[3])
    c.ground_shadow(x1, y0 + 0.1, y1)
    return c, dict(footprint=(0.15, 0.15, 1.85, 1.85), roof=("x", 24, 44))


def build_barracks():
    W, H, OX, OY = 212, 150, 104, 52
    c = Iso(W, H, OX, OY)
    x0, y0, x1, y1 = 0.3, 0.55, 2.7, 2.45
    c.box(x0, y0, x1, y1, 0, 6, rubble_stone(STONE, LIT, 1), rubble_stone(STONE, SHADE, 2))
    left = overlay(logs(WOOD, LIT, 3, 6), [
        (30, 0, 44, 17, door(WOOD, IRON, BEAM, LIT, handle=GOLD[3])),
        (8, 7, 15, 14, window(BEAM, LIT, lit=True)), (58, 7, 65, 14, window(BEAM, LIT)),
        (0, 0, 2, 20, lambda s, t, w, h: BEAM[3]), (73, 0, 76, 20, lambda s, t, w, h: BEAM[3]),
    ])
    right = overlay(logs(WOOD, SHADE, 4, 6), [(18, 7, 25, 14, window(BEAM, SHADE, lit=True)),
                                              (0, 0, 2, 20, lambda s, t, w, h: BEAM[1])])
    c.box(x0, y0, x1, y1, 6, 26, left, right, record=True)
    gable = planks(WOOD, SHADE, 5, 6)
    gable_roof_x(c, x0, x1, y0, y1, 26, 50, shingles(ROOF, 0, 6, mossy=0.04), shingles(ROOF, -1, 7),
                 lambda s, t, la, lb: BEAM[2] if t < 4 else gable(s, t, la, lb), ROOF[0], eave=0.14)
    # shields hung on the front wall
    for k, sx in enumerate((0.95, 2.05)):
        p = c.P(sx, y1, 18)
        for dy in range(-5, 6):
            for dx in range(-4, 5):
                d = dx * dx / 16 + dy * dy / 25
                if d <= 1:
                    col = IRON[2] if d > 0.6 else (BURG[3] if dx < 0 else BURG[2])
                    if d < 0.12:
                        col = GOLD[4]
                    c.put(p[0] + dx, p[1] + dy, col)
    top = c.P(x1 - 0.06, (y0 + y1) / 2, 50)
    img, piv = banner_sprite("burgundy", "gold", "crown", pole_h=44, w=16, h=22)
    c.paste(img, top, piv)
    img, piv = spear_rack_sprite()
    c.paste(img, c.P(0.5, y1 + 0.14, 0), piv)
    img, piv = dummy_sprite()
    c.paste(img, c.P(2.85, 2.2, 0), piv)
    c.ground_shadow(x1, y0 + 0.1, y1)
    return c, dict(footprint=(0.15, 0.4, 2.85, 2.6), roof=("x", 26, 50))


def build_altar():
    W, H, OX, OY = 212, 170, 106, 72
    c = Iso(W, H, OX, OY)
    stone_r = ramp("#2e2b28", "#3e3a36", "#58534c", "#726c63", "#8c877c", "#a6a194", "#c0bbad")
    OBS = ramp("#0c0a0a", "#161212", "#1e1a1a", "#2e2828", "#403838", "#544a48")
    c.box(0.2, 0.2, 2.8, 2.8, 0, 6, stone(stone_r, LIT, 1, 16, 6), stone(stone_r, SHADE, 2, 16, 6),
          flagstones(stone_r, TOP, 3, 14), record=True)
    c.box(0.7, 0.7, 2.3, 2.3, 6, 12, stone(stone_r, LIT, 4, 14, 6), stone(stone_r, SHADE, 5, 14, 6),
          flagstones(stone_r, TOP, 6, 12), ao=False)
    o = c.P(1.3, 2.8, 6)
    c.face(o, _sub(c.P(1.7, 2.8, 6), o), _sub(c.P(1.3, 2.3, 12), o),
           lambda s, t, la, lb: tone(BURG, 3 if 2 < s < la - 2 else 1) if 2 < s < la - 2 else GOLD[3])
    br, bp = brazier_sprite()
    c.paste(br, c.P(0.8, 0.8, 12), bp)
    c.mark("fire", _sub(c.P(0.8, 0.8, 12), (0, bp[1] - br.height * 0.35)))

    def obs(shade):
        def f(s, t, la, lb):
            if int(t) % 20 in (0, 1):
                return tone(OBS, 1, shade)
            return tone(OBS, 3 + (int(s) < 2) - (int(s) > la - 3), shade)
        return f
    c.box(1.33, 1.33, 1.67, 1.67, 12, 60, obs(LIT), obs(SHADE), flat(OBS[4]), ao=False)
    c.box(1.4, 1.4, 1.6, 1.6, 60, 66, obs(LIT), obs(SHADE), flat(OBS[5]), ao=False)
    for z in (22, 32, 42, 52):
        for (fx, fy, sgn) in ((1.5, 1.67, 1), (1.67, 1.5, -1)):
            p = c.P(fx, fy, z)
            for dx in range(-4, 5):
                if dx != 0:
                    c.put(p[0] + dx, p[1] + dx * 0.5 * sgn, EMBER[4] if abs(dx) < 3 else EMBER[2])
            c.put(p[0], p[1] - 2, EMBER[5]); c.put(p[0], p[1] + 2, EMBER[3])
    cr, cp = crown_sprite()
    cpos = c.P(1.5, 1.5, 82)
    glow(c, (cpos[0], cpos[1] + 4), 26, EMBER[3], 70)
    c.paste(cr, cpos, cp)
    for (bx, by) in ((2.2, 0.8), (0.8, 2.2), (2.2, 2.2)):
        br, bp = brazier_sprite()
        c.paste(br, c.P(bx, by, 12), bp)
        c.mark("fire", _sub(c.P(bx, by, 12), (0, bp[1] - br.height * 0.35)))
    c.ground_shadow(2.8, 0.3, 2.8)
    return c, dict(footprint=(0.2, 0.2, 2.8, 2.8), roof=None)


def build_shop():
    W, H, OX, OY = 148, 118, 74, 50
    c = Iso(W, H, OX, OY)
    x0, y0, x1, y1 = 0.35, 0.35, 1.65, 1.65
    CREAM = ramp("#8a7e66", "#b8ab8c", "#d8ccac", "#ece2c6", "#f8f0dc")
    c.box(x0, y0, x1, y1, 0, 3, rubble_stone(STONE, LIT, 1), rubble_stone(STONE, SHADE, 2), record=True)
    c.box(x0, y0, x1, y0 + 0.35, 3, 26, planks(WOOD, LIT, 3, 8), planks(WOOD, SHADE, 4, 8))
    # shelves with jars on the back wall
    for z in (12, 19):
        for i in range(9):
            p = c.P(x0 + 0.12 + i * 0.13, y0 + 0.36, z)
            col = [rgb("#c9302c"), rgb("#2f5596"), GOLD[4], rgb("#5b8a2e"), CREAM[3]][(i + z) % 5]
            for dy in range(4):
                c.put(p[0], p[1] - dy - 1, col)
                c.put(p[0] + 1, p[1] - dy - 1, tone([col], 0))
        a, b = c.P(x0 + 0.05, y0 + 0.36, z), c.P(x1 - 0.05, y0 + 0.36, z)
        c.line(a, b, BEAM[4], 1)
    c.box(x0 + 0.1, y1 - 0.45, x1 - 0.1, y1 - 0.15, 3, 12, planks(WOOD, LIT, 5, 6), planks(WOOD, SHADE, 6, 6),
          planks(WOOD, TOP, 7, 6, True))
    goods = [(rgb("#c9302c"), "potion"), (rgb("#2f5596"), "potion"), (GOLD[4], "coins"), (rgb("#5b8a2e"), "potion")]
    for i, (col, kind) in enumerate(goods):
        p = c.P(x0 + 0.35 + i * 0.28, y1 - 0.3, 12)
        if kind == "coins":
            for k in range(4):
                for dx in range(-3, 4):
                    c.put(p[0] + dx, p[1] - k * 1.5 - 1, GOLD[3 + (dx < 0)] if k < 3 else GOLD[5])
            continue
        for dy in range(7):
            w = 3 if dy < 5 else 1
            for dx in range(-w, w + 1):
                c.put(p[0] + dx, p[1] - dy - 1, col if dx < 1 else tone([col], 0))
        c.put(p[0] - 2, p[1] - 5, (255, 255, 255))
        c.put(p[0], p[1] - 9, rgb("#e8e0d0"))
    for (px_, py_) in ((x0 + 0.05, y1 - 0.1), (x1 - 0.05, y1 - 0.1), (x1 - 0.05, y0 + 0.4)):
        c.vline(c.P(px_, py_, 0), 68, BEAM[2], 3, BEAM[4])

    def awning(s, t, la, lb):
        stripe = int(s / 12) % 2 == 0
        r = BURG if stripe else CREAM
        i = 3 if t > 6 else 2
        if int(t) % 10 == 0:
            i -= 1
        return tone(r, i)
    o = c.P(x0 - 0.05, y0 + 0.3, 36)
    c.face(o, _sub(c.P(x1 + 0.05, y0 + 0.3, 36), o), _sub(c.P(x0 - 0.05, y1 + 0.05, 28), o), awning)
    # scalloped awning edge
    a, b = c.P(x0 - 0.05, y1 + 0.05, 28), c.P(x1 + 0.05, y1 + 0.05, 28)
    n = int(abs(b[0] - a[0]))
    for i in range(n):
        x = a[0] + i
        y = a[1] + (b[1] - a[1]) * i / n
        stripe = int(i / 12.5) % 2 == 0
        if i % 12 in (2, 3, 4, 5, 6, 7, 8, 9):
            c.put(x, y + 1, (BURG if stripe else CREAM)[2])
            if i % 12 in (4, 5, 6, 7):
                c.put(x, y + 2, (BURG if stripe else CREAM)[1])
    c.box(x1 - 0.05, y1 + 0.05, x1 + 0.3, y1 + 0.4, 0, 9, planks(WOOD, LIT, 8, 5), planks(WOOD, SHADE, 9, 5),
          planks(WOOD, TOP, 10, 5), ao=False)
    b_, bp = barrel_sprite()
    c.paste(b_, c.P(x0 + 0.15, y1 + 0.25, 0), bp)
    # hanging sign with a coin
    p = c.P(x1 - 0.05, y1 - 0.1, 30)
    sx, sy = int(p[0]) + 3, int(p[1])
    c.line((sx, sy), (sx + 10, sy), BEAM[2], 2)
    for yy in range(sy + 3, sy + 19):
        for xx in range(sx + 1, sx + 17):
            c.put(xx, yy, WOOD[3] if xx < sx + 15 and yy < sy + 17 else WOOD[1])
    for dy in range(-5, 6):
        for dx in range(-5, 6):
            d = dx * dx + dy * dy
            if d <= 25:
                c.put(sx + 9 + dx, sy + 11 + dy, GOLD[5] if d < 4 and dx < 0 else (GOLD[3] if d <= 16 else GOLD[1]))
    c.ground_shadow(x1, y0 + 0.1, y1)
    return c, dict(footprint=(0.2, 0.2, 1.8, 1.8), roof=None)


# ---------------------------------------------------------------------------
# Ashen Order
# ---------------------------------------------------------------------------
def seams(tex, seed=0):
    """Basalt with glowing ember seams."""
    def f(s, t, la, lb):
        c = tex(s, t, la, lb)
        si, ti = int(s), int(t)
        if _h(seed, si // 2, ti) < 0.004 or (ti % 18 == 0 and _h(seed + 1, si // 3) < 0.25):
            return EMBER[3] if _h(seed + 2, si, ti) > 0.5 else EMBER[2]
        return c
    return f


def ash_banner(c, x, y, z, height=22):
    img, piv = banner_sprite("burgundy", "ember", "flame", pole_h=height * 2, w=12, h=18)
    c.paste(img, c.P(x, y, z), piv)


def build_temple():
    W, H, OX, OY = 212, 196, 104, 92
    c = Iso(W, H, OX, OY)
    x0, y0, x1, y1 = 0.3, 0.3, 2.7, 2.7
    c.box(x0, y0, x1, y1, 0, 8, seams(stone(BASALT, LIT, 1, 16, 8)), seams(stone(BASALT, SHADE, 2, 16, 8)),
          flagstones(BASALT, TOP, 3, 14))

    def door_(s, t, w, h):
        k = int(t) - (int(h) - 8)
        if k >= 0 and (s < k * 1.5 + 1 or s >= w - k * 1.5 - 1):
            return None
        if s < 2 or s >= w - 2:
            return EMBER[2]
        return tone(GLASS, 0) if t > 3 else EMBER[3]
    left = overlay(seams(stone(BASALT, LIT, 4, 14, 8), 4), [
        (32, 0, 46, 23, door_), (10, 10, 16, 19, window(BASALT, LIT, lit=True, arch=True)),
        (60, 10, 66, 19, window(BASALT, LIT, lit=True, arch=True))])
    right = overlay(seams(stone(BASALT, SHADE, 5, 14, 8), 5), [(22, 10, 28, 19, window(BASALT, SHADE, lit=True, arch=True))])
    c.box(x0 + 0.1, y0 + 0.1, x1 - 0.1, y1 - 0.1, 8, 40, left, right, record=True)
    gable = seams(stone(BASALT, SHADE, 6, 12, 8), 6)
    gable_roof_x(c, x0, x1, y0 + 0.1, y1 - 0.1, 40, 72, shingles(SLATE, -1, 7, 5, 7), shingles(SLATE, -2, 8, 5, 7),
                 lambda s, t, la, lb: EMBER[1] if t < 3 else gable(s, t, la, lb), SLATE[0], eave=0.16)
    top = c.P((x0 + x1) / 2, (y0 + y1) / 2, 72)
    sx, sy = top
    for k in range(52):
        w = max(0, 6 - k // 9)
        for dx in range(-w, w + 1):
            c.put(sx + dx, sy - k, BASALT[4] if dx < 0 else (BASALT[2] if dx > 0 else BASALT[3]))
        if k % 13 == 6:
            c.put(sx, sy - k, EMBER[3])
    for k in range(7):
        c.put(sx, sy - 52 - k, EMBER[3 + (k > 3)])
        c.put(sx - 1, sy - 53 - k // 2, EMBER[2])
    glow(c, (sx, sy - 56), 12, EMBER[4], 80)
    for bx in (1.2, 2.0):
        br, bp = brazier_sprite()
        c.paste(br, c.P(bx, 2.85, 0), bp)
        c.mark("fire", _sub(c.P(bx, 2.85, 0), (0, bp[1] - br.height * 0.35)))
    ash_banner(c, 0.35, 2.75, 8, 24)
    c.ground_shadow(x1, y0 + 0.1, y1)
    return c, dict(footprint=(0.2, 0.2, 2.8, 2.8), roof=("x", 40, 72), stone=BASALT)


def build_cell():
    W, H, OX, OY = 148, 118, 74, 50
    c = Iso(W, H, OX, OY)
    x0, y0, x1, y1 = 0.38, 0.38, 1.62, 1.62
    left = overlay(seams(stone(BASALT, LIT, 1, 10, 6), 1), [(17, 0, 25, 14, arch_dark(rgb("#140a0a"))),
                                                           (6, 6, 11, 12, window(BASALT, LIT, lit=True, bars=False))])
    right = overlay(seams(stone(BASALT, SHADE, 2, 10, 6), 2), [(16, 6, 21, 12, window(BASALT, SHADE, lit=True, bars=False))])
    c.box(x0, y0, x1, y1, 0, 20, left, right, record=True)
    gable = seams(stone(BASALT, SHADE, 3, 10, 6), 3)
    gable_roof_x(c, x0, x1, y0, y1, 20, 40, shingles(SLATE, -1, 4, 5, 7), shingles(SLATE, -2, 5, 5, 7),
                 gable, SLATE[0], eave=0.14)
    p = c.P(1.25, 1.0, 40)
    c.vline(p, 18, BASALT[2], 4, BASALT[4])
    for k, col in ((18, EMBER[2]), (19, EMBER[3]), (20, EMBER[4])):
        for dx in range(-1, 2):
            c.put(p[0] + dx, p[1] - k, col)
    for dy, r in ((-26, 3), (-33, 4)):
        for yy in range(-r, r + 1):
            for xx in range(-r, r + 1):
                if xx * xx + yy * yy <= r * r and (xx + yy) % 2 == 0:
                    c.put(p[0] + xx + (dy == -33) * 2, p[1] + dy + yy, (80, 74, 70), 120)
    c.ground_shadow(x1, y0 + 0.1, y1)
    return c, dict(footprint=(0.2, 0.2, 1.8, 1.8), roof=("x", 20, 40), stone=BASALT)


def build_sanctum():
    W, H, OX, OY = 212, 150, 104, 52
    c = Iso(W, H, OX, OY)
    x0, y0, x1, y1 = 0.3, 0.55, 2.7, 2.45
    c.box(x0, y0, x1, y1, 0, 6, seams(stone(BASALT, LIT, 1, 14, 6)), seams(stone(BASALT, SHADE, 2, 14, 6)))

    def door_(s, t, w, h):
        k = int(t) - (int(h) - 6)
        if k >= 0 and (s < k + 1 or s >= w - k - 1):
            return None
        return tone(GLASS, 0) if t > 2 else EMBER[3]
    left = overlay(seams(stone(BASALT, LIT, 3, 12, 6), 3), [(30, 0, 44, 17, door_),
        (8, 7, 14, 14, window(BASALT, LIT, lit=True)), (58, 7, 64, 14, window(BASALT, LIT, lit=True))])
    right = overlay(seams(stone(BASALT, SHADE, 4, 12, 6), 4), [(18, 7, 24, 14, window(BASALT, SHADE, lit=True))])
    c.box(x0, y0, x1, y1, 6, 26, left, right, record=True)
    gable = seams(stone(BASALT, SHADE, 5, 12, 6), 5)
    gable_roof_x(c, x0, x1, y0, y1, 26, 48, shingles(SLATE, -1, 6, 5, 7), shingles(SLATE, -2, 7, 5, 7),
                 lambda s, t, la, lb: EMBER[1] if t < 3 else gable(s, t, la, lb), SLATE[0], eave=0.14)
    ash_banner(c, x1 - 0.06, (y0 + y1) / 2, 48, 20)
    # fire pit in front of the right corner
    p = c.P(2.85, 2.2, 0)
    for dy in range(-4, 5):
        for dx in range(-13, 14):
            d = (dx / 13) ** 2 + (dy / 4.5) ** 2
            if d <= 1:
                c.put(p[0] + dx, p[1] + dy, STONE[2] if d > 0.6 else EMBER[2 + (d < 0.3)])
    br, bp = brazier_sprite(big=True)
    c.paste(br, (p[0], p[1] + 2), bp)
    c.mark("fire", _sub((p[0], p[1] + 2), (0, bp[1] - br.height * 0.35)))
    glow(c, (p[0], p[1] - 18), 16, EMBER[4], 70)
    br, bp = brazier_sprite()
    c.paste(br, c.P(0.55, 2.6, 0), bp)
    c.mark("fire", _sub(c.P(0.55, 2.6, 0), (0, bp[1] - br.height * 0.35)))
    c.ground_shadow(x1, y0 + 0.1, y1)
    return c, dict(footprint=(0.15, 0.4, 2.85, 2.6), roof=("x", 26, 48), stone=BASALT)


BUILDINGS = [
    ("town_hall", build_town_hall, (212, 236, 104, 132)),
    ("town_hall_keep", lambda: build_town_hall(2), (212, 236, 104, 132)),
    ("town_hall_castle", lambda: build_town_hall(3), (212, 236, 104, 132)),
    ("watch_tower", build_tower, (84, 150, 42, 108)),
    ("warehouse", build_warehouse, (148, 132, 74, 60)),
    ("house", build_house, (148, 118, 74, 50)),
    ("academy", build_academy, (148, 150, 74, 82)),
    ("barracks", build_barracks, (212, 150, 104, 52)),
    ("altar", build_altar, (212, 170, 106, 72)),
    ("merchant_stall", build_shop, (148, 118, 74, 50)),
    ("ashen_temple", build_temple, (212, 196, 104, 92)),
    ("ashen_cell", build_cell, (148, 118, 74, 50)),
    ("fire_sanctum", build_sanctum, (212, 150, 104, 52)),
]


def build(name, fn, dims, stages=True):
    c, meta = fn()
    img = c.finish()
    save(img, OUT_BUILD / f"{name}.png")
    save_fx(name, lit_windows(img, GLASS_WARM[2:4]) + c.fx)
    if stages:
        sheet = construction_sheet(*dims, meta["footprint"], c.walls, meta.get("roof"),
                                   seed=len(name), stone_r=meta.get("stone"))
        save(sheet, OUT_BUILD / f"{name}_construction.png")
    return c.img


def main():
    for name, fn, dims in BUILDINGS:
        build(name, fn, dims)
        print("building", name)


if __name__ == "__main__":
    main()
