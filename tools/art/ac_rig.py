#!/usr/bin/env python3
"""Skeletal sprite rigs for units, heroes and creatures (2x art rework).

Sheet layout (every unit, hero and creature):
    16 columns x 2 rows.
    row 0 = facing the camera (SE; SW is the same frame flipped),
    row 1 = facing away (NE; NW flipped).
    columns: 0-1 idle (breathing), 2-7 walk (6 frames), 8-11 attack / work
    (wind-up, swing, strike, recover), 12-15 death (falls and lies still).
The game reads the column ranges from Unit.ANIMATIONS.

Poses are joint angles; the renderer (ac_kit.Raster) lights every primitive
from the top-left and outlines the silhouette, so all units share one look.
Angles: 0 = straight down, +90 = forward (screen right), 180 = up.
"""
import math

import numpy as np
from PIL import Image

from ac_kit import P, Raster, shadow_ellipse, ramp, rgb

COLS, ROWS = 16, 2
IDLE, WALK, ATTACK, DEATH = 0, 2, 8, 12


def ang(a, length):
    r = math.radians(a)
    return (math.sin(r) * length, math.cos(r) * length)


def add(p, q):
    return (p[0] + q[0], p[1] + q[1])


# ---------------------------------------------------------------------------
# Poses
# ---------------------------------------------------------------------------
class Pose:
    def __init__(self, **kw):
        self.bob = 0.0              # body offset (negative = up)
        self.lean = 0.0             # torso lean (deg, + forward)
        self.legs = [(0, 0), (0, 0)]  # (thigh, knee bend) for back/front leg
        self.arm_f = (10, -20)      # weapon arm: shoulder angle, elbow bend
        self.arm_b = (-8, 15)       # off arm
        self.weapon = None          # absolute weapon angle (None = follow forearm)
        self.rot = 0.0              # whole-body rotation about the feet (death)
        self.shift = (0.0, 0.0)
        self.squash = 0.0           # 0..1, death: lying flat
        self.fx = 0.0               # 0..1 effect strength (swing trail, cast glow)
        self.cape = 0.0             # cape flutter (-1..1)
        self.dead = False
        self.drop = False           # weapon dropped (death)
        self.__dict__.update(kw)


def walk_pose(i, stride=26.0, bob=1.0):
    ph = i / 6.0 * math.tau
    s = math.sin(ph)
    c = math.cos(ph)
    a0 = stride * s
    a1 = -stride * s
    k0 = max(0.0, -c) * 38 + 6
    k1 = max(0.0, c) * 38 + 6
    return Pose(bob=-abs(math.sin(ph)) * bob, legs=[(a0, k0), (a1, k1)],
                arm_f=(-a0 * 0.7 + 8, -18), arm_b=(a0 * 0.7 - 6, 16), cape=c)


def idle_pose(i):
    return Pose(bob=0.0 if i == 0 else 0.5, legs=[(-4, 4), (4, 4)],
                arm_f=(10 + i, -22), arm_b=(-8, 14))


