#!/usr/bin/env python3
"""Procedural PLACEHOLDER pixel art for stage Э4: heroes of Esterval
(original designs), the Altar of Crowns and ability icons.

- Пепельный рыцарь (ash knight): plate armour, burgundy tabard, ash-grey
  cloak, crested great helm, greatsword with an ember-hot edge.
- Провидица Зари (dawn seer): cream robes with gold trim, blue sash, hood,
  staff crowned with a sun crystal.
- Алтарь королей: stepped stone dais, an obelisk with a hovering ash crown,
  braziers at the corners.

Hero sheets use the unit layout (8 columns x 2 rows: idle, walk 1-4,
attack 5-7; row 0 faces the camera, row 1 away). Frame 24x30, pivot (12, 28).
Ability icons 16x16 like the command icons (shown x2 on the card).

Run from tools/art:  python3 generate_hero_art.py
"""
import random

from PIL import Image

from generate_creep_art import POSES, Frame
from generate_economy_art import outline_icon
from generate_placeholder_art import new_sprite, pal, rgb
from generate_settlement_art import (
    GOLD, BURGUNDY, OUT_BUILD, OUT_UI, OUT_UNITS, SKIN, IsoCanvas, stone_tex, wall_shadow,
)

FW, FH = 24, 30
PLATE = pal("#3c4247", "#5d666c", "#868f94", "#b6bec1", "#e2e7e8")
CLOAK = pal("#2a2626", "#3b3636", "#4f4948")
EMBER = pal("#7a2a12", "#d0541e", "#ff9a3a", "#ffe0a0")
ROBE = pal("#8f8268", "#c2b592", "#e2d7b8", "#f6efdc")
SASH = pal("#203a6a", "#2f5596", "#4776c0")
STAFF = pal("#3e2a1a", "#5e4228", "#80603a")
SUN = pal("#c98a20", "#ffd25a", "#fff4c0")
BOOT = rgb("#2e2218")


class HeroFrame(Frame):
    def line(self, x0, y0, x1, y1, c):
        n = max(abs(x1 - x0), abs(y1 - y0))
        for i in range(n + 1):
            t = i / max(n, 1)
            self.px[(round(x0 + (x1 - x0) * t), round(y0 + (y1 - y0) * t))] = c


def hero_frame():
    return HeroFrame(FW, FH, (12, 28.4, 7, 1.8))


# --- Ash knight ------------------------------------------------------------------------

