#!/usr/bin/env python3
"""Units of Esterval, the Ashen Order and the bandits (2x art rework).

Sheets: 16x2 frames of 48x48, pivot (24, 44) -- see ac_rig.py for the
column layout. Run:  python3 tools/art/generate_units_art.py
"""
from ac_kit import OUT_UNITS, P, ramp, save
from ac_rig import (Humanoid, add, ang, axe, club, kite_shield, round_shield, staff,
                    sword)


# ---------------------------------------------------------------------------
# Worker: hooded peasant with a felling axe (work = chop).
# ---------------------------------------------------------------------------
class Worker(Humanoid):
    def __init__(self):
        super().__init__(attack="swing")
        self.torso = "tunic"
        self.legs_m = "pants"
        self.boots = "leather"
        self.arm_m = "linen"

    def draw_torso(self, j):
        super().draw_torso(j)
        # apron / tunic skirt over the hips
        hip = j["hip"]
        t = self.m("tunic")
        sw = self.pose.legs[1][0] * 0.04
        self.poly([(hip[0] - 4.3, hip[1] - 1), (hip[0] + 4.3, hip[1] - 1),
                   (hip[0] + 5.0 + sw, hip[1] + 4.0), (hip[0] - 4.8 + sw, hip[1] + 4.0)], t, cyl=1.0)

    def draw_headgear_back(self, j):
        h = j["head"]
        hood = self.m("burgundy")
        # hood shell behind the face, cowl on the shoulders
        self.poly([(h[0] - 5.2, h[1] + 2.0), (h[0] + 5.0, h[1] + 2.0), (h[0] + 5.8, h[1] + 6.2),
                   (h[0] - 5.6, h[1] + 6.2)], hood, cyl=0.9)
        self.ell((h[0] - 0.3, h[1] - 0.4), 5.0, 5.0, hood)

    def draw_headgear(self, j):
        h = j["head"]
        hood = self.m("burgundy")
        if self.back:
            self.ell((h[0] - 0.2, h[1] - 0.2), 4.7, 4.9, hood)
            self.ln((h[0] - 0.5, h[1] - 3), (h[0] - 1.0, h[1] + 4), hood, width=0.8, normal=(0.7, 0, 0.5))
            return
        # hood rim over the brow and down the left cheek
        self.ell((h[0] - 0.6, h[1] - 3.0), 4.7, 2.3, hood)
        self.cap((h[0] - 4.3, h[1] - 1.5), (h[0] - 4.0, h[1] + 3.0), 1.2, 1.3, hood)
        hair = self.m("hair_brown")
        self.ln((h[0] - 1.5, h[1] - 1.1), (h[0] + 3.0, h[1] - 1.3), hair, width=0.9)

    def draw_weapon(self, j):
        axe(self, j, length=10.0)


# ---------------------------------------------------------------------------
# Swordsman: nasal helm, mail, burgundy surcoat, round shield.
# ---------------------------------------------------------------------------
def crown_emblem(h, c, r):
    g = h.m("gold")
    y = c[1] - 0.6
    for dx in (-1.6, 0.0, 1.6):
        h.dot((c[0] + dx, y - 1.2), g)
    h.ln((c[0] - 1.8, y), (c[0] + 1.8, y), g, width=1.0)


class Swordsman(Humanoid):
    def __init__(self):
        super().__init__(attack="swing")
        self.torso = "steel"
        self.arm_m = "steel"
        self.legs_m = "pants"
        self.boots = "leather_dark"
        self.glove = "leather"

    def draw_torso(self, j):
        super().draw_torso(j)
        sh, hip = j["sh"], j["hip"]
        sur = self.m("burgundy")
        sw = self.pose.legs[1][0] * 0.05
        # surcoat over the mail, gold trim at the hem
        self.poly([(sh[0] - 3.3, sh[1] + 1.5), (sh[0] + 3.6, sh[1] + 1.5),
                   (hip[0] + 4.8 + sw, hip[1] + 5.0), (hip[0] - 4.6 + sw, hip[1] + 5.0)], sur, cyl=1.0)
        self.ln((hip[0] - 4.4 + sw, hip[1] + 4.6), (hip[0] + 4.6 + sw, hip[1] + 4.6), self.m("gold"), width=0.9)
        if not self.back:
            self.ln((sh[0] + 0.2, sh[1] + 3), (hip[0] + 0.3, hip[1] - 2), self.m("gold"), width=0.8)

    def draw_headgear(self, j):
        h = j["head"]
        st = self.m("steel")
        self.ell((h[0] - 0.2, h[1] - 1.2), 4.5, 3.9, st)
        self.poly([(h[0] - 4.7, h[1] - 1.0), (h[0] + 4.5, h[1] - 1.0), (h[0] + 4.6, h[1] + 0.2),
                   (h[0] - 4.8, h[1] + 0.2)], self.m("dark_steel"))
        if not self.back:
            self.ln((h[0] + 2.2, h[1] - 0.5), (h[0] + 2.2, h[1] + 2.4), st, width=1.0)
        # mail coif on the neck
        self.cap((h[0] - 3.4, h[1] + 2.0), (h[0] - 3.0, h[1] + 4.8), 1.4, 1.6, self.m("dark_steel"))

    def draw_weapon(self, j):
        sword(self, j, length=11.5)

    def draw_offhand(self, j):
        round_shield(self, j, r=5.4, emblem=crown_emblem)

    def draw_offhand_back_pre(self, j):
        pass


