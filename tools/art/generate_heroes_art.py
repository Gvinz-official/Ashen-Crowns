#!/usr/bin/env python3
"""Heroes (2x art rework): 16x2 frames of 64x64, pivot (32, 58), body x1.3.

- Пепельный рыцарь (ash knight): plate armour, burgundy tabard, ash-grey
  cloak, crested great helm, greatsword with an ember-hot edge.
- Провидица Зари (dawn seer): cream robes with gold trim, blue sash, hood,
  staff crowned with a sun crystal (casts).
- Пепельный пророк (ashen prophet): charcoal mantle, crimson stole, bone
  pauldrons, horned bone mask, censer staff (casts).
Run:  python3 tools/art/generate_heroes_art.py
"""
from ac_kit import OUT_UNITS, P, ramp, save
from ac_rig import Humanoid, add, ang, staff, sword, trail

HERO = dict(fw=64, fh=64, pivot=(32, 58), s=1.3)
EMBER_EDGE = ramp("#7a2a12", "#c8541e", "#ff8a2a", "#ffc060", "#ffe8b0")
CHARCOAL = ramp("#121010", "#1e1b1a", "#2c2826", "#3c3634", "#4e4744")
BONE = ramp("#6a6050", "#9a8e76", "#c8bea2", "#e8e0c8")


class AshKnight(Humanoid):
    def __init__(self):
        super().__init__(attack="swing", **HERO)
        self.torso = "steel"
        self.arm_m = "steel"
        self.legs_m = "steel"
        self.boots = "dark_steel"
        self.glove = "dark_steel"
        self.cape = "wool_grey"
        self.cape_len = 17.0
        self.shadow_r = (8.0, 2.6)

    def draw_torso(self, j):
        super().draw_torso(j)
        sh, hip = j["sh"], j["hip"]
        tab = self.m("burgundy")
        sw = self.pose.legs[1][0] * 0.05
        self.poly([(sh[0] - 2.8, sh[1] + 1.8), (sh[0] + 3.0, sh[1] + 1.8),
                   (hip[0] + 3.4 + sw, hip[1] + 7.0), (hip[0] - 3.2 + sw, hip[1] + 7.0)], tab, cyl=0.8)
        g = self.m("gold")
        self.ln((hip[0] - 3.0 + sw, hip[1] + 6.6), (hip[0] + 3.2 + sw, hip[1] + 6.6), g, width=0.8)
        if not self.back:
            # ash crown on the tabard
            c = (sh[0] + 0.2, sh[1] + 5.2)
            for dx in (-1.4, 0, 1.4):
                self.dot((c[0] + dx, c[1] - 1.0), g)
            self.ln((c[0] - 1.6, c[1]), (c[0] + 1.6, c[1]), g, width=0.9)
        # pauldrons
        for side, x in (("b", -4.8), ("f", 4.8)):
            self.ell((sh[0] + x, sh[1] + 0.8), 2.6, 2.0, self.m("steel"), bulge=0.9)
        # tassets / plate skirt
        self.ell((hip[0], hip[1] + 0.2), 4.6, 1.6, self.m("dark_steel"), bulge=0.7)

    def draw_headgear(self, j):
        h = j["head"]
        st = self.m("steel")
        self.ell((h[0] - 0.1, h[1] - 0.4), 4.5, 4.9, st)
        self.poly([(h[0] - 4.5, h[1] + 1.5), (h[0] + 4.5, h[1] + 1.5), (h[0] + 4.0, h[1] + 4.6),
                   (h[0] - 4.0, h[1] + 4.6)], st, cyl=0.9)
        if not self.back:
            slit = self.m("eye_dark", "glow")
            self.ln((h[0] - 0.4, h[1] - 0.2), (h[0] + 4.0, h[1] - 0.2), slit, width=0.8)
            self.ln((h[0] + 1.8, h[1] + 0.6), (h[0] + 1.8, h[1] + 3.6), self.m("dark_steel"), width=0.8)
        # burgundy crest
        crest = self.m("burgundy")
        for k in range(6):
            self.ell((h[0] - 2.6 + k * 0.9, h[1] - 5.3 - 0.4 * (k < 3)), 1.2, 1.2, crest)
        self.ln((h[0] - 4.2, h[1] - 1.2), (h[0] + 4.2, h[1] - 1.2), self.m("gold"), width=0.7)

    def draw_weapon(self, j):
        sword(self, j, length=17.0, blade=EMBER_EDGE, hilt="gold", width=1.8)


