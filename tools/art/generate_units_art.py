#!/usr/bin/env python3
"""Units of Esterval, the Ashen Order and the bandits (2x art rework).

Sheets: 16x2 frames of 48x48, pivot (24, 44) -- see ac_rig.py for the
column layout. Run:  python3 tools/art/generate_units_art.py
"""
import math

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


def mountain_emblem(h, c, r):
    """Stone Alliance: a white-capped peak."""
    g = h.m("gold")
    h.poly([(c[0] - 2.6, c[1] + 1.6), (c[0] - 0.4, c[1] - 1.8), (c[0] + 0.6, c[1] - 0.4), (c[0] + 1.4, c[1] - 1.2),
            (c[0] + 2.8, c[1] + 1.6)], g, normal=(-0.3, -0.5, 0.8))
    h.dot((c[0] - 0.4, c[1] - 1.4), h.m(ramp("#e8eef4", "#ffffff"), "glow"))


EMBLEM = [crown_emblem]   # swapped by generate_stone_art.py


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
        round_shield(self, j, r=5.4, emblem=EMBLEM[0])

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
    build_new_units()



# ---------------------------------------------------------------------------
# New units (units pass): archer, rider, ram.
# ---------------------------------------------------------------------------
class Archer(Humanoid):
    """Esterval archer: green-brown leathers, burgundy hood, longbow, quiver."""

    def __init__(self):
        super().__init__(attack="shoot")
        self.torso = "leather"
        self.arm_m = "green_cloth"
        self.legs_m = "pants"
        self.boots = "leather_dark"

    def draw_torso(self, j):
        super().draw_torso(j)
        sh, hip = j["sh"], j["hip"]
        sw = self.pose.legs[1][0] * 0.05
        self.poly([(hip[0] - 4.3, hip[1] - 1), (hip[0] + 4.3, hip[1] - 1), (hip[0] + 4.8 + sw, hip[1] + 4.5),
                   (hip[0] - 4.6 + sw, hip[1] + 4.5)], self.m("green_cloth"), cyl=1.0)
        if not self.back:
            self.ln((sh[0] - 3.6, sh[1] + 0.8), (hip[0] + 3.8, hip[1] - 1.2), self.m("leather_dark"), width=1.0)

    def draw_offhand_back_pre(self, j):
        self._quiver(j)

    def draw_cape(self, j):
        if not self.back:
            self._quiver(j)

    def _quiver(self, j):
        sh = j["sh"]
        q = self.m("leather")
        base = (sh[0] - 3.5, sh[1] + 1)
        self.cap(base, (base[0] - 1.5, base[1] - 7), 1.6, 1.8, q)
        for k in range(3):
            self.ln((base[0] - 1.2 + k * 0.6, base[1] - 7), (base[0] - 1.8 + k * 0.7, base[1] - 9.5),
                    self.m(ramp("#c8c0b0", "#f8f4ec")), width=0.6)

    def draw_headgear_back(self, j):
        h = j["head"]
        self.ell((h[0] - 0.3, h[1] - 0.3), 4.9, 4.9, self.m("burgundy"))

    def draw_headgear(self, j):
        h = j["head"]
        hood = self.m("burgundy")
        if self.back:
            self.ell((h[0] - 0.2, h[1] - 0.3), 4.7, 4.8, hood)
            return
        self.ell((h[0] - 0.6, h[1] - 3.0), 4.7, 2.2, hood)
        self.cap((h[0] - 4.3, h[1] - 1.5), (h[0] - 4.0, h[1] + 3.0), 1.2, 1.3, hood)

    def draw_weapon(self, j):
        hand = j["hand_f"]
        if self.pose.drop:
            self._ground = True
            hand = (5.0, -1.0)
            pts = [(hand[0] - 7 + k * 2.4, hand[1] - abs(k - 3) * 0.3) for k in range(7)]
        else:
            draw_hand = j["hand_b"]
            pull = 0.0 if self.pose.fx >= 1.0 else max(0.0, (draw_hand[0] - hand[0]) * -0.4)
            pts = []
            for k in range(9):
                t = (k - 4) / 4.0
                pts.append((hand[0] + 2.2 * (1 - t * t) - 0.6, hand[1] + t * 9.0))
            string_mid = (hand[0] - 1.2 - (3.5 if self.pose.arm_b[1] < -100 else 0), hand[1])
            self.ln(pts[0], string_mid, self.m(ramp("#d8d0c0", "#f0ece4")), width=0.5)
            self.ln(string_mid, pts[-1], self.m(ramp("#d8d0c0", "#f0ece4")), width=0.5)
            if self.pose.fx >= 0.4 and self.pose.fx < 1.0:
                self.ln(string_mid, (hand[0] + 6, hand[1]), self.m("wood_pale"), width=0.6)
        for p0, p1 in zip(pts, pts[1:]):
            self.ln(p0, p1, self.m("wood"), width=1.1, normal=(-0.5, -0.4, 0.7))


