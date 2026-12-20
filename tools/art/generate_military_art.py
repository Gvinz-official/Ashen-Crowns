#!/usr/bin/env python3
"""Procedural PLACEHOLDER pixel art for Milestone 4: Esterval swordsman,
hostile bandit, enemy ring. Same sheet layout as the worker:
8 columns x 2 rows, frame 20x24, pivot (10, 22).
Columns: 0 idle, 1-4 walk, 5-7 attack (raise, swing, strike).
Row 0 faces the camera, row 1 faces away.

Run from tools/art:  python3 generate_military_art.py
"""
from PIL import Image

from generate_placeholder_art import new_sprite, pal, rgb
from generate_settlement_art import (
    BOOT, BURGUNDY, FH, FW, GOLD, OUT_UI, OUT_UNITS, SKIN, Frame,
)

STEEL = pal("#4e555a", "#7c858a", "#a9b1b4", "#d6dcdd")
MAIL = pal("#4a4f52", "#6a7174", "#8a9295")
LEATHER = pal("#3a2c20", "#57412e", "#6e543b")
SHIELD_WOOD = pal("#4a3220", "#6b4a2c")
BANDIT_HOOD = pal("#24211e", "#38332e", "#4a443d")
BANDIT_PANTS = pal("#2e2a26", "#3c3631")
MASK = rgb("#1e1a17")
CLUB = pal("#4a3020", "#6b4a2c", "#86603a")


def legs_and_boots(f, by, legs, pants):
    for i, x0 in enumerate((8, 11)):
        lift = legs[i]
        f.rect(x0, 18 + by, x0 + 1, 20 - lift, pants[1] if i == 0 else pants[0])
        f.rect(x0, 21 - lift, x0 + 1, 21 - lift, BOOT)


def draw_swordsman(back, legs=(0, 0), bob=0, arms="side", swing=0):
    f = Frame()
    by = bob
    legs_and_boots(f, by, legs, pal("#433a33", "#5a4f45"))
    # chainmail body with burgundy tabard and gold-buckled belt
    f.rect(7, 12 + by, 12, 17 + by, MAIL[1])
    for y in range(12 + by, 18 + by):
        for x in range(7, 13):
            if (x + y) % 2 == 0:
                f.dot(x, y, MAIL[2] if x < 10 else MAIL[0])
    f.rect(9, 12 + by, 10, 17 + by, BURGUNDY[1])
    f.rect(9, 12 + by, 9, 17 + by, BURGUNDY[2])
    f.rect(7, 15 + by, 12, 15 + by, LEATHER[0])
    if not back:
        f.dot(10, 15 + by, GOLD[1])
    # nasal helmet
    hy = 5 + by
    f.rect(7, hy, 12, hy + 2, STEEL[1])
    f.rect(8, hy - 1, 11, hy - 1, STEEL[2])
    f.rect(8, hy, 9, hy, STEEL[3])
    f.rect(7, hy + 3, 7, hy + 5, STEEL[0])
    f.rect(12, hy + 3, 12, hy + 5, STEEL[0])
    if back:
        f.rect(8, hy + 3, 11, hy + 5, STEEL[1])
        f.rect(8, hy + 6, 11, hy + 6, MAIL[0])
    else:
        f.rect(8, hy + 3, 11, hy + 5, SKIN[1])
        f.rect(8, hy + 6, 11, hy + 6, SKIN[0])
        f.rect(9, hy + 2, 10, hy + 4, STEEL[2])   # nasal guard
        f.dot(8, hy + 4, SKIN[0])
        f.dot(11, hy + 4, SKIN[0])
    # round shield on the left arm (burgundy field, gold boss)
    sy = 12 + by + (swing if arms == "side" else 0)
    for y in range(sy, sy + 6):
        for x in range(3, 8):
            dx, dy = (x + 0.5 - 5.5) / 2.6, (y + 0.5 - (sy + 3)) / 3.1
            if dx * dx + dy * dy <= 1:
                rim = dx * dx + dy * dy > 0.55
                f.dot(x, y, SHIELD_WOOD[0] if rim else (BURGUNDY[1] if x < 6 else BURGUNDY[0]))
    f.dot(5, sy + 3, GOLD[2])
    # sword arm
    if arms == "side":
        f.rect(13, 12 + by, 13, 14 + by - swing, MAIL[0])
        hy2 = 15 + by - swing
        f.dot(13, hy2, SKIN[0])
        f.rect(12, hy2 - 1, 14, hy2 - 1, GOLD[0])          # crossguard
        f.line(14, hy2 - 2, 15, hy2 - 8, STEEL[2])          # blade up
        f.dot(15, hy2 - 8, STEEL[3])
    elif arms == "raise":
        f.rect(13, 9 + by, 13, 12 + by, MAIL[0])
        f.rect(12, 7 + by, 13, 8 + by, SKIN[1])
        f.line(13, 6 + by, 16, 0 + by, STEEL[2])
        f.dot(16, 0 + by, STEEL[3])
        f.rect(12, 6 + by, 14, 6 + by, GOLD[0])
    elif arms == "mid":
        f.rect(13, 11 + by, 14, 11 + by, MAIL[0])
        f.rect(14, 10 + by, 15, 11 + by, SKIN[1])
        f.line(16, 10 + by, 19, 9 + by, STEEL[2])
        f.dot(19, 9 + by, STEEL[3])
        f.rect(15, 9 + by, 15, 11 + by, GOLD[0])
    elif arms == "strike":
        f.rect(13, 12 + by, 14, 14 + by, MAIL[0])
        f.rect(14, 15 + by, 15, 15 + by, SKIN[1])
        f.line(15, 16 + by, 19, 20 + by, STEEL[2])
        f.dot(19, 20 + by, STEEL[3])
        f.rect(14, 16 + by, 16, 16 + by, GOLD[0])
    return f