class DawnSeer(Humanoid):
    def __init__(self):
        super().__init__(attack="cast", **HERO)
        self.torso = "robe_white"
        self.robe = "robe_white"
        self.robe_len = 14.5
        self.arm_m = "robe_white"
        self.legs_m = "robe_white"
        self.boots = "leather"
        self.belt = "blue"
        self.buckle = "gold"
        self.shadow_r = (8.0, 2.6)

    def draw_robe(self, j):
        super().draw_robe(j)
        hip = j["hip"]
        sw = self.pose.legs[1][0] * 0.06
        L = self.robe_len
        self.ln((hip[0] - 5.8 + sw, hip[1] + L - 0.5), (hip[0] + 6.2 + sw, hip[1] + L - 0.5), self.m("gold"), width=0.9)

    def draw_torso(self, j):
        super().draw_torso(j)
        sh, hip = j["sh"], j["hip"]
        sash = self.m("blue")
        self.poly([(sh[0] - 4.0, sh[1] + 1.0), (sh[0] - 1.8, sh[1] + 0.4), (hip[0] + 4.0, hip[1] - 1.0),
                   (hip[0] + 2.4, hip[1] + 0.4)], sash, cyl=0.3)
        if not self.back:
            self.ln((sh[0] - 0.4, sh[1] + 0.6), (sh[0] + 0.4, hip[1] - 2), self.m("gold"), width=0.7)

    def draw_headgear_back(self, j):
        h = j["head"]
        hood = self.m("robe_white")
        self.ell((h[0] - 0.3, h[1] - 0.2), 5.0, 5.2, hood)
        self.poly([(h[0] - 5.0, h[1] + 2.0), (h[0] + 5.0, h[1] + 2.0), (h[0] + 5.6, h[1] + 6.0),
                   (h[0] - 5.6, h[1] + 6.0)], hood, cyl=0.9)

    def draw_headgear(self, j):
        h = j["head"]
        hood = self.m("robe_white")
        if self.back:
            self.ell((h[0] - 0.2, h[1] - 0.2), 4.8, 5.0, hood)
            return
        hair = self.m("hair_blond")
        self.ln((h[0] - 2.0, h[1] - 1.6), (h[0] + 3.2, h[1] - 1.8), hair, width=1.1)
        self.cap((h[0] - 3.2, h[1] - 1), (h[0] - 3.0, h[1] + 4.2), 0.9, 1.0, hair)
        self.ell((h[0] - 0.6, h[1] - 3.2), 4.8, 2.2, hood)
        self.cap((h[0] - 4.4, h[1] - 1.5), (h[0] - 4.2, h[1] + 3.5), 1.2, 1.4, hood)
        self.ln((h[0] - 3.8, h[1] - 2.6), (h[0] + 3.6, h[1] - 2.9), self.m("gold"), width=0.7)

    def draw_weapon(self, j):
        def sun(h, top, a):
            g = h.m("gold")
            h.ln((top[0] - 1.8, top[1] + 0.8), (top[0] + 1.8, top[1] + 0.8), g, width=0.9)
            h.ln((top[0] - 1.8, top[1] + 0.8), (top[0] - 1.6, top[1] - 1.6), g, width=0.8)
            h.ln((top[0] + 1.8, top[1] + 0.8), (top[0] + 1.6, top[1] - 1.6), g, width=0.8)
            glow = h.m("holy", "glow")
            f = h.pose.fx
            h.ell((top[0], top[1] - 1.6), 1.4 + f * 0.6, 1.8 + f * 0.6, h.m("holy"), bulge=1.0)
            h.dot((top[0] - 0.4, top[1] - 2.2), glow)
            if f >= 0.8:
                for k in range(8):
                    p = add((top[0], top[1] - 1.6), ang(k * 45 + 22, 3.6 + f))
                    h.dot(p, glow)
        staff(self, j, length=24.0, top_fn=sun, wood="wood")