# ---------------------------------------------------------------------------
# Bandit: dark hood, face mask, leather, a studded club.
# ---------------------------------------------------------------------------
class Bandit(Humanoid):
    def __init__(self):
        super().__init__(attack="swing")
        self.torso = "leather_dark"
        self.arm_m = "leather"
        self.legs_m = "wool_grey"
        self.boots = "leather_dark"
        self.skin = "skin_dark"
        self.buckle = "iron"

    def draw_torso(self, j):
        super().draw_torso(j)
        sh, hip = j["sh"], j["hip"]
        # baldric strap and a ragged jerkin skirt
        if not self.back:
            self.ln((sh[0] - 3.8, sh[1] + 1), (hip[0] + 3.6, hip[1] - 1.5), self.m("leather"), width=1.0)
        sw = self.pose.legs[1][0] * 0.05
        self.poly([(hip[0] - 4.3, hip[1] - 1), (hip[0] + 4.3, hip[1] - 1), (hip[0] + 4.6 + sw, hip[1] + 3.5),
                   (hip[0] + 1.5 + sw, hip[1] + 2.6), (hip[0] - 1.0 + sw, hip[1] + 3.8),
                   (hip[0] - 4.6 + sw, hip[1] + 3.2)], self.m("leather"), cyl=1.0)

    def draw_headgear(self, j):
        h = j["head"]
        hood = self.m("leather_dark")
        if self.back:
            self.ell((h[0] - 0.2, h[1] - 0.3), 4.7, 4.8, hood)
            self.poly([(h[0] - 4.6, h[1]), (h[0] + 4.0, h[1]), (h[0] + 2.0, h[1] + 7.0),
                       (h[0] - 1.0, h[1] + 8.0)], hood, cyl=0.7)
        else:
            self.ell((h[0] - 0.6, h[1] - 1.8), 4.8, 3.6, hood)
            self.cap((h[0] - 4.3, h[1] - 1), (h[0] - 4.0, h[1] + 4), 1.4, 1.6, hood)
            # mask over mouth and nose
            mask = self.m("wool_grey")
            self.poly([(h[0] - 3.2, h[1] + 1.2), (h[0] + 4.3, h[1] + 1.0), (h[0] + 3.6, h[1] + 4.2),
                       (h[0] - 2.8, h[1] + 4.4)], mask, cyl=0.6)
            eye = self.m("ember", "glow")
            self.dot((h[0] + 1.2, h[1] + 0.1), self.m("eye_dark", "glow"))
            self.dot((h[0] + 3.2, h[1] + 0.1), self.m("eye_dark", "glow"))

    def draw_weapon(self, j):
        club(self, j, length=9.5)


# ---------------------------------------------------------------------------
# Ashen Order: acolyte (grey robe, ash sickle) and fire priest (ember robe,
# brazier staff, cast attack).
# ---------------------------------------------------------------------------
class Acolyte(Humanoid):
    def __init__(self):
        super().__init__(attack="swing")
        self.torso = "robe_ash"
        self.robe = "robe_ash"
        self.robe_len = 14.0
        self.arm_m = "robe_ash"
        self.legs_m = "robe_ash"
        self.boots = "leather_dark"
        self.skin = "skin"
        self.buckle = "ember"
        self.belt = "robe_ember"

    def draw_headgear(self, j):
        h = j["head"]
        hood = self.m("robe_ash")
        self.ell((h[0] - 0.3, h[1] - 1.0), 4.9, 4.6, hood)
        self.poly([(h[0] - 5.2, h[1] + 0.5), (h[0] + 4.8, h[1] + 0.5), (h[0] + 5.6, h[1] + 6.0),
                   (h[0] - 5.6, h[1] + 6.0)], hood, cyl=0.9)
        if not self.back:
            face = self.m("skin")
            self.ell((h[0] + 1.6, h[1] + 1.0), 2.7, 3.0, face, bias=-0.15)
            self.dot((h[0] + 1.0, h[1] + 0.6), self.m("ember", "glow"))
            self.dot((h[0] + 3.0, h[1] + 0.6), self.m("ember", "glow"))
            self.ln((h[0] + 1.6, h[1] - 3.6), (h[0] + 1.6, h[1] - 2.2), self.m("robe_ember"), width=1.0)

    def draw_weapon(self, j):
        a = self.weapon_angle(j)
        hand = j["hand_f"]
        if self.pose.drop:
            self._ground = True
            hand, a = (3.0, -1.0), 95
        top = add(hand, ang(a, 8.5))
        self.ln(add(hand, ang(a, -2)), top, self.m("wood"), width=1.2)
        # curved blade
        pts = [top]
        for k in range(1, 6):
            pts.append(add(top, add(ang(a + 90 + k * 22, 1.2 + k * 0.9), (0, 0))))
        for p0, p1 in zip(pts, pts[1:]):
            self.ln(p0, p1, self.m("dark_steel"), width=1.3, normal=(-0.5, -0.6, 0.6))
        if self.pose.fx >= 0.9 and not self.pose.dead:
            from ac_rig import trail
            trail(self, hand, a, 8.5)