def attack_pose(i, style="swing"):
    """Weapon attacks. style: swing (overhead chop), thrust, cast, chop."""
    if style == "cast":
        frames = [
            Pose(arm_f=(135, -25), arm_b=(40, -20), lean=-6, fx=0.4, legs=[(-6, 6), (8, 6)]),
            Pose(arm_f=(150, -20), arm_b=(60, -30), lean=-8, fx=0.8, legs=[(-6, 6), (8, 6)]),
            Pose(arm_f=(100, -5), arm_b=(30, -20), lean=8, fx=1.0, legs=[(-10, 6), (14, 10)]),
            Pose(arm_f=(60, -10), arm_b=(0, 10), lean=3, fx=0.3, legs=[(-6, 6), (8, 6)]),
        ]
        return frames[i]
    if style == "shoot":
        # bow arm (weapon arm) held out, the other hand draws the string
        frames = [
            Pose(arm_f=(85, -5), arm_b=(70, -60), lean=-2, legs=[(-8, 6), (10, 6)]),
            Pose(arm_f=(90, 0), arm_b=(90, -150), lean=-4, legs=[(-8, 6), (10, 6)], fx=0.5),
            Pose(arm_f=(90, 0), arm_b=(40, -30), lean=2, legs=[(-8, 6), (10, 6)], fx=1.0),
            Pose(arm_f=(60, -15), arm_b=(10, 10), lean=0, legs=[(-6, 6), (8, 6)]),
        ]
        return frames[i]
    if style == "thrust":
        frames = [
            Pose(arm_f=(40, -70), weapon=95, lean=-6, legs=[(-10, 6), (10, 8)]),
            Pose(arm_f=(60, -40), weapon=92, lean=0, legs=[(-12, 6), (14, 10)]),
            Pose(arm_f=(92, -4), weapon=90, lean=10, fx=1.0, legs=[(-16, 4), (22, 14)]),
            Pose(arm_f=(70, -20), weapon=96, lean=4, legs=[(-10, 6), (12, 8)]),
        ]
        return frames[i]
    # overhead swing / chop
    frames = [
        Pose(arm_f=(-140, 25), weapon=-120, lean=-8, legs=[(-8, 6), (10, 6)], arm_b=(20, -10)),
        Pose(arm_f=(165, -15), weapon=125, lean=-2, legs=[(-10, 6), (12, 8)], arm_b=(30, -20), fx=0.5),
        Pose(arm_f=(70, -8), weapon=60, lean=12, legs=[(-14, 4), (18, 14)], arm_b=(10, 10), fx=1.0, bob=1.0),
        Pose(arm_f=(30, -10), weapon=30, lean=6, legs=[(-10, 6), (12, 8)], arm_b=(0, 12)),
    ]
    return frames[i]


def death_pose(i, base=None):
    rots = [-22, -55, -82, -90]
    p = base or Pose()
    p.rot = rots[i]
    p.shift = (abs(rots[i]) / 90 * 12, 0)
    p.squash = [0, 0.1, 0.5, 1.0][i]
    p.dead = True
    p.drop = i >= 1
    p.arm_f = [(60, -20), (120, -10), (150, 0), (160, 0)][i]
    p.arm_b = [(-40, 10), (-90, 10), (-120, 0), (-130, 0)][i]
    p.legs = [(10, 10), (-6, 14)]
    return p