def draw_bandit(back, legs=(0, 0), bob=0, arms="side", swing=0):
    f = Frame()
    by = bob
    legs_and_boots(f, by, legs, BANDIT_PANTS)
    f.rect(7, 12 + by, 12, 17 + by, LEATHER[1])
    f.rect(7, 12 + by, 7, 17 + by, LEATHER[2])
    f.rect(12, 12 + by, 12, 17 + by, LEATHER[0])
    f.rect(6, 17 + by, 13, 17 + by, LEATHER[0])
    f.rect(7, 15 + by, 12, 15 + by, BANDIT_HOOD[0])
    hy = 5 + by
    f.rect(7, hy, 12, hy + 2, BANDIT_HOOD[1])
    f.rect(8, hy - 1, 11, hy - 1, BANDIT_HOOD[1])
    f.rect(8, hy - 1, 9, hy, BANDIT_HOOD[2])
    f.rect(7, hy + 3, 7, hy + 5, BANDIT_HOOD[0])
    f.rect(12, hy + 3, 12, hy + 5, BANDIT_HOOD[0])
    if back:
        f.rect(8, hy + 3, 11, hy + 6, BANDIT_HOOD[1])
    else:
        f.rect(8, hy + 3, 11, hy + 3, SKIN[1])
        f.dot(9, hy + 3, rgb("#c9302c"))   # eyes glint red-brown
        f.dot(11, hy + 3, rgb("#c9302c"))
        f.rect(8, hy + 4, 11, hy + 6, MASK)  # face cloth
    # off arm
    f.rect(6, 12 + by, 6, 14 + by + (swing if arms == "side" else 0), LEATHER[2])
    f.dot(6, 15 + by + (swing if arms == "side" else 0), SKIN[1])
    # club arm
    if arms == "side":
        f.rect(13, 12 + by, 13, 14 + by - swing, LEATHER[0])
        hy2 = 15 + by - swing
        f.dot(13, hy2, SKIN[0])
        f.line(14, hy2 - 1, 14, hy2 + 4, CLUB[1])
        f.rect(14, hy2 + 3, 15, hy2 + 5, CLUB[2])
        f.dot(15, hy2 + 5, CLUB[0])
    elif arms == "raise":
        f.rect(13, 9 + by, 13, 12 + by, LEATHER[0])
        f.rect(12, 7 + by, 13, 8 + by, SKIN[1])
        f.line(13, 6 + by, 15, 1 + by, CLUB[1])
        f.rect(15, 0 + by, 17, 2 + by, CLUB[2])
    elif arms == "mid":
        f.rect(13, 11 + by, 14, 11 + by, LEATHER[0])
        f.rect(14, 10 + by, 15, 11 + by, SKIN[1])
        f.line(15, 10 + by, 18, 9 + by, CLUB[1])
        f.rect(18, 8 + by, 19, 10 + by, CLUB[2])
    elif arms == "strike":
        f.rect(13, 12 + by, 14, 14 + by, LEATHER[0])
        f.rect(14, 15 + by, 15, 15 + by, SKIN[1])
        f.line(15, 16 + by, 17, 19 + by, CLUB[1])
        f.rect(17, 19 + by, 19, 20 + by, CLUB[2])
    return f


def build_sheet(draw, name):
    sheet = Image.new("RGBA", (FW * 8, FH * 2), (0, 0, 0, 0))
    for row, back in enumerate((False, True)):
        frames = [
            draw(back),
            draw(back, legs=(1, 0), bob=-1, swing=1),
            draw(back, legs=(0, 0), bob=0, swing=0),
            draw(back, legs=(0, 1), bob=-1, swing=-1),
            draw(back, legs=(0, 0), bob=0, swing=0),
            draw(back, arms="raise"),
            draw(back, arms="mid"),
            draw(back, arms="strike", bob=1),
        ]
        for col, fr in enumerate(frames):
            fr.render(sheet, col * FW, row * FH)
    sheet.save(OUT_UNITS / name)