def draw_knight(back, phase, bob, atk):
    f = hero_frame()
    b = bob
    # cloak behind the body
    f.rect(7, 13 + b, 16, 25, CLOAK[1])
    f.rect(7, 13 + b, 7, 25, CLOAK[2])
    f.rect(16, 13 + b, 16, 25, CLOAK[0])
    # legs: plate greaves and boots
    for i, x0 in enumerate((9, 13)):
        lift = 1 if (phase == 1 and i == 0) or (phase == 2 and i == 1) else 0
        f.rect(x0, 21 + b, x0 + 1, 26 - lift, PLATE[2] if i == 0 else PLATE[1])
        f.rect(x0, 27 - lift, x0 + 1, 27 - lift, BOOT)
    # breastplate with tabard and gold belt
    f.rect(8, 13 + b, 15, 21 + b, PLATE[2])
    f.rect(8, 13 + b, 10, 21 + b, PLATE[3])
    f.rect(14, 13 + b, 15, 21 + b, PLATE[1])
    if back:
        f.rect(8, 13 + b, 15, 22 + b, CLOAK[1])
        f.rect(9, 13 + b, 9, 22 + b, CLOAK[2])
    else:
        f.rect(11, 14 + b, 12, 22 + b, BURGUNDY[1])
        f.rect(11, 14 + b, 11, 22 + b, BURGUNDY[2])
        f.dot(11, 16 + b, GOLD[2])          # ash-crown sigil
        f.dot(12, 16 + b, GOLD[1])
        f.rect(8, 19 + b, 15, 19 + b, GOLD[0])
        f.dot(11, 19 + b, GOLD[2])
    # pauldrons with gold rims
    for x0, tone in ((6, PLATE[3]), (15, PLATE[1])):
        f.rect(x0, 12 + b, x0 + 2, 14 + b, tone)
        f.rect(x0, 14 + b, x0 + 2, 14 + b, GOLD[1])
    # great helm with a burgundy crest
    hy = 5 + b
    f.rect(9, hy, 14, hy + 6, PLATE[2])
    f.rect(9, hy, 10, hy + 6, PLATE[3])
    f.rect(14, hy + 1, 14, hy + 6, PLATE[1])
    f.rect(10, hy - 1, 13, hy - 1, PLATE[3])
    f.rect(11, hy - 3, 12, hy - 2, BURGUNDY[2])
    f.dot(13, hy - 2, BURGUNDY[1])
    if not back:
        f.rect(10, hy + 3, 13, hy + 3, rgb("#141010"))   # visor slit
        f.dot(11, hy + 3, EMBER[1])
        f.rect(11, hy + 4, 12, hy + 6, PLATE[3])         # breathing ridge
    # greatsword (two hands), its edge glows like embers
    if atk == 0:
        sx = 17
        f.rect(sx - 1, 15 + b, sx, 16 + b, PLATE[1])     # gauntlets
        f.rect(sx - 2, 14 + b, sx + 1, 14 + b, GOLD[1])  # crossguard
        f.rect(sx - 1, 3 + b, sx, 13 + b, PLATE[3])
        f.rect(sx, 3 + b, sx, 13 + b, EMBER[2])
        f.dot(sx - 1, 2 + b, PLATE[4])
        f.rect(sx - 1, 17 + b, sx - 1, 18 + b, STAFF[1])  # grip
    elif atk == 1:   # raised over the shoulder
        f.rect(15, 9, 16, 11, PLATE[1])
        f.rect(14, 8, 17, 8, GOLD[1])
        f.line(16, 7, 21, 0, PLATE[3])
        f.line(17, 7, 22, 1, EMBER[2])
    elif atk == 2:   # mid swing
        f.rect(16, 12, 17, 13, PLATE[1])
        f.rect(18, 11, 18, 14, GOLD[1])
        f.line(19, 12, 23, 11, PLATE[3])
        f.line(19, 13, 23, 12, EMBER[2])
    else:            # strike down
        f.rect(16, 15, 17, 16, PLATE[1])
        f.rect(16, 17, 18, 17, GOLD[1])
        f.line(17, 18, 22, 25, PLATE[3])
        f.line(18, 18, 23, 25, EMBER[2])
        f.dot(23, 26, EMBER[3])
    return f


# --- Dawn seer -------------------------------------------------------------------------