class Rider(Humanoid):
    """Esterval rider: a knight in mail and burgundy on a bay horse, with a lance."""

    def __init__(self):
        super().__init__(fw=64, fh=64, pivot=(30, 57), s=1.0, attack="thrust")
        self.torso = "steel"
        self.arm_m = "steel"
        self.shadow_r = (15.0, 3.6)
        self.horse = ramp("#1e120a", "#3a2414", "#5a3820", "#7a4e2c", "#966a40", "#b08458")

    def render(self, pose, back):
        self.pose = pose
        self.back = back
        from ac_kit import Raster
        self.R = Raster(self.fw, self.fh)
        self._ground = False
        p = pose
        p.rot, p.shift = 0.0, (0.0, 0.0)   # the horse falls on its side, not around the feet
        dead = p.dead and p.squash >= 0.5
        sq = 0.0
        bob = p.bob * 1.2
        lunge = 2.5 * p.fx if not dead else 0.0
        horse = self.m(self.horse)
        dark = self.m(ramp("#120a06", "#24160c", "#3a2414", "#5a3820"))
        body_y = (-14.0 + bob) if not dead else -5.5
        bx = lunge
        # legs (far pair darker), trotting with the walk phase
        phase = p.legs[0][0] / 26.0 if not dead else 0.0
        for k, (lx, far) in enumerate(((-8, True), (-6, False), (7, True), (9, False))):
            a = (phase * 30 * (1 if k in (0, 3) else -1)) if not dead else 95 + k * 6
            top = (bx + lx, body_y + 3)
            knee = add(top, ang(a, 6.5))
            foot = add(knee, ang(a - 10 if not dead else a + 15, 6.0))
            if not dead and foot[1] > -0.3:
                foot = (foot[0], -0.3)
            m = dark if far else horse
            self.cap(top, knee, 1.8, 1.3, m)
            self.cap(knee, foot, 1.2, 1.0, m)
            self.ell(foot, 1.4, 0.8, self.m("leather_dark"))
        # body, neck and head
        self.ell((bx, body_y), 11.5, 5.6, horse)
        self.ell((bx + 1, body_y + 2.6), 8.5, 2.6, horse, bulge=0.6, bias=-0.08)
        self.poly([(bx - 6, body_y - 4.5), (bx + 5, body_y - 4.5), (bx + 6, body_y + 2.5), (bx - 7, body_y + 2.5)],
                  self.m("burgundy"), cyl=0.6)                       # caparison
        self.ln((bx - 6.5, body_y + 2.3), (bx + 6, body_y + 2.3), self.m("gold"), width=0.8)
        neck0 = (bx + 9, body_y - 2)
        head = (bx + 15, body_y - 9 + (2 if p.fx >= 1.0 else 0)) if not dead else (bx + 15, body_y + 1)
        self.cap(neck0, head, 3.4, 2.4, horse)
        self.cap(head, add(head, (3.6, 2.2)), 2.4, 1.6, horse)
        self.ln((neck0[0] - 1, neck0[1] - 3), (head[0] - 1, head[1] - 2.5), dark, width=1.4)   # mane
        self.dot((head[0] + 0.6, head[1] - 0.6), self.m("eye_dark", "glow"))
        self.cap((bx - 11, body_y - 1), (bx - 14, body_y + 6), 1.6, 0.9, dark)             # tail
        if dead:
            # the rider lies beside the horse, the lance on the ground
            self.poly([(bx - 26, -3.5), (bx - 15, -3.0), (bx - 15, 0.0), (bx - 26, -0.5)], self.m("burgundy"), cyl=0.4)
            self.ell((bx - 28, -2.2), 2.8, 2.4, self.m("steel"))
            self.ln((bx - 22, 1.5), (bx + 4, 2.5), self.m("wood"), width=1.0)
            return self.R.to_image()
        # rider on the saddle
        seat = (bx - 1, body_y - 5)
        self.cap(seat, (seat[0] + 3, seat[1] + 5), 1.8, 1.6, self.m("pants"))           # near leg
        self.poly([(seat[0] - 3.6, seat[1] - 9), (seat[0] + 3.2, seat[1] - 9), (seat[0] + 3.4, seat[1] + 0.5),
                   (seat[0] - 3.4, seat[1] + 0.5)], self.m("steel"), cyl=0.9)
        self.poly([(seat[0] - 2.4, seat[1] - 8), (seat[0] + 2.4, seat[1] - 8), (seat[0] + 2.8, seat[1] + 1),
                   (seat[0] - 2.6, seat[1] + 1)], self.m("burgundy"), cyl=0.6)
        hd = (seat[0] + 0.5, seat[1] - 12.5)
        self.ell(hd, 3.2, 3.4, self.m("steel"))
        if not back:
            self.ln((hd[0] - 0.2, hd[1]), (hd[0] + 2.8, hd[1]), self.m("eye_dark", "glow"), width=0.7)
        self.ell((hd[0] - 0.5, hd[1] - 3.4), 1.4, 1.0, self.m("burgundy"))
        # lance: couched forward, thrust in the attack
        reach = 3.0 * p.fx
        hand = (seat[0] + 3.5, seat[1] - 5)
        a = 95 if p.fx else 120
        tip = add(hand, ang(a, 18 + reach))
        butt = add(hand, ang(a, -7))
        self.ln(butt, tip, self.m("wood"), width=1.2)
        self.ln(add(tip, ang(a, -3)), tip, self.m("steel"), width=1.4)
        self.poly([add(hand, ang(a, 6)), add(add(hand, ang(a, 6)), (0, 3)), add(hand, ang(a, 10))], self.m("burgundy"))
        # shield on the far side
        self.ell((seat[0] - 3.5, seat[1] - 4), 2.4, 3.2, self.m("burgundy"), bulge=0.4)
        return self.R.to_image()