# ---------------------------------------------------------------------------
# Humanoid
# ---------------------------------------------------------------------------
class Humanoid:
    """A configurable person. Subclass hooks draw equipment.

    s: size factor (1.0 = unit in a 48x48 frame, ~1.3 = hero in 64x64)
    """

    def __init__(self, fw=48, fh=48, pivot=(24, 44), s=1.0, attack="swing"):
        self.fw, self.fh, self.pivot, self.s = fw, fh, pivot, s
        self.attack_style = attack
        self.skin = "skin"
        self.robe = None            # material of a long robe (covers legs)
        self.robe_len = 0.0
        self.torso = "tunic"
        self.legs_m = "pants"
        self.boots = "leather"
        self.belt = "leather_dark"
        self.buckle = "gold"
        self.arm_m = None           # sleeves (default torso)
        self.cape = None
        self.cape_len = 12.0
        self.shadow_r = (7.5, 2.6)

    # -- coordinate transform (scale, bob, death rotation) -------------------
    def T(self, p):
        s = self.s
        x, y = p[0] * s, p[1] * s
        if getattr(self, "_ground", False):
            return (self.pivot[0] + x, self.pivot[1] + y)
        if self.pose.rot:
            r = math.radians(self.pose.rot)
            c, sn = math.cos(r), math.sin(r)
            x, y = x * c - y * sn, x * sn + y * c
            if self.pose.squash:
                y = y * (1 - 0.25 * self.pose.squash)
        x += self.pose.shift[0] * s
        y += self.pose.shift[1] * s
        return (self.pivot[0] + x, self.pivot[1] + y)

    def cap(self, a, b, r0, r1, mat, **kw):
        self.R.capsule(self.T(a), self.T(b), r0 * self.s, r1 * self.s, mat, **kw)

    def ell(self, c, rx, ry, mat, **kw):
        tilt = kw.pop("tilt", 0.0) + math.radians(self.pose.rot)
        cc = self.T(c)
        self.R.ellipse(cc[0], cc[1], rx * self.s, ry * self.s, mat, tilt=tilt, **kw)

    def poly(self, pts, mat, **kw):
        self.R.poly([self.T(p) for p in pts], mat, **kw)

    def ln(self, a, b, mat, width=1.0, **kw):
        self.R.line(self.T(a), self.T(b), mat, width * max(1.0, self.s * 0.9), **kw)

    def dot(self, p, mat, **kw):
        q = self.T(p)
        self.R.dot(q[0], q[1], mat, **kw)

    def m(self, name, kind="lit", outline=None):
        return self.R.m(name, kind, outline)

    # -- skeleton -------------------------------------------------------------
    def skeleton(self):
        p = self.pose
        by = p.bob
        lean = p.lean
        hip = (0.0, -15.0 + by)
        lx = math.sin(math.radians(lean)) * 10
        sh = (lx, -25.0 + by)
        head = (lx * 1.25 + 0.6, -31.2 + by)
        j = {"hip": hip, "sh": sh, "head": head}
        # legs: back leg (index 0) at -x, front leg at +x
        for i, hx in enumerate((-2.3, 2.3)):
            th, kb = p.legs[i]
            h = (hx * 0.9, hip[1] + 0.5)
            knee = add(h, ang(th, 7.6))
            foot = add(knee, ang(th - kb, 7.4))
            if not p.dead:
                # feet never sink below the ground line
                over = foot[1] - (-0.2)
                if over > 0:
                    knee = (knee[0], knee[1] - over * 0.5)
                    foot = (foot[0], -0.2)
            j[f"hip{i}"], j[f"knee{i}"], j[f"foot{i}"] = h, knee, foot
        # arms
        for name, sx, (a, e) in (("b", -4.6, p.arm_b), ("f", 4.6, p.arm_f)):
            s0 = (sh[0] + sx, sh[1] + 1.2)
            el = add(s0, ang(a, 6.0))
            hand = add(el, ang(a + e, 5.6))
            j[f"sh_{name}"], j[f"el_{name}"], j[f"hand_{name}"] = s0, el, hand
            j[f"fore_{name}"] = a + e
        return j

    # -- parts --------------------------------------------------------------
    def draw_leg(self, j, i):
        legs = self.m(self.legs_m)
        boot = self.m(self.boots)
        self.cap(j[f"hip{i}"], j[f"knee{i}"], 2.0, 1.75, legs)
        self.cap(j[f"knee{i}"], j[f"foot{i}"], 1.7, 1.5, legs)
        f = j[f"foot{i}"]
        k = j[f"knee{i}"]
        mid = (k[0] * 0.35 + f[0] * 0.65, k[1] * 0.35 + f[1] * 0.65)
        self.cap(mid, f, 1.75, 1.75, boot)
        self.cap(f, add(f, (1.6, 0.1)), 1.5, 1.3, boot)

    def draw_torso(self, j):
        t = self.m(self.torso)
        sh, hip = j["sh"], j["hip"]
        lx = sh[0]
        pts = [(lx - 5.0, sh[1] - 0.2), (lx + 5.0, sh[1] - 0.2), (hip[0] + 4.2, hip[1] + 1.0),
               (hip[0] - 4.2, hip[1] + 1.0)]
        self.poly(pts, t, cyl=0.9, normal=(0, -0.15, 1))
        # shoulders round
        self.ell((lx, sh[1] + 0.8), 5.3, 2.4, t, bulge=0.8)

    def draw_belt(self, j):
        hip = j["hip"]
        b = self.m(self.belt)
        self.poly([(hip[0] - 4.3, hip[1] - 1.6), (hip[0] + 4.3, hip[1] - 1.6),
                   (hip[0] + 4.3, hip[1] - 0.2), (hip[0] - 4.3, hip[1] - 0.2)], b, cyl=0.9)
        if not self.back and self.buckle:
            self.ell((hip[0] + 0.5, hip[1] - 0.9), 0.9, 0.8, self.m(self.buckle))

    def draw_robe(self, j):
        r = self.m(self.robe)
        hip = j["hip"]
        sw = self.pose.legs[1][0] * 0.06
        L = self.robe_len
        pts = [(hip[0] - 4.4, hip[1] - 1.0), (hip[0] + 4.4, hip[1] - 1.0),
               (hip[0] + 6.4 + sw, hip[1] + L), (hip[0] - 6.0 + sw, hip[1] + L)]
        self.poly(pts, r, cyl=1.0)
        # hem shadow folds
        for k in (-2.5, 1.0, 3.8):
            self.ln((hip[0] + k * 0.8, hip[1] + 2), (hip[0] + k * 1.3 + sw, hip[1] + L - 0.5), r,
                    width=0.8, normal=(0.6, 0.2, 0.5))

    def draw_arm(self, j, side):
        mat = self.m(self.arm_m or self.torso)
        skin = self.m(self.skin)
        s0, el, hand = j[f"sh_{side}"], j[f"el_{side}"], j[f"hand_{side}"]
        self.cap(s0, el, 1.65, 1.45, mat)
        self.cap(el, hand, 1.45, 1.25, mat)
        self.ell(hand, 1.35, 1.35, self.m(self.glove) if getattr(self, "glove", None) else skin)

    def draw_head(self, j):
        h = j["head"]
        skin = self.m(self.skin)
        self.ell(h, 4.0, 4.3, skin)
        if not self.back:
            eye = self.m("eye_dark", "glow")
            self.dot((h[0] + 1.2, h[1] + 0.2), eye)
            self.dot((h[0] + 3.2, h[1] + 0.2), eye)

    def draw_cape(self, j):
        if not self.cape:
            return
        c = self.m(self.cape)
        sh = j["sh"]
        fl = self.pose.cape * 1.5
        L = self.cape_len
        pts = [(sh[0] - 5.0, sh[1] + 0.5), (sh[0] + 4.0, sh[1] + 0.5),
               (sh[0] + 5.0 - fl, sh[1] + L), (sh[0] - 7.5 - fl, sh[1] + L + 1)]
        self.poly(pts, c, cyl=0.8, normal=(0, 0.1, 1))

    # -- hooks for subclasses -------------------------------------------------
    def draw_headgear(self, j):
        pass

    def draw_weapon(self, j):
        pass

    def draw_offhand(self, j):
        pass

    def draw_extra_front(self, j):
        pass

    def weapon_angle(self, j):
        if self.pose.weapon is not None:
            return self.pose.weapon
        return j["fore_f"] + 75

    # -- frame --------------------------------------------------------------
    def render(self, pose, back):
        self.pose = pose
        self.back = back
        self.R = Raster(self.fw, self.fh)
        j = self.skeleton()
        self._ground = False
        c = lambda fn: self._call(fn, j)
        if back:
            c(self.draw_offhand_back_pre)
            self.draw_arm(j, "f")
            c(self.draw_weapon)
            self.draw_leg(j, 0)
            self.draw_leg(j, 1)
            if self.robe:
                self.draw_robe(j)
            self.draw_torso(j)
            self.draw_belt(j)
            self.draw_arm(j, "b")
            c(self.draw_headgear_back)
            self.draw_head(j)
            c(self.draw_headgear)
            self.draw_cape(j)
            c(self.draw_offhand)
        else:
            self.draw_cape(j)
            self.draw_arm(j, "b")
            self.draw_leg(j, 0)
            self.draw_leg(j, 1)
            if self.robe:
                self.draw_robe(j)
            self.draw_torso(j)
            self.draw_belt(j)
            c(self.draw_offhand)
            c(self.draw_headgear_back)
            self.draw_head(j)
            c(self.draw_headgear)
            c(self.draw_extra_front)
            self.draw_arm(j, "f")
            c(self.draw_weapon)
        img = self.R.to_image()
        return img

    def draw_offhand_back_pre(self, j):
        pass

    def draw_headgear_back(self, j):
        pass

    def _call(self, fn, j):
        fn(j)
        self._ground = False

    # -- sheet --------------------------------------------------------------
    def frames(self):
        out = [idle_pose(0), idle_pose(1)]
        out += [walk_pose(i) for i in range(6)]
        out += [attack_pose(i, self.attack_style) for i in range(4)]
        out += [death_pose(i) for i in range(4)]
        return out

    def sheet(self):
        sheet = Image.new("RGBA", (self.fw * COLS, self.fh * ROWS), (0, 0, 0, 0))
        for row, back in enumerate((False, True)):
            for col, pose in enumerate(self.frames()):
                img = self.render(pose, back)
                fr = Image.new("RGBA", (self.fw, self.fh), (0, 0, 0, 0))
                rx, ry = self.shadow_r
                if col >= DEATH:
                    rx, ry = rx * (1 + 0.5 * pose.squash), ry * (1 + 0.3 * pose.squash)
                sx = self.pivot[0] + 1 + (pose.shift[0] * self.s * 0.9 if col >= DEATH else 0)
                fr.alpha_composite(shadow_ellipse(self.fw, self.fh, sx, self.pivot[1] + 0.5,
                                                  rx * self.s, ry * self.s))
                fr.alpha_composite(img)
                if col >= DEATH and col == COLS - 1:
                    pass
                sheet.alpha_composite(fr, (col * self.fw, row * self.fh))
        return sheet


