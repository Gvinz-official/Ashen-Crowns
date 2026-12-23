#!/usr/bin/env python3
"""Creatures of the creep camps (2x art rework).

- Пепельный волк (ash wolf): soot-grey fur with smouldering cracks, ember eyes.
  Frame 64x48, pivot (32, 42).
- Клыкастый вепрь (tusked boar): bristled brown hide, curved tusks.
  Frame 64x48, pivot (32, 42).
- Каменный страж (stone warden): mossy boulder golem with a glowing rune.
  Frame 64x72, pivot (32, 66).
Same 16x2 layout as the units (ac_rig.py). Run:
    python3 tools/art/generate_creatures_art.py
"""
import math

from ac_kit import OUT_UNITS, P, ramp, save
from ac_rig import Beast, Humanoid, Pose, add, ang

SNOUT = ramp("#4a2e28", "#7a5048", "#a8766a", "#c89488")
RUNE = ramp("#6a4a10", "#a87a20", "#ffd25a", "#fff2b8")


class AshWolf(Beast):
    def __init__(self):
        super().__init__(fw=64, fh=48, pivot=(29, 42), s=1.25)
        self.fur = "fur_ash"
        self.belly = ramp("#3a3534", "#5a5452", "#7a7472", "#9c9590", "#b8b2ac")
        self.fur_dark = ramp("#121010", "#1e1b1a", "#2e2a28", "#454040", "#5e5856")
        self.body_len = 11.0
        self.body_r = (10.5, 4.6)
        self.leg_len = 10.5
        self.head_off = (7.5, -4.0)
        self.shadow_r = (14.0, 3.0)

    def draw_tail(self, hip, pose, back):
        up = 6 if pose.fx else 0
        base = (hip[0] - 7, hip[1] - 1.5)
        mid = add(base, (-4, -1 - up * 0.4 + math.sin(pose.cape) * 0.8))
        tip = add(mid, (-3.5, 1.5 - up * 0.5))
        self.cap(base, mid, 2.0, 1.8, self.m(self.fur))
        self.cap(mid, tip, 1.8, 0.9, self.m(self.fur))
        self.dot(tip, self.m("ember", "glow"))

    def draw_back_detail(self, bx, by, pose):
        em = self.m("ember", "glow")
        for k, (dx, dy) in enumerate(((-5, -3.6), (-3, -4.2), (-0.5, -4.4), (2, -4.0), (4.5, -3.2))):
            self.dot((bx + dx, by + dy), em if k % 2 else self.m("ember"))
        self.ln((bx - 4, by - 2.5), (bx - 1.5, by - 1.0), self.m("ember"), width=0.7)
        self.ln((bx + 1, by - 2.6), (bx + 3.5, by - 1.4), self.m("ember"), width=0.7)
        # ruff of fur on the neck
        self.ell((bx + 7.5, by - 1.0), 4.0, 4.4, self.m(self.fur), bulge=0.8)

    def draw_head(self, c, pose, back):
        fur = self.m(self.fur)
        open_jaw = pose.fx >= 0.9
        tilt = -0.25 if back else 0.0
        self.ell(c, 4.4, 3.6, fur, tilt=tilt)
        # snout
        sn = add(c, (4.2, 1.2 - (1.0 if back else 0)))
        self.cap(add(c, (1.5, 0.6)), sn, 2.4, 1.6, fur)
        self.dot(add(sn, (1.3, -0.4)), self.m("eye_dark", "glow"))
        if open_jaw:
            self.cap(add(c, (1.5, 2.6)), add(sn, (0.5, 3.0)), 1.2, 0.9, self.m(self.fur_dark))
            self.ln(add(c, (2.5, 2.0)), add(sn, (0.3, 2.0)), self.m(ramp("#5a0e0a", "#a0281c", "#d84a2a"), "glow"), width=0.8)
        # ears
        for dx, k in ((-2.0, 0), (0.6, 1)):
            base = add(c, (dx, -2.8))
            self.poly([base, add(base, (2.2, 0.3)), add(base, (0.6, -3.6))], fur)
        if not back:
            self.dot(add(c, (1.8, -0.8)), self.m("ember", "glow"))


class TuskedBoar(Beast):
    def __init__(self):
        super().__init__(fw=64, fh=48, pivot=(29, 42), s=1.25)
        self.fur = "fur_boar"
        self.belly = ramp("#2e1f15", "#45301f", "#5e432c", "#7a5a3c", "#957252")
        self.fur_dark = ramp("#140c08", "#22160f", "#33211a", "#4a3022", "#62412c")
        self.hoof = ramp("#100a08", "#1e1612", "#2e2420")
        self.body_len = 10.0
        self.body_r = (11.5, 6.4)
        self.leg_len = 8.0
        self.head_off = (9.0, 1.0)
        self.shadow_r = (14.5, 3.4)

    def draw_tail(self, hip, pose, back):
        base = (hip[0] - 9.5, hip[1] - 2.5)
        self.ln(base, add(base, (-1.6, 1.5 + math.sin(pose.cape))), self.m(self.fur_dark), width=1.0)

    def draw_back_detail(self, bx, by, pose):
        br = self.m(self.fur_dark)
        for k in range(12):
            x = bx - 8 + k * 1.5
            y = by - 6.0 + abs(x - bx - 1) * 0.12
            self.ln((x, y + 1.5), (x - 0.6, y - 1.6 - (k % 2) * 0.8), br, width=0.9)

    def draw_head(self, c, pose, back):
        fur = self.m(self.fur)
        thrust = 1.0 if pose.fx >= 0.9 else 0.0
        c = add(c, (thrust, thrust))
        self.ell(c, 5.0, 4.6, fur)
        sn = add(c, (5.0, 1.2))
        self.cap(add(c, (2, 0.5)), sn, 3.0, 2.3, fur)
        self.ell(add(sn, (1.0, 0.0)), 1.4, 2.1, self.m(SNOUT), bulge=0.7)
        self.dot(add(sn, (1.4, -0.4)), self.m("eye_dark", "glow"))
        self.dot(add(sn, (1.4, 0.7)), self.m("eye_dark", "glow"))
        ear = add(c, (-1.8, -3.6))
        self.poly([ear, add(ear, (2.4, 0.4)), add(ear, (-0.6, -3.0))], self.m(self.fur_dark))
        tusk = self.m("tusk")
        t0 = add(sn, (-1.2, 2.0))
        self.ln(t0, add(t0, (1.4, -0.4)), tusk, width=1.1)
        self.ln(add(t0, (1.4, -0.4)), add(t0, (2.2, -2.4 - thrust)), tusk, width=0.9)
        if not back:
            self.dot(add(c, (1.2, -1.2)), self.m("eye_dark", "glow"))