def build_barracks():
    """3x3 barracks: stone footing, log walls, dark shingle roof with barge
    boards, Esterval banner, spear rack and a training dummy. Lower and
    longer than the Town Hall so the hall still dominates."""
    import random
    from generate_economy_art import PLANK_L, PLANK_R, plank_tex
    from generate_settlement_art import (
        BEAM_L, BEAM_R, GLASS, IsoCanvas, OUT_BUILD, ROOF_B, ROOF_F, STONE_L, STONE_R,
        door, gable_roof_x, overlay, shingle_tex, stone_tex, wall_shadow, window,
    )
    rng = random.Random(61)
    W, H, OX, OY = 212, 150, 104, 52
    c = IsoCanvas(W, H, OX, OY)
    x0, y0, x1, y1 = 0.3, 0.55, 2.7, 2.45
    c.box_faces(x0, y0, x1, y1, 0, 6, stone_tex(STONE_L, rng, 7, 3), stone_tex(STONE_R, rng, 7, 3))
    left = overlay(plank_tex(PLANK_L, 3), [
        (30, 0, 44, 16, door(rgb("#6b4a2c"), rgb("#4f3420"), BEAM_L, GOLD[1])),
        (8, 7, 15, 13, window(BEAM_L, GLASS)), (58, 7, 65, 13, window(BEAM_L, GLASS)),
        (0, 0, 2, 20, lambda s, t, w, h: BEAM_L), (73, 0, 76, 20, lambda s, t, w, h: BEAM_L),
    ])
    right = overlay(plank_tex(PLANK_R, 3), [(18, 7, 25, 13, window(BEAM_R, GLASS)),
                                             (0, 0, 2, 20, lambda s, t, w, h: BEAM_R)])
    c.box_faces(x0, y0, x1, y1, 6, 26, left, right)
    gable = lambda s, t, la, lb: BEAM_R if t < 2 or int(s) % 4 == 0 else PLANK_R[1]
    gable_roof_x(c, x0, x1, y0, y1, 26, 50, shingle_tex(ROOF_F), shingle_tex(ROOF_B), gable,
                 ROOF_F[0], eave=0.14)
    # banner pole on the ridge (gable end) with the Esterval banner
    top = c.P(x1 - 0.06, (y0 + y1) / 2, 50)
    tx, ty = int(top[0]), int(top[1])
    for y in range(ty - 20, ty + 1):
        c.px[tx, y] = BEAM_R + (255,)
    c.px[tx, ty - 21] = GOLD[2] + (255,)
    for y in range(ty - 19, ty - 9):
        for x in range(tx + 1, tx + 8):
            col = GOLD[1] if (y == ty - 19 or x == tx + 7) else (BURGUNDY[1] if x < tx + 4 else BURGUNDY[0])
            c.px[x, y] = col + (255,)
    for (dx, dy) in ((3, -16), (4, -16), (5, -16), (3, -15), (4, -15), (5, -15), (4, -14)):
        c.px[tx + dx, ty + dy] = GOLD[2] + (255,)
    # spear rack against the front-left wall
    for i in range(5):
        p = c.P(0.55 + i * 0.12, y1 + 0.12, 0)
        px_, py_ = int(p[0]), int(p[1])
        for k in range(18):
            c.px[px_, py_ - k] = (BEAM_L if k < 15 else STEEL[2]) + (255,)
        c.px[px_, py_ - 18] = STEEL[3] + (255,)
    rp = c.P(0.5, y1 + 0.12, 8)
    for x in range(int(rp[0]) - 1, int(rp[0]) + 22):
        c.px[x, int(rp[1]) + (x - int(rp[0])) // 2] = BEAM_R + (255,)
    # training dummy in front of the right corner
    d = c.P(2.85, 2.2, 0)
    dx_, dy_ = int(d[0]), int(d[1])
    for k in range(16):
        c.px[dx_, dy_ - k] = BEAM_L + (255,)
    for x in range(dx_ - 5, dx_ + 6):
        c.px[x, dy_ - 11] = BEAM_L + (255,)
    for yy in range(dy_ - 20, dy_ - 15):
        for xx in range(dx_ - 2, dx_ + 3):
            c.px[xx, yy] = (rgb("#c9a95a") if xx < dx_ + 1 else rgb("#a08038")) + (255,)
    for yy in range(dy_ - 10, dy_ - 4):
        for xx in range(dx_ - 3, dx_ + 4):
            c.px[xx, yy] = (rgb("#b89a52") if xx < dx_ else rgb("#94783c")) + (255,)
    wall_shadow(c, x1, y0 + 0.1, y1)
    c.img.save(OUT_BUILD / "barracks.png")
    return c.img.size, (OX, OY + 48)


def build_enemy_ring():
    img, px = new_sprite(24, 12)
    red, dark = rgb("#e0503c"), rgb("#8a2a20")
    for y in range(12):
        for x in range(24):
            d = ((x + 0.5 - 12) / 11) ** 2 + ((y + 0.5 - 6) / 5) ** 2
            if 0.72 <= d <= 1.0:
                px[x, y] = (red if y < 7 else dark) + (255,)
    img.save(OUT_UI / "enemy_ring.png")


if __name__ == "__main__":
    build_sheet(draw_swordsman, "swordsman_sheet.png")
    build_sheet(draw_bandit, "bandit_sheet.png")
    build_enemy_ring()
    print("barracks", build_barracks())
    print("done")