# ---------------------------------------------------------------------------
# Weapons and shields (shared by unit types)
# ---------------------------------------------------------------------------
def sword(h, j, length=11.0, blade="steel", hilt="gold", width=1.6):
    a = h.weapon_angle(j)
    hand = j["hand_f"]
    if h.pose.drop:
        h._ground = True
        hand, a = (3.0, -1.0), 95
    tip = add(hand, ang(a, length))
    pommel = add(hand, ang(a, -2.2))
    guard_a = add(hand, ang(a + 90, 2.4))
    guard_b = add(hand, ang(a - 90, 2.4))
    h.ln(pommel, hand, h.m("leather_dark"), width=1.2)
    h.ln(add(hand, ang(a, 1.2)), tip, h.m(blade), width=width, normal=(-0.5, -0.6, 0.6))
    h.ln(add(hand, ang(a, 1.6)), add(hand, ang(a, length - 1.5)), h.m(blade, "glow"), width=0.6)
    h.ln(guard_a, guard_b, h.m(hilt), width=1.1, normal=(-0.3, -0.7, 0.6))
    h.dot(pommel, h.m(hilt))
    if h.pose.fx >= 0.9 and not h.pose.dead:
        trail(h, hand, a, length)


def trail(h, hand, a, length):
    """Motion arc behind a swing (pale, unlit)."""
    m = h.m(ramp("#c8d0d0", "#f0f4f0"), "glow")
    for k in range(3):
        aa = a + 18 + k * 14
        p0 = add(hand, ang(aa, length * 0.75))
        p1 = add(hand, ang(aa, length + 0.5))
        h.ln(p0, p1, m, width=0.6)


