#!/usr/bin/env python3
"""Procedural PLACEHOLDER pixel art for stage Э3: neutral creatures of
Asterion that guard the expansion gold mines (original designs).

- Пепельный волк (ash wolf): lean charcoal wolf, ember eyes and cracks.
- Клыкастый вепрь (tusked boar): bulky bristled boar with ivory tusks.
- Каменный страж (stone warden): mossy rock golem with a gold rune.

Same sheet layout as every unit: 8 columns x 2 rows; columns 0 idle,
1-4 walk, 5-7 attack; row 0 faces the camera, row 1 faces away. Frames:
wolf and boar 28x20 (pivot 14, 18), warden 28x32 (pivot 14, 30).

Run from tools/art:  python3 generate_creep_art.py
"""
from PIL import Image

from generate_placeholder_art import SHADOW, pal, rgb
from generate_settlement_art import OUT_UNITS

OUTLINE = rgb("#1a1210")

ASH = pal("#24201f", "#332e2d", "#454040", "#5c5654", "#77706c")
EMBER = pal("#7a2a12", "#c8541e", "#ff8a2a", "#ffd07a")
BOAR = pal("#2e1f15", "#45301f", "#5e432c", "#7a5a3c", "#957252")
BRISTLE = rgb("#22170f")
SNOUT = pal("#7a5048", "#a8766a")
TUSK = pal("#b8ae94", "#ece4cc")
ROCK = pal("#2c2824", "#46403a", "#5f584f", "#7a7266", "#968d7f")
MOSS = pal("#3a5426", "#557538")
RUNE = pal("#a87a20", "#ffd25a", "#fff2b8")


class Frame:
    """A frame of size fw x fh; shadow ellipse under the feet at (sx, sy)."""

    def __init__(self, fw, fh, shadow):
        self.fw, self.fh, self.shadow = fw, fh, shadow
        self.px = {}

    def rect(self, x0, y0, x1, y1, c):
        for y in range(y0, y1 + 1):
            for x in range(x0, x1 + 1):
                self.px[(x, y)] = c

    def dot(self, x, y, c):
        self.px[(x, y)] = c

    def ellipse(self, cx, cy, rx, ry, tones, light=(-0.5, -0.7)):
        """Filled ellipse shaded in bands by the light direction."""
        for y in range(int(cy - ry) - 1, int(cy + ry) + 2):
            for x in range(int(cx - rx) - 1, int(cx + rx) + 2):
                dx, dy = (x + 0.5 - cx) / rx, (y + 0.5 - cy) / ry
                if dx * dx + dy * dy <= 1:
                    lit = -(dx * light[0] + dy * light[1])
                    i = 1 + int((lit + 1) / 2 * (len(tones) - 1.01))
                    self.px[(x, y)] = tones[max(1, min(len(tones) - 1, i))]

    def render(self, img, ox, oy):
        px = img.load()
        sx, sy, srx, sry = self.shadow
        for y in range(self.fh):
            for x in range(self.fw):
                if ((x + 0.5 - sx) / srx) ** 2 + ((y + 0.5 - sy) / sry) ** 2 <= 1:
                    px[ox + x, oy + y] = SHADOW
        for (x, y) in self.px:
            for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                n = (x + dx, y + dy)
                if n not in self.px and 0 <= n[0] < self.fw and 0 <= n[1] < self.fh:
                    px[ox + n[0], oy + n[1]] = OUTLINE + (255,)
        for (x, y), c in self.px.items():
            if 0 <= x < self.fw and 0 <= y < self.fh:
                px[ox + x, oy + y] = c + (255,)


# Pose per column: (leg phase, body bob, attack stage 0..3)
POSES = [(0, 0, 0), (1, -1, 0), (0, 0, 0), (2, -1, 0), (0, 0, 0), (0, 0, 1), (0, 0, 2), (0, 1, 3)]


def legs4(f, xs, y_top, y_foot, phase, tones):
    """Four legs; phase 1/2 lifts alternate pairs."""
    for i, x in enumerate(xs):
        lift = 1 if (phase == 1 and i % 2 == 0) or (phase == 2 and i % 2 == 1) else 0
        tone = tones[1] if i in (1, 3) else tones[2]   # far legs darker
        f.rect(x, y_top, x, y_foot - lift, tone)
        f.dot(x, y_foot - lift, tones[0])


def draw_wolf(back, phase, bob, atk):
    f = Frame(24, 20, (12, 18.2, 8, 1.6))
    lunge = (0, 1, 3, 2)[atk]
    b = bob
    legs4(f, (7 + lunge, 9 + lunge, 14 + lunge, 16 + lunge), 13 + b, 18, phase if not atk else 0, ASH)
    f.ellipse(12 + lunge, 11 + b, 6.5, 3.2, ASH)                       # body
    f.rect(8 + lunge, 13 + b, 15 + lunge, 13 + b, ASH[3])                # lighter belly line
    for (x, y) in ((10, 9), (11, 9), (13, 10), (14, 9)):                 # ember cracks on the back
        f.dot(x + lunge, y + b, EMBER[1])
    f.dot(12 + lunge, 9 + b, EMBER[2])
    # tail (left), raised when attacking
    tail_y = 9 if atk else 10
    f.rect(3 + lunge, tail_y + b, 5 + lunge, tail_y + b, ASH[2])
    f.dot(2 + lunge, tail_y - 1 + b, ASH[3])
    # head (right); facing away: head turned up, no visible eye
    hx, hy = 18 + lunge, 8 + b - (1 if back else 0)
    f.ellipse(hx, hy, 2.6, 2.2, ASH)
    f.rect(hx + 2, hy, hx + 4, hy + 1, ASH[2])                            # snout
    f.dot(hx - 1, hy - 3, ASH[3])                                        # ears
    f.dot(hx + 1, hy - 3, ASH[2])
    if not back:
        f.dot(hx + 1, hy - 1, EMBER[2])                                  # ember eye
        f.dot(hx + 4, hy, ASH[0])
        if atk >= 2:                                                     # open jaw
            f.rect(hx + 2, hy + 2, hx + 4, hy + 2, EMBER[0])
            f.dot(hx + 4, hy + 3, ASH[3])
    return f