def draw_seer(back, phase, bob, atk):
    f = hero_frame()
    b = bob
    # feet peeking under the robe
    for i, x0 in enumerate((10, 13)):
        lift = 1 if (phase == 1 and i == 0) or (phase == 2 and i == 1) else 0
        f.rect(x0, 27 - lift, x0 + 1, 27 - lift, BOOT)
    # robe widening to the hem
    for y in range(13 + b, 27):
        k = (y - 13 - b) // 4
        x0, x1 = 8 - k // 2, 15 + k // 2
        f.rect(x0, y, x1, y, ROBE[2])
        f.dot(x0, y, ROBE[3])
        f.dot(x1, y, ROBE[1])
    f.rect(7, 26, 16, 26, GOLD[1])                 # gold hem
    if not back:
        f.rect(11, 14 + b, 12, 25, ROBE[3])        # front panel
        f.rect(8, 18 + b, 15, 18 + b, SASH[1])     # blue sash
        f.dot(11, 18 + b, GOLD[2])
        f.rect(12, 19 + b, 12, 22 + b, SASH[0])
    else:
        f.rect(9, 13 + b, 14, 22 + b, ROBE[1])     # hood falls on the back
    # hood and face
    hy = 5 + b
    f.rect(9, hy, 14, hy + 7, ROBE[2])
    f.rect(9, hy, 10, hy + 7, ROBE[3])
    f.rect(14, hy + 1, 14, hy + 7, ROBE[1])
    f.rect(10, hy - 1, 13, hy - 1, ROBE[2])
    if not back:
        f.rect(10, hy + 3, 13, hy + 6, SKIN[1])
        f.rect(10, hy + 6, 13, hy + 6, SKIN[0])
        f.dot(11, hy + 4, rgb("#2a3f6e"))
        f.dot(13, hy + 4, rgb("#2a3f6e"))
        f.dot(11, hy + 2, GOLD[2])                 # circlet gem
        f.rect(10, hy + 2, 13, hy + 2, GOLD[1])
        f.dot(12, hy + 2, SUN[2])
    # staff with a sun crystal (left hand); raised and blazing when casting
    lift = (0, 4, 6, 2)[atk]
    sx = 5 + (0, 1, 2, 1)[atk]
    top = 3 + b - lift
    f.rect(sx, top + 3, sx, 27 - lift, STAFF[1])
    f.dot(sx, top + 3, STAFF[2])
    f.rect(6, 15 + b - lift, 7, 16 + b - lift, ROBE[3])   # sleeve and hand
    f.dot(sx + 1, 16 + b - lift, SKIN[1])
    f.rect(sx - 1, top, sx + 1, top + 2, SUN[1])
    f.dot(sx, top + 1, SUN[2])
    f.dot(sx - 1, top + 2, SUN[0])
    if atk >= 1:
        for dx, dy in ((-2, 1), (2, 1), (0, -2), (-2, -1), (2, -1)):
            f.dot(sx + dx, top + 1 + dy, SUN[2] if atk == 2 else SUN[1])
    # right arm
    f.rect(16, 14 + b, 16, 17 + b, ROBE[1])
    f.dot(16, 18 + b, SKIN[0])
    return f


def build_sheet(draw, name):
    sheet = Image.new("RGBA", (FW * 8, FH * 2), (0, 0, 0, 0))
    for row, back in enumerate((False, True)):
        for col, (phase, bob, atk) in enumerate(POSES):
            draw(back, phase, bob, atk).render(sheet, col * FW, row * FH)
    sheet.save(OUT_UNITS / name)


# --- Altar of Crowns ---------------------------------------------------------------------