def axe(h, j, length=10.0, head="steel", double=False):
    a = h.weapon_angle(j)
    hand = j["hand_f"]
    if h.pose.drop:
        h._ground = True
        hand, a = (3.0, -1.0), 95
    top = add(hand, ang(a, length))
    h.ln(add(hand, ang(a, -2.0)), top, h.m("wood"), width=1.4)
    # blade on the "forward" side of the haft
    perp = a + 90
    b0 = add(top, ang(a, -0.5))
    b1 = add(top, ang(a, -4.2))
    tip0 = add(b0, ang(perp, 4.2))
    tip1 = add(b1, ang(perp, 4.0))
    h.poly([b0, add(b0, ang(perp, 1.2)), add(tip0, ang(a, 1.0)), add(tip1, ang(a, -1.0)),
            add(b1, ang(perp, 1.2)), b1], h.m(head), normal=(-0.4, -0.5, 0.75))
    h.ln(add(tip0, ang(a, 0.8)), add(tip1, ang(a, -0.8)), h.m(head, "glow"), width=0.7)
    if double:
        h.poly([b0, add(tip0, ang(perp + 180 - 2 * 0, 0) if False else add(b0, ang(perp - 180, 3.6))),
                add(b1, ang(perp - 180, 3.4)), b1], h.m(head), normal=(-0.4, -0.5, 0.75))
    if h.pose.fx >= 0.9 and not h.pose.dead:
        trail(h, hand, a, length)


def club(h, j, length=9.0):
    a = h.weapon_angle(j)
    hand = j["hand_f"]
    if h.pose.drop:
        h._ground = True
        hand, a = (3.0, -1.0), 95
    tip = add(hand, ang(a, length))
    h.cap(add(hand, ang(a, -1.5)), tip, 0.9, 1.9, h.m("wood"))
    for k in (0.6, 0.85):
        p = add(hand, ang(a, length * k))
        h.dot(add(p, ang(a + 90, 1.6)), h.m("iron"))
        h.dot(add(p, ang(a - 90, 1.6)), h.m("iron"))
    if h.pose.fx >= 0.9 and not h.pose.dead:
        trail(h, hand, a, length)


