#!/usr/bin/env python3
"""Procedural PLACEHOLDER pixel art for the Ashen Order (second rival
faction, Ashen Lands). Original designs:

- Послушник (acolyte): ash-grey robe, ember sash, hammer (worker sheet).
- Огненный жрец (fire priest): crimson hooded robe, staff with an ember orb.
- Пепельный пророк (ashen prophet, hero): charcoal mantle, bone mask,
  burning censer staff.
- Храм пепла (temple, 3x3), Келья (cell, 2x2), Святилище огня (sanctum, 3x3):
  basalt walls with glowing seams, slate roofs, braziers and red banners.
- Ability icons of the prophet.

Unit sheets: 8 columns x 2 rows (idle, walk 1-4, work/attack 5-7; row 0
faces the camera). Acolyte / priest frame 20x24 pivot (10, 22); prophet
24x30 pivot (12, 28).

Run from tools/art:  python3 generate_ashen_art.py
"""
import random

from PIL import Image

from generate_creep_art import POSES
from generate_economy_art import outline_icon
from generate_hero_art import FH as HFH, FW as HFW, hero_frame
from generate_placeholder_art import new_sprite, pal, rgb
from generate_settlement_art import (
    FH, FW, OUT_BUILD, OUT_UI, OUT_UNITS, SKIN, Frame, IsoCanvas, gable_roof_x, overlay, stone_tex,
    wall_shadow, window,
)

ASHROBE = pal("#3a3634", "#55504c", "#6f6964", "#8a837c")
CRIMSON = pal("#3e1014", "#5e1a1f", "#7e2629", "#9c3a34")
EMBER = pal("#7a2a12", "#d0541e", "#ff9a3a", "#ffe0a0")
BONE = pal("#a89c84", "#d8ccb0", "#f0e6cc")
CHAR = pal("#1c1818", "#2a2424", "#3a3232", "#4c4242")
WOOD = pal("#3e2a1a", "#5e4228", "#80603a")
IRON = pal("#3c3c40", "#62646a", "#90949a")
BOOT = rgb("#2a1e16")
BASALT_L = pal("#2a2626", "#4a4442", "#3e3836", "#5a5250")
BASALT_R = pal("#1e1a1a", "#383230", "#2e2a28", "#443e3c")
SLATE_F = pal("#2a1c1c", "#3c2626", "#523232", "#6a4040")
SLATE_B = pal("#201616", "#301e1e", "#402828", "#523434")


# --- Units ---------------------------------------------------------------------------------

def _legs(f, by, legs, cloth):
    for i, x0 in enumerate((8, 11)):
        lift = legs[i]
        f.rect(x0, 18 + by, x0 + 1, 20 - lift, cloth[1] if i == 0 else cloth[0])
        f.rect(x0, 21 - lift, x0 + 1, 21 - lift, BOOT)


def draw_acolyte(back, legs=(0, 0), bob=0, arms="side", swing=0):
    f = Frame()
    by = bob
    _legs(f, by, legs, ASHROBE)
    f.rect(7, 12 + by, 12, 18 + by, ASHROBE[2])          # robe
    f.rect(7, 12 + by, 7, 18 + by, ASHROBE[3])
    f.rect(12, 12 + by, 12, 18 + by, ASHROBE[1])
    f.rect(7, 15 + by, 12, 15 + by, EMBER[1])            # ember sash
    if not back:
        f.dot(10, 15 + by, EMBER[3])
    hy = 5 + by                                          # shaved head, hood down
    f.rect(8, hy, 11, hy + 5, SKIN[1])
    f.rect(8, hy, 11, hy, SKIN[0])
    f.rect(7, hy + 5, 12, hy + 6, ASHROBE[1])            # rolled hood
    if back:
        f.rect(8, hy + 1, 11, hy + 4, SKIN[0])
    else:
        f.dot(9, hy + 3, rgb("#2a1a14"))
        f.dot(11, hy + 3, rgb("#2a1a14"))
        f.dot(10, hy + 1, EMBER[2])                      # ash mark on the brow
    # hammer arm (work = chop frames)
    if arms == "side":
        f.rect(6, 12 + by, 6, 14 + by + swing, ASHROBE[3])
        f.rect(13, 12 + by, 13, 14 + by - swing, ASHROBE[1])
        hy2 = 15 + by - swing
        f.dot(13, hy2, SKIN[0])
        f.line(14, hy2 - 1, 14, hy2 + 4, WOOD[1])
        f.rect(13, hy2 + 4, 16, hy2 + 5, IRON[1])
    elif arms == "raise":
        f.rect(13, 9 + by, 13, 12 + by, ASHROBE[1])
        f.rect(12, 7 + by, 13, 8 + by, SKIN[1])
        f.line(13, 6 + by, 15, 1 + by, WOOD[1])
        f.rect(14, 0 + by, 17, 1 + by, IRON[2])
    elif arms == "mid":
        f.rect(13, 11 + by, 14, 11 + by, ASHROBE[1])
        f.rect(14, 10 + by, 15, 11 + by, SKIN[1])
        f.line(15, 10 + by, 18, 9 + by, WOOD[1])
        f.rect(18, 7 + by, 19, 10 + by, IRON[2])
    else:
        f.rect(13, 12 + by, 14, 14 + by, ASHROBE[1])
        f.rect(14, 15 + by, 15, 15 + by, SKIN[1])
        f.line(15, 16 + by, 17, 19 + by, WOOD[1])
        f.rect(16, 19 + by, 19, 20 + by, IRON[2])
    return f