class FirePriest(Humanoid):
    def __init__(self):
        super().__init__(attack="cast")
        self.torso = "robe_ember"
        self.robe = "robe_ember"
        self.robe_len = 14.5
        self.arm_m = "robe_ember"
        self.legs_m = "robe_ember"
        self.boots = "leather_dark"
        self.belt = "gold"
        self.buckle = "ember"

    def draw_torso(self, j):
        super().draw_torso(j)
        sh, hip = j["sh"], j["hip"]
        if not self.back:
            # ash-grey stole with ember embroidery
            st = self.m("robe_ash")
            self.poly([(sh[0] - 1.6, sh[1]), (sh[0] + 1.6, sh[1]), (hip[0] + 1.4, hip[1] + 8),
                       (hip[0] - 1.4, hip[1] + 8)], st, cyl=0.4)
            for k in range(3):
                self.dot((hip[0], sh[1] + 3 + k * 4), self.m("ember", "glow"))

    def draw_headgear(self, j):
        h = j["head"]
        hood = self.m("robe_ember")
        self.ell((h[0] - 0.3, h[1] - 1.0), 4.8, 4.5, hood)
        self.poly([(h[0] - 1.8, h[1] - 4.5), (h[0] + 1.2, h[1] - 4.5), (h[0] - 0.8, h[1] - 8.5)], hood)
        self.poly([(h[0] - 5.0, h[1] + 0.5), (h[0] + 4.8, h[1] + 0.5), (h[0] + 5.4, h[1] + 5.5),
                   (h[0] - 5.4, h[1] + 5.5)], hood, cyl=0.9)
        if not self.back:
            self.ell((h[0] + 1.6, h[1] + 1.0), 2.7, 3.0, self.m("skin"), bias=-0.2)
            self.dot((h[0] + 1.0, h[1] + 0.6), self.m("ember", "glow"))
            self.dot((h[0] + 3.0, h[1] + 0.6), self.m("ember", "glow"))

    def draw_weapon(self, j):
        def brazier(h, top, a):
            h.ell(top, 2.2, 1.4, h.m("bronze"), bulge=0.7)
            f = h.pose.fx
            flame = h.m("ember", "glow")
            hgt = 2.5 + f * 3.5
            h.poly([(top[0] - 1.8, top[1] - 0.8), (top[0] + 1.8, top[1] - 0.8),
                    (top[0] + 0.4, top[1] - 0.8 - hgt), (top[0] - 0.6, top[1] - 0.8 - hgt * 0.7)], h.m("ember"),
                   normal=(0, -1, 0.3))
            h.ell((top[0], top[1] - 1.8), 1.0, 1.4 + f, flame)
            if f >= 0.9:
                h.ell((top[0] + 4, top[1] - 2), 1.6, 1.6, flame)
                h.ell((top[0] + 7, top[1] - 1), 1.0, 1.0, flame)
        staff(self, j, length=19.0, top_fn=brazier)


def main():
    save(Worker().sheet(), OUT_UNITS / "worker_sheet.png")
    save(Swordsman().sheet(), OUT_UNITS / "swordsman_sheet.png")
    save(Bandit().sheet(), OUT_UNITS / "bandit_sheet.png")
    save(Acolyte().sheet(), OUT_UNITS / "acolyte_sheet.png")
    save(FirePriest().sheet(), OUT_UNITS / "fire_priest_sheet.png")
    print("units: 5 sheets of 16x2 frames 48x48")


if __name__ == "__main__":
    main()