class AshenProphet(Humanoid):
    def __init__(self):
        super().__init__(attack="cast", **HERO)
        self.torso = CHARCOAL
        self.robe = CHARCOAL
        self.robe_len = 15.0
        self.arm_m = CHARCOAL
        self.legs_m = CHARCOAL
        self.boots = "leather_dark"
        self.belt = "blood"
        self.buckle = "ember"
        self.shadow_r = (8.5, 2.7)

    def draw_robe(self, j):
        super().draw_robe(j)
        hip = j["hip"]
        sw = self.pose.legs[1][0] * 0.06
        L = self.robe_len
        self.ln((hip[0] - 5.8 + sw, hip[1] + L - 0.4), (hip[0] + 6.2 + sw, hip[1] + L - 0.4), self.m("ember"), width=0.8)

    def draw_torso(self, j):
        super().draw_torso(j)
        sh, hip = j["sh"], j["hip"]
        if not self.back:
            st = self.m("burgundy")
            self.poly([(sh[0] - 1.4, sh[1] + 0.5), (sh[0] + 1.6, sh[1] + 0.5), (hip[0] + 1.6, hip[1] + 11),
                       (hip[0] - 1.4, hip[1] + 11)], st, cyl=0.3)
            for k in range(3):
                self.dot((hip[0] + 0.1, sh[1] + 3 + k * 5), self.m("ember", "glow"))
        for x in (-4.9, 4.9):
            self.ell((sh[0] + x, sh[1] + 0.6), 2.5, 1.9, self.m(BONE), bulge=0.9)
            self.dot((sh[0] + x - 0.5, sh[1] - 1.1), self.m(BONE))

    def draw_headgear_back(self, j):
        h = j["head"]
        self.ell((h[0] - 0.3, h[1] - 0.2), 5.0, 5.3, self.m(CHARCOAL))

    def draw_headgear(self, j):
        h = j["head"]
        hood = self.m(CHARCOAL)
        bone = self.m(BONE)
        if self.back:
            self.ell((h[0] - 0.2, h[1] - 0.2), 4.8, 5.1, hood)
        else:
            self.ell((h[0] + 1.0, h[1] + 0.6), 3.4, 3.8, bone, bulge=0.8)
            self.dot((h[0] + 0.0, h[1] + 0.2), self.m("ember", "glow"))
            self.dot((h[0] + 2.4, h[1] + 0.2), self.m("ember", "glow"))
            self.ln((h[0] - 0.2, h[1] + 2.6), (h[0] + 2.4, h[1] + 2.6), self.m("eye_dark", "glow"), width=0.7)
            self.ell((h[0] - 0.8, h[1] - 3.3), 4.8, 2.0, hood)
            self.cap((h[0] - 4.4, h[1] - 1.5), (h[0] - 4.0, h[1] + 3.5), 1.2, 1.4, hood)
        for dx, lean in ((-2.2, -20), (2.4, 20)):
            base = (h[0] + dx, h[1] - 4.2)
            self.cap(base, add(base, ang(180 + lean, 3.0)), 0.9, 0.4, bone)

    def draw_weapon(self, j):
        def censer(h, top, a):
            h.ln((top[0] - 2.2, top[1]), (top[0] + 2.2, top[1]), h.m("iron"), width=1.0)
            h.ln((top[0], top[1]), (top[0], top[1] + 2.8), h.m("iron"), width=0.6)
            h.ell((top[0], top[1] + 3.6), 1.8, 1.4, h.m("iron"), bulge=0.8)
            f = h.pose.fx
            h.ell((top[0], top[1] + 3.2), 0.9, 0.9 + f * 0.6, h.m("ember", "glow"))
            if f >= 0.4:
                em = h.m("ember", "glow")
                for k, (dx, dy) in enumerate(((-2.5, -1), (2.6, -1.4), (0.2, -3.2), (-3.4, 1.2), (3.6, 1.0))):
                    if k < 2 + f * 3:
                        h.dot((top[0] + dx * (0.8 + f * 0.4), top[1] + dy), em)
        staff(self, j, length=24.0, top_fn=censer)


def main():
    save(AshKnight().sheet(), OUT_UNITS / "ash_knight_sheet.png")
    save(DawnSeer().sheet(), OUT_UNITS / "dawn_seer_sheet.png")
    save(AshenProphet().sheet(), OUT_UNITS / "ashen_prophet_sheet.png")
    print("heroes: 3 sheets of 16x2 frames 64x64")


if __name__ == "__main__":
    main()