class Ram(Humanoid):
    """Siege ram: a roofed wooden frame on four wheels, an iron-capped log."""

    def __init__(self):
        super().__init__(fw=72, fh=56, pivot=(36, 50), s=1.0)
        self.shadow_r = (20.0, 4.2)

    def frames(self):
        out = super().frames()
        for i, p in enumerate(out):
            p.ram_i = i
        return out

    def render(self, pose, back):
        self.pose = pose
        self.back = back
        from ac_kit import Raster
        self.R = Raster(self.fw, self.fh)
        self._ground = False
        wood = self.m("wood")
        dark = self.m(ramp("#1a100a", "#2a1a10", "#3a2616", "#4e341e"))
        iron = self.m("iron")
        hide = self.m(ramp("#3a2a1a", "#5a4228", "#7a5a38", "#967448", "#b08e5c"))
        pose.rot, pose.shift = 0.0, (0.0, 0.0)
        dead = pose.dead
        sq = pose.squash if dead else 0.0
        i = getattr(pose, "ram_i", 0)
        # log swing in the attack (columns 8-11)
        swing = [0, 0, 0, 0, 0, 0, 0, 0, -6, -9, 5, 1, 0, 0, 0, 0][i]
        spin = i * 0.9
        y0 = -9.0 + sq * 4
        # wheels: far ones darker, spokes turn while moving
        for (wx, far) in ((-12, True), (11, True), (-14, False), (9, False)):
            c = (wx + (2 if far else 0), y0 + 2 - (2 if far else 0))
            self.ell(c, 4.6, 4.6, dark if far else wood, bulge=0.5)
            self.ell(c, 1.4, 1.4, iron)
            for k in range(2):
                a = spin + k * math.pi / 2
                self.ln((c[0] - math.cos(a) * 3.6, c[1] - math.sin(a) * 3.6),
                        (c[0] + math.cos(a) * 3.6, c[1] + math.sin(a) * 3.6), dark, width=0.8)
        # chassis
        self.poly([(-18, y0 - 6), (16, y0 - 6), (18, y0 - 1), (-16, y0 - 1)], wood, normal=(0, -0.4, 0.9))
        # log
        lx = swing
        self.cap((-14 + lx, y0 - 10), (17 + lx, y0 - 9), 2.6, 2.6, self.m("wood_pale"))
        self.ell((19 + lx, y0 - 9), 3.4, 3.2, iron)
        self.ln((-4 + lx, y0 - 13), (-4 + lx, y0 - 22), dark, width=0.6)     # chains
        self.ln((8 + lx, y0 - 13), (8 + lx, y0 - 22), dark, width=0.6)
        # roof of hides on a frame
        if not dead or sq < 0.6:
            for x in (-15, -3, 9):
                self.ln((x, y0 - 6), (x + 2, y0 - 22), wood, width=1.2)
            self.poly([(-18, y0 - 18), (14, y0 - 18), (17, y0 - 25), (-12, y0 - 30), (-20, y0 - 22)], hide, cyl=0.4,
                      normal=(-0.2, -0.6, 0.7))
            for k in range(4):
                self.ln((-14 + k * 8, y0 - 19), (-10 + k * 8, y0 - 27), self.m(ramp("#2a1c10", "#3a2a1a")), width=0.6)
        else:
            self.poly([(-20, -4), (14, -3), (18, -7), (-16, -9)], hide, normal=(0, -0.6, 0.7))
        return self.R.to_image()


def build_new_units():
    save(Archer().sheet(), OUT_UNITS / "archer_sheet.png")
    save(Rider().sheet(), OUT_UNITS / "rider_sheet.png")
    save(Ram().sheet(), OUT_UNITS / "ram_sheet.png")
    print("units: archer, rider, ram")


if __name__ == "__main__":
    main()