def staff(h, j, length=24.0, top_fn=None, wood="wood"):
    """Long staff held upright in the weapon hand."""
    hand = j["hand_f"]
    a = h.pose.weapon if h.pose.weapon is not None else 180 - (j["fore_f"] - 10) * 0.15
    if h.pose.drop:
        h._ground = True
        hand, a = (4.0, -1.0), 97
    top = add(hand, ang(a, length * 0.7))
    bottom = add(hand, ang(a, -length * 0.3))
    h.ln(bottom, top, h.m(wood), width=1.5, normal=(-0.6, -0.2, 0.7))
    if top_fn:
        top_fn(h, top, a)
    return top


def round_shield(h, j, r=5.0, field="burgundy", rim="iron", boss="gold", emblem=None):
    hand = j["hand_b"]
    c = (hand[0] - 0.8, hand[1] - 1.2)
    ry = r
    if h.pose.drop:
        h._ground = True
        c = (-9.0, -1.5)
        ry = r * 0.5
    h.ell(c, r * 0.78, ry, h.m(rim), bulge=0.5)
    if h.back and not h.pose.drop:
        # the back of the shield: planks and a leather strap
        h.ell(c, r * 0.78 - 0.9, ry - 0.9, h.m("wood"), bulge=0.4)
        h.ln((c[0] - r * 0.5, c[1] - 1), (c[0] + r * 0.5, c[1] + 1), h.m("leather_dark"), width=1.2)
        return
    h.ell(c, r * 0.78 - 0.9, ry - 0.9, h.m(field), bulge=0.45)
    if emblem and not h.pose.drop:
        emblem(h, c, r)
    h.ell((c[0] + 0.3, c[1]), 1.3, 1.4 * ry / r, h.m(boss), bulge=1.0)


def kite_shield(h, j, w=5.0, hgt=8.0, field="burgundy", rim="steel", emblem=None):
    hand = j["hand_b"]
    c = (hand[0] - 1.0, hand[1] - 2.0)
    if h.pose.drop:
        h._ground = True
        c = (-9.0, -2.5)
    pts = [(c[0] - w, c[1] - hgt * 0.45), (c[0] + w, c[1] - hgt * 0.45),
           (c[0] + w * 0.85, c[1] + hgt * 0.15), (c[0], c[1] + hgt * 0.6),
           (c[0] - w * 0.85, c[1] + hgt * 0.15)]
    h.poly(pts, h.m(rim), cyl=0.5)
    inner = [((x - c[0]) * 0.8 + c[0], (y - c[1]) * 0.82 + c[1] - 0.2) for x, y in pts]
    h.poly(inner, h.m(field), cyl=0.5)
    if emblem:
        emblem(h, c, w)


def save_sheet(h, path):
    from ac_kit import save
    return save(h.sheet(), path)


# ---------------------------------------------------------------------------
# Quadruped (wolves, boars) and golem rigs
# ---------------------------------------------------------------------------
class Quadruped:
    """Side-ish 3/4 beast facing screen right (row 0) / away (row 1)."""

    def __init__(self, fw=64, fh=48, pivot=(32, 42), s=1.0):
        self.fw, self.fh, self.pivot, self.s = fw, fh, pivot, s
        self.fur = "fur_ash"
        self.belly = "fur_ash"
        self.shadow_r = (13.0, 3.2)
        self.body_len = 10.0
        self.body_r = (9.5, 5.0)
        self.leg_len = 8.5
        self.head_r = (4.6, 3.8)

    T = Humanoid.T
    cap = Humanoid.cap
    ell = Humanoid.ell
    poly = Humanoid.poly
    ln = Humanoid.ln
    dot = Humanoid.dot
    m = Humanoid.m

    def frames(self):
        out = []
        out.append(Pose(bob=0, legs=[(0, 0)] * 2, fx=0))
        out.append(Pose(bob=0.4, legs=[(0, 0)] * 2, fx=0))
        for i in range(6):
            ph = i / 6 * math.tau
            out.append(Pose(bob=-abs(math.sin(ph)) * 1.2, legs=[(math.sin(ph) * 28, 0)] * 2, fx=0, cape=ph))
        for i in range(4):
            lunge = [-2.0, 0.5, 4.5, 1.5][i]
            out.append(Pose(bob=[0.5, -1.0, -0.5, 0][i], lean=[-10, -4, 12, 4][i], legs=[(0, 0)] * 2,
                            shift=(lunge, 0), fx=[0, 0.3, 1.0, 0.2][i]))
        for i in range(4):
            out.append(Pose(rot=[0, 0, 0, 0][i], dead=True, squash=[0.2, 0.5, 0.85, 1.0][i],
                            legs=[(0, 0)] * 2, fx=i))
        return out

    def render(self, pose, back):
        self.pose = Pose(**{k: v for k, v in pose.__dict__.items()})
        self.pose.rot = 0
        self.back = back
        self.R = Raster(self.fw, self.fh)
        self.draw(pose, back)
        return self.R.to_image()

    def sheet(self):
        return Humanoid.sheet(self)

    def gait(self, pose, k):
        """Leg angle for leg k (0 back-far, 1 back-near, 2 front-far, 3 front-near)."""
        if pose.dead:
            return [40, 55, 60, 75][k] * min(1.0, pose.squash * 1.3)
        base = pose.legs[0][0]
        sign = 1 if k in (0, 3) else -1
        return base * sign