def build_altar():
    """3x3: two stone steps, a dark obelisk with a hovering ash crown,
    four braziers. Returns (size, pivot)."""
    rng = random.Random(77)
    STONE_L = pal("#4f4b46", "#8c877c", "#7c776c", "#9a9588")
    STONE_R = pal("#3a3734", "#69655d", "#5e5a53", "#746f66")
    TOP = pal("#9e998c", "#b4afa1")
    OBS = pal("#1e1a1a", "#2e2828", "#403838", "#544a48")
    W, H, OX, OY = 212, 170, 106, 72
    c = IsoCanvas(W, H, OX, OY)
    top = lambda s, t, la, lb: TOP[(int(s / 6) + int(t / 6)) % 2]
    c.box_faces(0.2, 0.2, 2.8, 2.8, 0, 6, stone_tex(STONE_L, rng, 8, 3), stone_tex(STONE_R, rng, 8, 3), top)
    c.box_faces(0.7, 0.7, 2.3, 2.3, 6, 12, stone_tex(STONE_L, rng, 7, 3), stone_tex(STONE_R, rng, 7, 3), top)
    # burgundy runner down the front steps
    c.face(c.P(1.3, 2.8, 6), (c.P(1.7, 2.8, 6)[0] - c.P(1.3, 2.8, 6)[0], c.P(1.7, 2.8, 6)[1] - c.P(1.3, 2.8, 6)[1]),
           (c.P(1.3, 2.3, 12)[0] - c.P(1.3, 2.8, 6)[0], c.P(1.3, 2.3, 12)[1] - c.P(1.3, 2.8, 6)[1]),
           lambda s, t, la, lb: BURGUNDY[1] if 1 < s < la - 1 else GOLD[0])
    def brazier(bx, by):
        p = c.P(bx, by, 12)
        x, y = int(p[0]), int(p[1])
        for k in range(7):
            c.px[x, y - k] = OBS[2] + (255,)
        for dx in range(-3, 4):
            c.px[x + dx, y - 7] = OBS[3] + (255,)
            c.px[x + dx, y - 8] = OBS[1] + (255,)
        for dy, w, col in ((9, 2, EMBER[1]), (10, 2, EMBER[2]), (11, 1, EMBER[2]), (12, 1, EMBER[3]), (13, 0, EMBER[3])):
            for dx in range(-w, w + 1):
                c.px[x + dx, y - dy] = col + (255,)

    brazier(0.8, 0.8)   # behind the obelisk
    # obelisk: slim, tapering cap
    def obs_l(s, t, la, lb):
        return OBS[2] if int(t) % 10 else OBS[1]
    def obs_r(s, t, la, lb):
        return OBS[1] if int(t) % 10 else OBS[0]
    c.box_faces(1.33, 1.33, 1.67, 1.67, 12, 60, obs_l, obs_r, lambda s, t, la, lb: OBS[3])
    c.box_faces(1.4, 1.4, 1.6, 1.6, 60, 66, obs_l, obs_r, lambda s, t, la, lb: OBS[3])
    # ember runes on both faces
    for z in (22, 32, 42, 52):
        for (fx, fy, dxs) in ((1.5, 1.67, (-2, -1, 1, 2)), (1.67, 1.5, (-2, -1, 1, 2))):
            p = c.P(fx, fy, z)
            for dx in dxs:
                c.px[int(p[0]) + dx, int(p[1]) + (dx // 2 if fx > fy else -dx // 2)] = \
                    (EMBER[2] if abs(dx) == 1 else EMBER[1]) + (255,)
    # the hovering ash crown
    cx, cy = c.P(1.5, 1.5, 82)
    cx, cy = int(cx), int(cy)
    crown = [
        "...y.....y.....y...",
        "..yGy...yGy...yGy..",
        "..GgG...GgG...GgG..",
        "..GgGG.GGgGG.GGgG..",
        ".GGggGGGgggGGGggGG.",
        ".GgggggggegggggggG.",
        ".GoooGoooaoooGoooG.",
        ".GGGGGGGGGGGGGGGGG.",
        "..ooooooooooooooo..",
    ]
    cols = {"y": EMBER[3], "g": GOLD[2], "G": GOLD[1], "o": rgb("#3a2f2a"), "e": EMBER[3], "a": EMBER[2]}
    for y, row in enumerate(crown):
        for x, ch in enumerate(row):
            if ch in cols:
                c.px[cx - 9 + x, cy - 4 + y] = cols[ch] + (255,)
    for i in range(-5, 6):   # ember glow beneath the crown
        c.px[cx + i, cy + 7 + abs(i) // 3] = EMBER[1] + (150,)
    for (bx, by) in ((2.2, 0.8), (0.8, 2.2), (2.2, 2.2)):
        brazier(bx, by)
    wall_shadow(c, 2.8, 0.3, 2.8)
    c.img.save(OUT_BUILD / "altar.png")
    return c.img.size, (OX, OY + 48)


# --- Ability icons -----------------------------------------------------------------------

COLORS = {
    "s": "#d6dcdd", "S": "#a9b1b4", "d": "#6d7376",
    "g": "#e8cc78", "G": "#c9a44a", "o": "#8a6a2e",
    "c": "#8a3240", "C": "#4e1a20",
    "y": "#fff4c0", "Y": "#ffd25a", "a": "#ff9a3a", "A": "#d0541e",
    "e": "#9be070", "E": "#4f9a34",
    "b": "#6f9ae0", "B": "#2f5596",
    "w": "#a8804a", "W": "#6b4a2c", "k": "#3b3636",
}

ICONS = {
    "crushing_blow": """
................
..........y.....
.....a...yYy..a.
......a.yYaYy.a.
.........yYy....
....s.....y.....
...sSd..........
..sSd...........
.sSd............
.Sd.............
..oG............
...GoG..........
....GG..........
.....o..........
................
................
""",
    "banner_aura": """
................
....g...........
....W...........
....WccccccC....
....WcccgcccC...
....WccgGgccC...
....WcccgcccC...
....WccccccC....
....WcccccC.....
....WccccC......
....W...........
....W...........
....W...........
...gWg..........
..ss.ss.........
................
""",
    "battle_cry": """
................
................
..........a..a..
.........a..a...
...GGg..........
..GggGG.....a..a
.GgooggG...a..a.
.GgoooggGG......
..GgooogggGG....
...GGgoooggg....
.....GGGgggG..a.
........GGG..a..
..............a.
................
................
................
""",
    "last_stand": """
................
.....ggggg......
....gsssssg.....
...gsSSSSSsg....
...gsSaaASsg....
...gsSaYaSsg....
...gsaYyYasg....
...gsaYyYasg....
...gsSaYaSsg....
....gsSaSsg.....
....gsSSSsg.....
.....gsSsg......
......gsg.......
.......g........
................
................
""",
    "dawn_spark": """
................
................
............yy..
...........yYy..
..........yYa...
.........yYa....
........aYa.....
.......aYA......
......aAA.......
.....aA.........
....aA..........
...A............
..A.............
................
................
................
""",
    "healing_light": """
................
......y..y......
.......yy.......
......eEEe......
......eeEe......
...eeeeeEeeee...
..eeeeeeeEeeeE..
..EEEEeeeEEEEE..
...EEEeeEEEEE...
......eeEe......
......eeEe......
......EEEE......
.......yy.......
......y..y......
................
................
""",
    "dawn_aura": """
................
.......y........
...y...Y...y....
....Y.....Y.....
......YYY.......
.....YyyyY......
..y.YyyyyyY.y...
....YyyyyyY.....
BBBBBBBBBBBBBBBB
bbbbbbbbbbbbbbbb
BBBBBBBBBBBBBBBB
..bbbbbbbbbbbb..
....BBBBBBBB....
................
................
................
""",
    "starfall": """
................
.y........y.....
..Y........Y....
...Y...y....Y...
....yY..Y....yY.
....YyY..Y...Yy.
.....Y....yY....
..........YyY...
...y.......Y....
....Y...........
.....yY...y.....
.....YyY...Y....
......Y.....yY..
............YyY.
.............Y..
................
""",
}

LEARN_ICON = """
................
................
..WWWWW.WWWWW...
..WgggW.WgggW...
..WgWgWgWgWgW...
..WgggggggggW...
..WgWgWgWgWgW...
..WgggW.WgggW...
..WWWWWWWWWWW...
.........yy.....
.........yy.....
.......yyyyyy...
.......yyyyyy...
.........yy.....
.........yy.....
................
"""


def build_icon(art, path):
    img, px = new_sprite(16, 16)
    for y, row in enumerate(art.strip("\n").split("\n")[:16]):
        for x, ch in enumerate(row[:16]):
            if ch in COLORS:
                px[x, y] = rgb(COLORS[ch]) + (255,)
    outline_icon(img)
    img.save(path)


def main():
    build_sheet(draw_knight, "ash_knight_sheet.png")
    build_sheet(draw_seer, "dawn_seer_sheet.png")
    print("altar", build_altar())
    out = OUT_UI / "abilities"
    out.mkdir(parents=True, exist_ok=True)
    for name, art in ICONS.items():
        build_icon(art, out / f"{name}.png")
    build_icon(LEARN_ICON, OUT_UI / "commands" / "learn.png")
    print("hero art written")


if __name__ == "__main__":
    main()
