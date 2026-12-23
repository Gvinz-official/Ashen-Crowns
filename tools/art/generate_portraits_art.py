#!/usr/bin/env python3
"""Speaker portraits for the chronicle's scenes (story pass): 64x64 busts
drawn with the same rigs as the sprites, close up (body x2.4), over a dark
vignette with a coloured rim light per speaker.

assets/ui/portraits/<id>.png: chronicler, ash_knight, dawn_seer,
ashen_prophet, village_elder. Run:  python3 tools/art/generate_portraits_art.py
"""
import math

import numpy as np
from PIL import Image

from ac_kit import BAYER4, OUT_UI, P, add_outline, ramp, rgb, save
from ac_rig import Humanoid, idle_pose
import generate_heroes_art as gh

OUT = OUT_UI / "portraits"
S = 64
BUST = dict(fw=S, fh=S, pivot=(29, 104), s=2.5)


class Chronicler(Humanoid):
    """An old scribe: brown hood, white beard, a quill."""

    def __init__(self):
        super().__init__(**BUST)
        self.torso = "tunic"
        self.arm_m = "tunic"
        self.skin = "skin"

    def draw_headgear_back(self, j):
        h = j["head"]
        hood = self.m("leather")
        self.ell((h[0] - 0.3, h[1] - 0.3), 5.0, 5.1, hood)
        self.poly([(h[0] - 5.2, h[1] + 2), (h[0] + 5.0, h[1] + 2), (h[0] + 5.8, h[1] + 6.5),
                   (h[0] - 5.6, h[1] + 6.5)], hood, cyl=0.9)

    def draw_headgear(self, j):
        h = j["head"]
        beard = self.m("hair_grey")
        self.poly([(h[0] - 1.8, h[1] + 2.6), (h[0] + 4.0, h[1] + 2.4), (h[0] + 2.6, h[1] + 7.0), (h[0] + 0.6, h[1] + 7.6)],
                  beard, cyl=0.6)
        self.ln((h[0] - 0.6, h[1] - 0.8), (h[0] + 3.6, h[1] - 0.9), beard, width=0.7)
        self.ell((h[0] - 0.6, h[1] - 3.1), 4.8, 2.2, self.m("leather"))
        self.cap((h[0] - 4.4, h[1] - 1.5), (h[0] - 4.1, h[1] + 3.5), 1.2, 1.4, self.m("leather"))

    def draw_weapon(self, j):
        hand = j["hand_f"]
        self.ln(hand, (hand[0] + 3.5, hand[1] - 6), self.m(ramp("#c8c0b0", "#f8f4ec")), width=0.6)


class VillageElder(Humanoid):
    """The elder of Quiet Ford: grey hair, a straw-coloured tunic, a staff."""

    def __init__(self):
        super().__init__(**BUST)
        self.torso = "linen"
        self.arm_m = "linen"
        self.skin = "skin"

    def draw_headgear(self, j):
        h = j["head"]
        hair = self.m("hair_grey")
        self.ell((h[0] - 0.4, h[1] - 2.6), 4.4, 2.6, hair)
        self.cap((h[0] - 4.0, h[1] - 1.5), (h[0] - 3.8, h[1] + 2.0), 1.0, 1.1, hair)
        self.poly([(h[0] - 1.4, h[1] + 2.4), (h[0] + 4.0, h[1] + 2.2), (h[0] + 2.0, h[1] + 4.8)], hair)


SPEAKERS = {
    "chronicler": (Chronicler, ramp("#2a2014", "#5e4a2a", "#c9a44a")),
    "ash_knight": (lambda: _bust(gh.AshKnight), ramp("#2a1410", "#6e2a14", "#e0782a")),
    "dawn_seer": (lambda: _bust(gh.DawnSeer), ramp("#142030", "#2c4a70", "#f0d27a")),
    "ashen_prophet": (lambda: _bust(gh.AshenProphet), ramp("#1a0c08", "#4a160b", "#ff8a2a")),
    "village_elder": (VillageElder, ramp("#1e2410", "#4a5a24", "#d6c27a")),
}


def _bust(cls):
    h = cls()
    h.fw, h.fh, h.pivot, h.s = S, S, BUST["pivot"], BUST["s"]
    h.cape = None if cls is not gh.AshKnight else h.cape
    return h


def backdrop(colors):
    """Dark vignette, a soft rim light from the top-left, dithered."""
    ys, xs = np.mgrid[0:S, 0:S]
    by = BAYER4[ys % 4, xs % 4]
    d = np.hypot((xs - 22) / 40, (ys - 18) / 40)
    f = np.clip(1.15 - d, 0, 1) * 2 + (by - 0.5) * 0.6
    pal = np.array([rgb("#0c0907"), colors[0], colors[1]], np.uint8)
    idx = np.clip(np.floor(f), 0, 2).astype(int)
    arr = np.dstack([pal[idx], np.full((S, S), 255, np.uint8)])
    return Image.fromarray(arr, "RGBA")


def portrait(make, colors):
    h = make()
    h.draw_weapon = lambda j: None   # no staff or sword across the face
    body = h.render(idle_pose(0), False)
    img = backdrop(colors)
    img.alpha_composite(add_outline(body, darken=0.3))
    px = img.load()
    rim = colors[2]
    for y in range(S):                                          # gold frame line
        for x in range(S):
            if x in (0, S - 1) or y in (0, S - 1):
                px[x, y] = rgb("#0c0806") + (255,)
            elif x in (1, S - 2) or y in (1, S - 2):
                px[x, y] = (rgb("#d8b86a") if (x == 1 or y == 1) else rgb("#6e5326")) + (255,)
    return img


def main():
    for name, (make, colors) in SPEAKERS.items():
        save(portrait(make, colors), OUT / f"{name}.png")
    print("portraits:", ", ".join(SPEAKERS))


if __name__ == "__main__":
    main()