class Beast(Quadruped):
    """Wolf / boar body plan: ellipsoid torso, head, four legs, tail."""

    def draw(self, pose, back):
        s = self.squash = pose.squash if pose.dead else 0.0
        bx, by = (pose.shift[0] if not pose.dead else 0), pose.bob
        L = self.body_len
        rx, ry = self.body_r
        body_y = -self.leg_len - ry * 0.55 + by + s * (self.leg_len * 0.8)
        lean = math.radians(pose.lean if not pose.dead else 0)
        fur, belly = self.m(self.fur), self.m(self.belly)
        hip = (bx - L * 0.5, body_y + 0.5)
        chest = (bx + L * 0.45, body_y - math.sin(lean) * 3)
        legs = []
        for k, (x0, y0) in enumerate((hip, hip, chest, chest)):
            a = self.gait(pose, k)
            dx = -1.2 if k % 2 == 0 else 1.2
            top = (x0 + dx, y0 + ry * 0.3)
            if pose.dead:
                knee = add(top, ang(a + 30, self.leg_len * 0.55))
                foot = add(knee, ang(a + 40, self.leg_len * 0.5))
            else:
                knee = add(top, ang(a, self.leg_len * 0.55))
                foot = add(knee, ang(a - (8 if k < 2 else -8), self.leg_len * 0.5))
                if foot[1] > -0.3:
                    foot = (foot[0], -0.3)
            legs.append((top, knee, foot, k))
        far = [l for l in legs if l[3] in (0, 2)]
        near = [l for l in legs if l[3] in (1, 3)]
        dark = self.m(self.fur_dark) if getattr(self, "fur_dark", None) else fur
        for top, knee, foot, k in far:
            self.cap(top, knee, 1.9, 1.4, dark, bias=-0.12)
            self.cap(knee, foot, 1.3, 1.1, dark, bias=-0.12)
            self.ell(foot, 1.5, 0.9, self.m(self.hoof) if getattr(self, "hoof", None) else dark, bias=-0.1)
        self.draw_tail(hip, pose, back)
        # torso
        self.ell((bx, body_y), rx, ry, fur, tilt=-lean * 0.5)
        self.ell((bx + 1.5, body_y + ry * 0.45), rx * 0.75, ry * 0.45, belly, bulge=0.6, bias=-0.05)
        self.draw_back_detail(bx, body_y, pose)
        for top, knee, foot, k in near:
            self.cap(top, knee, 2.1, 1.5, fur)
            self.cap(knee, foot, 1.4, 1.2, fur)
            self.ell(foot, 1.6, 1.0, self.m(self.hoof) if getattr(self, "hoof", None) else fur)
        head_c = add(chest, (self.head_off[0], self.head_off[1] - math.sin(lean) * 3))
        if pose.dead:
            head_c = (head_c[0] + 1.5, -self.head_r[1] * 0.9 - 0.5 + (1 - s) * (head_c[1] + self.head_r[1]))
        self.draw_head(head_c, pose, back)

    def draw_tail(self, hip, pose, back):
        pass

    def draw_back_detail(self, bx, by, pose):
        pass


class Golem:
    """Stone warden: blocky shaded boulders on a humanoid frame."""
    pass