def draw_boar(back, phase, bob, atk):
    f = Frame(24, 20, (12, 18.2, 9, 1.8))
    thrust = (0, -1, 2, 3)[atk]
    b = bob
    legs4(f, (7 + thrust, 9 + thrust, 14 + thrust, 16 + thrust), 14 + b, 18, phase if not atk else 0, BOAR)
    f.ellipse(12 + thrust, 11 + b, 7.0, 4.0, BOAR)                      # bulky body
    for x in range(7, 17):                                             # bristle ridge
        f.dot(x + thrust, 7 + b + (1 if x in (7, 16) else 0), BRISTLE)
        if x % 2 == 0:
            f.dot(x + thrust, 6 + b + (1 if x in (8, 16) else 0), BRISTLE)
    f.dot(4 + thrust, 10 + b, BOAR[1])                                   # stub tail
    f.dot(4 + thrust, 9 + b, BOAR[2])
    hx, hy = 19 + thrust, 11 + b + (1 if atk >= 2 else 0)
    f.ellipse(hx, hy, 3.0, 2.6, BOAR)
    f.rect(hx + 2, hy, hx + 3, hy + 1, SNOUT[1])                           # snout disc
    f.dot(hx + 3, hy + 1, SNOUT[0])
    f.dot(hx - 1, hy - 3, BOAR[1])                                       # ear
    if not back:
        f.dot(hx, hy - 1, rgb("#120c08"))                                # small dark eye
        f.dot(hx + 2, hy + 2, TUSK[1])                                   # tusks curving up
        f.dot(hx + 3, hy + 1, TUSK[1]) if atk >= 2 else f.dot(hx + 2, hy + 1, TUSK[0])
        f.dot(hx + 1, hy + 2, TUSK[0])
    return f


def draw_warden(back, phase, bob, atk):
    f = Frame(28, 32, (14, 30.2, 9, 2.0))
    b = bob
    # legs: thick stone pillars
    for i, x0 in enumerate((9, 15)):
        lift = 1 if (phase == 1 and i == 0) or (phase == 2 and i == 1) else 0
        f.rect(x0, 23 + b, x0 + 3, 29 - lift, ROCK[2] if i == 0 else ROCK[1])
        f.rect(x0, 29 - lift, x0 + 3, 29 - lift, ROCK[0])
    # torso: big chamfered block, lit from the top-left
    f.rect(8, 12 + b, 19, 23 + b, ROCK[2])
    f.rect(8, 12 + b, 12, 23 + b, ROCK[3])
    f.rect(17, 13 + b, 19, 23 + b, ROCK[1])
    f.rect(9, 11 + b, 18, 11 + b, ROCK[4])
    for (x, y) in ((11, 16), (12, 17), (15, 20), (16, 19), (10, 21)):    # cracks
        f.dot(x, y + b, ROCK[0])
    for (x, y) in ((9, 12), (10, 12), (11, 13), (17, 22), (18, 22)):     # moss
        f.dot(x, y + b, MOSS[1] if x < 12 else MOSS[0])
    if not back:
        # glowing rune on the chest
        for (x, y) in ((13, 15), (14, 15), (13, 16), (14, 17), (13, 18), (14, 18)):
            f.dot(x, y + b, RUNE[1])
        f.dot(14, 16, RUNE[2])
    # head: small block sunk into the shoulders
    f.rect(11, 6 + b, 16, 11 + b, ROCK[2])
    f.rect(11, 6 + b, 13, 11 + b, ROCK[3])
    f.rect(12, 5 + b, 15, 5 + b, ROCK[4])
    if not back:
        f.dot(12, 8 + b, RUNE[1])
        f.dot(15, 8 + b, RUNE[1])
    # arms: raised for the slam, otherwise hanging with boulder fists
    lift = (0, 6, 9, -1)[atk]
    for side, x0, tone in ((0, 4, ROCK[3]), (1, 20, ROCK[1])):
        top = 12 + b
        f.rect(x0, top - lift // 2, x0 + 3, top + 7 - lift, tone)
        fist_y = top + 8 - lift
        f.rect(x0 - 1, fist_y, x0 + 4, fist_y + 3, ROCK[2] if side == 0 else ROCK[1])
        f.dot(x0, fist_y, ROCK[4])
        if atk == 3:                                                     # dust on impact
            for dx in (-3, -2, 6, 7):
                f.dot(x0 + dx, 29, ROCK[3])
    return f


def build(draw, size, name, shift=0):
    """`shift` moves the drawing right inside a wider frame (room to lunge)."""
    fw, fh = size
    sheet = Image.new("RGBA", (fw * 8, fh * 2), (0, 0, 0, 0))
    for row, back in enumerate((False, True)):
        for col, (phase, bob, atk) in enumerate(POSES):
            fr = draw(back, phase, bob, atk)
            fr.fw = fw - shift
            fr.render(sheet, col * fw + shift, row * fh)
    sheet.save(OUT_UNITS / name)


def main():
    build(draw_wolf, (28, 20), "ash_wolf_sheet.png", shift=2)
    build(draw_boar, (28, 20), "tusked_boar_sheet.png", shift=2)
    build(draw_warden, (28, 32), "stone_warden_sheet.png")
    print("creep sheets written to", OUT_UNITS)


if __name__ == "__main__":
    main()