def draw_priest(back, legs=(0, 0), bob=0, arms="side", swing=0):
    f = Frame()
    by = bob
    _legs(f, by, legs, CRIMSON)
    for y in range(12 + by, 21):                         # robe flaring down
        k = (y - 12 - by) // 4
        f.rect(7 - k // 2, y, 12 + k // 2, y, CRIMSON[2])
        f.dot(7 - k // 2, y, CRIMSON[3])
        f.dot(12 + k // 2, y, CRIMSON[1])
    f.rect(6, 20, 13, 20, EMBER[0])                      # smouldering hem
    if not back:
        f.rect(9, 13 + by, 10, 19, CRIMSON[1])
        f.dot(9, 14 + by, EMBER[2])
    hy = 5 + by                                          # deep hood
    f.rect(7, hy, 12, hy + 6, CRIMSON[2])
    f.rect(7, hy, 8, hy + 6, CRIMSON[3])
    f.rect(8, hy - 1, 11, hy - 1, CRIMSON[2])
    if not back:
        f.rect(8, hy + 2, 11, hy + 5, rgb("#140a0a"))    # shadowed face
        f.dot(9, hy + 3, EMBER[2])
        f.dot(11, hy + 3, EMBER[2])
    # staff with an ember orb (left hand); raised and blazing to attack
    lift = {"side": 0, "raise": 5, "mid": 7, "strike": 3}[arms]
    sx = 4 + (1 if arms in ("mid", "strike") else 0)
    top = 3 + by - lift
    f.rect(sx, top + 2, sx, 21 - lift // 2, WOOD[1])
    f.rect(sx - 1, top, sx + 1, top + 1, EMBER[1])
    f.dot(sx, top, EMBER[3] if arms != "side" else EMBER[2])
    f.rect(5, 13 + by - lift // 2, 6, 14 + by - lift // 2, CRIMSON[3])
    if arms in ("mid", "strike"):
        for dx, dy in ((-2, 0), (2, 0), (0, -2), (2, -2), (-2, -2)):
            f.dot(sx + dx, top + dy, EMBER[3] if arms == "mid" else EMBER[2])
    f.rect(13, 13 + by, 13, 16 + by, CRIMSON[1])         # right arm
    return f


def build_unit_sheet(draw, name):
    sheet = Image.new("RGBA", (FW * 8, FH * 2), (0, 0, 0, 0))
    for row, back in enumerate((False, True)):
        frames = [
            draw(back), draw(back, legs=(1, 0), bob=-1, swing=1), draw(back),
            draw(back, legs=(0, 1), bob=-1, swing=-1), draw(back),
            draw(back, arms="raise"), draw(back, arms="mid"), draw(back, arms="strike", bob=1),
        ]
        for col, fr in enumerate(frames):
            fr.render(sheet, col * FW, row * FH)
    sheet.save(OUT_UNITS / name)


def draw_prophet(back, phase, bob, atk):
    f = hero_frame()
    b = bob
    for i, x0 in enumerate((10, 13)):
        lift = 1 if (phase == 1 and i == 0) or (phase == 2 and i == 1) else 0
        f.rect(x0, 27 - lift, x0 + 1, 27 - lift, BOOT)
    for y in range(12 + b, 27):                          # charcoal mantle
        k = (y - 12 - b) // 4
        f.rect(7 - k // 2, y, 16 + k // 2, y, CHAR[2])
        f.dot(7 - k // 2, y, CHAR[3])
        f.dot(16 + k // 2, y, CHAR[1])
    f.rect(6, 26, 17, 26, EMBER[0])
    if not back:
        f.rect(11, 13 + b, 12, 25, CRIMSON[2])           # crimson stole
        f.dot(11, 16 + b, EMBER[2])
        f.dot(12, 20 + b, EMBER[2])
    for x0 in (6, 15):                                   # bone pauldrons
        f.rect(x0, 12 + b, x0 + 2, 13 + b, BONE[1])
        f.dot(x0 + 1, 11 + b, BONE[2])
    hy = 4 + b                                           # hood and bone mask
    f.rect(9, hy, 14, hy + 7, CHAR[2])
    f.rect(9, hy, 10, hy + 7, CHAR[3])
    f.rect(10, hy - 1, 13, hy - 1, CHAR[2])
    f.dot(11, hy - 2, BONE[2])                           # little horns
    f.dot(13, hy - 2, BONE[2])
    if not back:
        f.rect(10, hy + 2, 13, hy + 6, BONE[1])
        f.rect(10, hy + 2, 10, hy + 6, BONE[2])
        f.dot(11, hy + 3, EMBER[2])
        f.dot(13, hy + 3, EMBER[2])
        f.rect(11, hy + 5, 12, hy + 5, CHAR[0])
    # censer staff, the brazier burns brighter in the attack
    lift = (0, 4, 6, 2)[atk]
    sx = 19 - (0, 1, 2, 1)[atk]
    top = 2 + b - lift
    f.rect(sx, top + 4, sx, 27 - lift, WOOD[1])
    f.rect(sx - 2, top + 2, sx + 2, top + 3, IRON[1])
    f.rect(sx - 1, top, sx + 1, top + 1, EMBER[2])
    f.dot(sx, top - 1, EMBER[3])
    if atk >= 1:
        for dx, dy in ((-2, -1), (2, -1), (0, -3), (-3, 1), (3, 1)):
            f.dot(sx + dx, top + dy, EMBER[3] if atk == 2 else EMBER[1])
    f.rect(17, 14 + b - lift // 2, 17, 17 + b - lift // 2, CHAR[1])
    f.dot(18, 17 + b - lift // 2, SKIN[0])
    return f


def build_hero_sheet(draw, name):
    sheet = Image.new("RGBA", (HFW * 8, HFH * 2), (0, 0, 0, 0))
    for row, back in enumerate((False, True)):
        for col, (phase, bob, atk) in enumerate(POSES):
            draw(back, phase, bob, atk).render(sheet, col * HFW, row * HFH)
    sheet.save(OUT_UNITS / name)


# --- Buildings -------------------------------------------------------------------------------

def seam(tex, rng, chance=0.05):
    """Basalt with glowing ember seams."""
    def f(s, t, la, lb):
        c = tex(s, t, la, lb)
        if (int(s) * 7 + int(t) * 13) % 97 == 0 or (int(t) % 9 == 0 and int(s) % 11 < 2):
            return EMBER[1]
        return c
    return f


def brazier(c, x, y, z):
    p = c.P(x, y, z)
    px, py = int(p[0]), int(p[1])
    for k in range(6):
        c.px[px, py - k] = CHAR[2] + (255,)
    for dx in range(-3, 4):
        c.px[px + dx, py - 6] = IRON[1] + (255,)
    for dy, w, col in ((7, 2, EMBER[1]), (8, 2, EMBER[2]), (9, 1, EMBER[2]), (10, 1, EMBER[3]), (11, 0, EMBER[3])):
        for dx in range(-w, w + 1):
            c.px[px + dx, py - dy] = col + (255,)


def banner(c, x, y, z, height=22):
    p = c.P(x, y, z)
    tx, ty = int(p[0]), int(p[1])
    for k in range(height):
        c.px[tx, ty - k] = CHAR[1] + (255,)
    for yy in range(ty - height + 2, ty - height + 12):
        for xx in range(tx + 1, tx + 7):
            col = EMBER[1] if (xx == tx + 6 or yy == ty - height + 2) else (CRIMSON[2] if xx < tx + 4 else CRIMSON[1])
            c.px[xx, yy] = col + (255,)
    c.px[tx + 3, ty - height + 6] = EMBER[3] + (255,)


def build_temple():
    """3x3 temple: basalt base, tall hall with a slate gable roof, an ember
    spire on the ridge, braziers at the door. Same size class as the Town Hall."""
    rng = random.Random(91)
    W, H, OX, OY = 212, 196, 104, 92
    c = IsoCanvas(W, H, OX, OY)
    x0, y0, x1, y1 = 0.3, 0.3, 2.7, 2.7
    flags = lambda s, t, la, lb: BASALT_L[3] if (int(s / 7) + int(t / 7)) % 2 else BASALT_L[1]
    c.box_faces(x0, y0, x1, y1, 0, 8, seam(stone_tex(BASALT_L, rng, 8, 4), rng), seam(stone_tex(BASALT_R, rng, 8, 4), rng), flags)
    door = lambda s, t, w, h: rgb("#120808") if t > 1 else EMBER[1]
    left = overlay(seam(stone_tex(BASALT_L, rng, 7, 4), rng), [
        (32, 0, 46, 22, door), (10, 10, 16, 18, window(BASALT_L[0], EMBER[2])), (60, 10, 66, 18, window(BASALT_L[0], EMBER[2]))])
    right = overlay(seam(stone_tex(BASALT_R, rng, 7, 4), rng), [(22, 10, 28, 18, window(BASALT_R[0], EMBER[1]))])
    c.box_faces(x0 + 0.1, y0 + 0.1, x1 - 0.1, y1 - 0.1, 8, 40, left, right)
    gable = lambda s, t, la, lb: BASALT_R[1] if int(s) % 6 else EMBER[0]
    from generate_settlement_art import shingle_tex
    gable_roof_x(c, x0, x1, y0 + 0.1, y1 - 0.1, 40, 72, shingle_tex(SLATE_F), shingle_tex(SLATE_B), gable, SLATE_F[0], eave=0.16)
    # ember spire on the ridge
    top = c.P((x0 + x1) / 2, (y0 + y1) / 2, 72)
    sx, sy = int(top[0]), int(top[1])
    for k in range(26):
        w = max(0, 3 - k // 8)
        for dx in range(-w, w + 1):
            c.px[sx + dx, sy - k] = (CHAR[2] if dx < 0 else CHAR[1]) + (255,)
    for k in range(4):
        c.px[sx, sy - 26 - k] = EMBER[2 if k < 3 else 3] + (255,)
    brazier(c, 1.2, 2.85, 0)
    brazier(c, 2.0, 2.85, 0)
    banner(c, 0.35, 2.75, 8)
    wall_shadow(c, x1, y0 + 0.1, y1)
    c.img.save(OUT_BUILD / "ashen_temple.png")
    return c.img.size, (OX, OY + 48)


def build_cell():
    """2x2 cell: low basalt hut with a slate roof and a smoking vent."""
    rng = random.Random(92)
    W, H, OX, OY = 148, 118, 74, 50
    c = IsoCanvas(W, H, OX, OY)
    x0, y0, x1, y1 = 0.38, 0.38, 1.62, 1.62
    door = lambda s, t, w, h: rgb("#140a0a")
    left = overlay(seam(stone_tex(BASALT_L, rng, 5, 3), rng), [(17, 0, 25, 13, door), (6, 6, 11, 11, window(BASALT_L[0], EMBER[2]))])
    right = overlay(seam(stone_tex(BASALT_R, rng, 5, 3), rng), [(16, 6, 21, 11, window(BASALT_R[0], EMBER[1]))])
    c.box_faces(x0, y0, x1, y1, 0, 20, left, right)
    from generate_settlement_art import shingle_tex
    gable = lambda s, t, la, lb: BASALT_R[1]
    gable_roof_x(c, x0, x1, y0, y1, 20, 40, shingle_tex(SLATE_F), shingle_tex(SLATE_B), gable, SLATE_F[0], eave=0.14)
    p = c.P(1.25, 1.0, 40)
    for k in range(10):
        c.px[int(p[0]), int(p[1]) - k] = CHAR[2] + (255,)
    for k, col in ((10, EMBER[1]), (11, EMBER[2]), (12, CHAR[3]), (14, CHAR[3])):
        c.px[int(p[0]), int(p[1]) - k] = col + (255,)
    wall_shadow(c, x1, y0 + 0.1, y1)
    c.img.save(OUT_BUILD / "ashen_cell.png")
    return c.img.size, (OX, OY + 32)


def build_sanctum():
    """3x3 fire sanctum (barracks): long basalt hall, an open fire pit and a
    pillar of ember stones; trains fire priests."""
    rng = random.Random(93)
    W, H, OX, OY = 212, 150, 104, 52
    c = IsoCanvas(W, H, OX, OY)
    x0, y0, x1, y1 = 0.3, 0.55, 2.7, 2.45
    c.box_faces(x0, y0, x1, y1, 0, 6, seam(stone_tex(BASALT_L, rng, 7, 3), rng), seam(stone_tex(BASALT_R, rng, 7, 3), rng))
    door = lambda s, t, w, h: rgb("#140a0a") if t > 1 else EMBER[1]
    left = overlay(seam(stone_tex(BASALT_L, rng, 6, 3), rng), [(30, 0, 44, 16, door),
        (8, 7, 14, 13, window(BASALT_L[0], EMBER[2])), (58, 7, 64, 13, window(BASALT_L[0], EMBER[2]))])
    right = overlay(seam(stone_tex(BASALT_R, rng, 6, 3), rng), [(18, 7, 24, 13, window(BASALT_R[0], EMBER[1]))])
    c.box_faces(x0, y0, x1, y1, 6, 26, left, right)
    from generate_settlement_art import shingle_tex
    gable = lambda s, t, la, lb: BASALT_R[1] if int(s) % 5 else EMBER[0]
    gable_roof_x(c, x0, x1, y0, y1, 26, 48, shingle_tex(SLATE_F), shingle_tex(SLATE_B), gable, SLATE_F[0], eave=0.14)
    banner(c, x1 - 0.06, (y0 + y1) / 2, 48, 20)
    # fire pit in front of the right corner
    p = c.P(2.85, 2.2, 0)
    px, py = int(p[0]), int(p[1])
    for dx in range(-6, 7):
        c.px[px + dx, py] = CHAR[2] + (255,)
        c.px[px + dx, py - 1] = IRON[0] + (255,)
    for dy, w, col in ((2, 4, EMBER[1]), (3, 4, EMBER[2]), (4, 3, EMBER[2]), (5, 2, EMBER[3]), (6, 1, EMBER[3]), (7, 0, EMBER[2])):
        for dx in range(-w, w + 1):
            c.px[px + dx, py - dy] = col + (255,)
    brazier(c, 0.55, 2.6, 0)
    wall_shadow(c, x1, y0 + 0.1, y1)
    c.img.save(OUT_BUILD / "fire_sanctum.png")
    return c.img.size, (OX, OY + 48)


# --- Icons --------------------------------------------------------------------------------------

COLORS = {
    "y": "#fff4c0", "Y": "#ffd25a", "a": "#ff9a3a", "A": "#d0541e", "r": "#7a2a12",
    "c": "#9c3a34", "C": "#5e1a1f", "k": "#3a3232", "K": "#1c1818", "b": "#d8ccb0",
}
ICONS = {
    "ash_flame": """
................
.......y........
......yYy.......
.....yYaYy......
.....YaAaY......
....YaAAAaY.....
....aAArAAa.....
...aAArrrAAa....
...AArrkrrAA....
...ArrkkkrrA....
....rkkKkkr.....
.....kKKKk......
......KKK.......
................
................
................
""",
    "ember_ward": """
................
......kkkk......
....kkcccckk....
...kcCCCCCCck...
...kcCaaaaCck...
...kcCaYYaCck...
...kcCaYYaCck...
...kcCaaaaCck...
....kcCCCCck....
.....kcCCck.....
......kcck......
.......kk.......
................
..a..........a..
...a........a...
................
""",
    "fire_chant": """
................
...a......a.....
..aY.....aY.....
..aYa....aYa....
...a.bbbb.a.....
....bbbbbb......
...bbkbbkbb.....
...bbbbbbbb.....
....bbkkbb......
.....bbbb.......
..a...bb...a....
.aYa......aYa...
..a........a....
................
................
................
""",
    "fire_rain": """
................
.a........a.....
..a........a....
...A...a....A...
....yA..a....yA.
....YyA..A...Yy.
.....Y....yA....
..........YyA...
...a.......Y....
....A...........
.....yA...a.....
.....YyA...A....
......Y.....yA..
............YyA.
.............Y..
................
""",
}


def build_icon(art, path):
    img, px = new_sprite(16, 16)
    for y, row in enumerate(art.strip("\n").split("\n")[:16]):
        for x, ch in enumerate(row[:16]):
            if ch in COLORS:
                px[x, y] = rgb(COLORS[ch]) + (255,)
    outline_icon(img)
    img.save(path)


def main():
    build_unit_sheet(draw_acolyte, "acolyte_sheet.png")
    build_unit_sheet(draw_priest, "fire_priest_sheet.png")
    build_hero_sheet(draw_prophet, "ashen_prophet_sheet.png")
    print("temple", build_temple())
    print("cell", build_cell())
    print("sanctum", build_sanctum())
    for name, art in ICONS.items():
        build_icon(art, OUT_UI / "abilities" / f"{name}.png")
    print("ashen order art written")


if __name__ == "__main__":
    main()