class StoneWarden(Humanoid):
    def __init__(self):
        super().__init__(fw=64, fh=72, pivot=(32, 66), s=1.45, attack="swing")
        self.torso = "stone_warm"
        self.shadow_r = (10.0, 3.0)

    def draw_leg(self, j, i):
        st = self.m("stone_warm")
        self.cap(j[f"hip{i}"], j[f"knee{i}"], 2.9, 2.6, st, bias=-0.06 * (1 - i))
        self.cap(j[f"knee{i}"], j[f"foot{i}"], 2.6, 3.0, st, bias=-0.06 * (1 - i))
        f = j[f"foot{i}"]
        self.ell((f[0] + 0.8, f[1] - 0.6), 3.4, 1.8, st, bulge=0.6)

    def draw_torso(self, j):
        st = self.m("stone_warm")
        sh, hip = j["sh"], j["hip"]
        self.ell((hip[0], hip[1] - 1.0), 5.4, 3.6, st)
        self.poly([(sh[0] - 7.4, sh[1] - 1.5), (sh[0] + 7.0, sh[1] - 1.8), (sh[0] + 5.8, hip[1] - 0.5),
                   (hip[0] - 5.6, hip[1] - 0.2)], st, cyl=0.9)
        self.ell((sh[0] - 0.2, sh[1] - 0.8), 7.2, 3.0, st, bulge=0.8)
        crack = self.m(ramp("#1a1612", "#241e1a"), "glow")
        self.ln((sh[0] - 4, sh[1] + 2), (sh[0] - 2, sh[1] + 5), crack, width=0.6)
        self.ln((sh[0] + 3, sh[1] + 6), (sh[0] + 4.5, sh[1] + 8.5), crack, width=0.6)
        moss = self.m("moss")
        for dx, dy, r in ((-5.0, -2.2, 1.6), (-3.2, -2.8, 1.2), (4.5, -2.4, 1.0)):
            self.ell((sh[0] + dx, sh[1] + dy), r * 1.3, r * 0.8, moss, bulge=0.8)
        if not self.back:
            rune = self.m(RUNE, "glow")
            c = (sh[0] + 0.5, sh[1] + 4.2)
            self.ln((c[0] - 1, c[1] - 1.8), (c[0] + 1, c[1] - 1.8), rune, width=0.7)
            self.ln((c[0], c[1] - 1.8), (c[0], c[1] + 1.8), rune, width=0.7)
            self.ln((c[0] - 1.2, c[1] + 0.2), (c[0] + 1.2, c[1] + 0.2), rune, width=0.7)

    def draw_belt(self, j):
        pass

    def draw_arm(self, j, side):
        st = self.m("stone_warm")
        bias = -0.08 if side == "b" else 0.0
        s0, el, hand = j[f"sh_{side}"], j[f"el_{side}"], j[f"hand_{side}"]
        s0 = (s0[0] + (-2.2 if side == "b" else 2.2), s0[1])
        self.ell(s0, 3.2, 2.8, st, bias=bias)
        self.cap(s0, el, 2.4, 2.2, st, bias=bias)
        self.cap(el, hand, 2.2, 2.4, st, bias=bias)
        self.ell(hand, 3.3, 3.0, st, bias=bias)
        if self.pose.fx >= 0.9 and side == "f" and not self.pose.dead:
            dust = self.m(ramp("#6c6156", "#857a6c", "#a09484"))
            for dx in (-4, -2, 3, 5):
                self.ell((hand[0] + dx, -1.2), 1.4, 0.8, dust, bulge=0.5)

    def draw_head(self, j):
        st = self.m("stone_warm")
        h = (j["head"][0], j["head"][1] + 3.0)
        self.poly([(h[0] - 3.6, h[1] - 3.2), (h[0] + 3.4, h[1] - 3.6), (h[0] + 3.8, h[1] + 2.4),
                   (h[0] - 3.4, h[1] + 2.8)], st, cyl=0.7)
        self.ell((h[0], h[1] - 3.2), 3.4, 1.2, st, bulge=0.7)
        if not self.back:
            rune = self.m(RUNE, "glow")
            self.dot((h[0] - 0.6, h[1] - 0.4), rune)
            self.dot((h[0] + 2.0, h[1] - 0.4), rune)

    def draw_weapon(self, j):
        pass


def main():
    save(AshWolf().sheet(), OUT_UNITS / "ash_wolf_sheet.png")
    save(TuskedBoar().sheet(), OUT_UNITS / "tusked_boar_sheet.png")
    save(StoneWarden().sheet(), OUT_UNITS / "stone_warden_sheet.png")
    print("creatures: 3 sheets (64x48, 64x48, 64x72 frames)")


if __name__ == "__main__":
    main()
