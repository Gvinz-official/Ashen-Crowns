#!/usr/bin/env python3
"""Interface icons (2x art rework): 32x32 glyphs, shaded from the top-left
and outlined, shown 1:1 on the 32 px command card (the old ones were 16x16
doubled). Commands, hero abilities (on a round coloured seal), items and
resource icons. Run:  python3 tools/art/generate_icons_art.py
"""
import math

from ac_kit import OUT_UI, P, Raster, ramp, rgb, save

S = 32
RED = ramp("#4a0c0c", "#7a1616", "#b02626", "#d84a3a", "#f07a62")
GREEN = ramp("#0e3a14", "#1a5e22", "#2e8a32", "#52b448", "#8ad86a")
BLUE = ramp("#0e1c4a", "#1a3278", "#2a50b0", "#4a7ad8", "#8ab0f0")
PARCH = ramp("#6e5a3a", "#9a845a", "#c4ae80", "#e0cca0", "#f2e4c0")


def icon(fn, seal=None):
    R = Raster(S, S)
    if seal:
        R.ellipse(16, 16, 14.5, 14.5, R.m(seal), bulge=0.5)
        R.ellipse(16, 16, 12.0, 12.0, R.m(seal), bulge=0.25, bias=-0.15)
    fn(R)
    return R.to_image()


def a(deg, r, c=(16, 16)):
    t = math.radians(deg)
    return (c[0] + math.cos(t) * r, c[1] + math.sin(t) * r)


# --- shared glyph parts -------------------------------------------------------
def sword(R, p0=(6, 26), p1=(25, 7), blade="steel", hilt="gold", w=2.6):
    dx, dy = p1[0] - p0[0], p1[1] - p0[1]
    L = math.hypot(dx, dy)
    ux, uy = dx / L, dy / L
    g = (p0[0] + ux * 6, p0[1] + uy * 6)
    R.line(p0, g, R.m("leather_dark"), width=2.2)
    R.ellipse(p0[0], p0[1], 1.8, 1.8, R.m(hilt))
    R.poly([(g[0] - uy * w / 2, g[1] + ux * w / 2), (g[0] + uy * w / 2, g[1] - ux * w / 2),
            (p1[0] - ux * 2 + uy * 0.3, p1[1] - uy * 2), p1], R.m(blade), normal=(-0.4, -0.6, 0.7))
    R.line((g[0] + ux, g[1] + uy), (p1[0] - ux * 3, p1[1] - uy * 3), R.m(blade, "glow"), width=0.8)
    R.line((g[0] - uy * 4.5, g[1] + ux * 4.5), (g[0] + uy * 4.5, g[1] - ux * 4.5), R.m(hilt), width=2.0)


def shield(R, c=(16, 16), w=10, h=13, field=None, rim="steel"):
    field = field or P["burgundy"]
    pts = [(c[0] - w, c[1] - h * 0.55), (c[0] + w, c[1] - h * 0.55), (c[0] + w * 0.9, c[1] + h * 0.15),
           (c[0], c[1] + h * 0.75), (c[0] - w * 0.9, c[1] + h * 0.15)]
    R.poly(pts, R.m(rim), cyl=0.6)
    inner = [((x - c[0]) * 0.78 + c[0], (y - c[1]) * 0.8 + c[1] - 0.4) for x, y in pts]
    R.poly(inner, R.m(field), cyl=0.6)


def arrow(R, p0, p1, mat, w=2.4):
    dx, dy = p1[0] - p0[0], p1[1] - p0[1]
    L = math.hypot(dx, dy)
    ux, uy = dx / L, dy / L
    b = (p1[0] - ux * 5, p1[1] - uy * 5)
    R.line(p0, b, mat, width=w)
    R.poly([p1, (b[0] - uy * 4.5, b[1] + ux * 4.5), (b[0] + uy * 4.5, b[1] - ux * 4.5)], mat)


def sack(R, c=(16, 19), r=8):
    m = R.m(P["linen"])
    R.ellipse(c[0], c[1], r, r * 0.9, m)
    R.ellipse(c[0], c[1] - r * 0.95, r * 0.45, r * 0.35, m)
    R.line((c[0] - r * 0.4, c[1] - r * 0.7), (c[0] + r * 0.4, c[1] - r * 0.7), R.m("leather"), width=1.4)


def flame(R, c=(16, 18), s=1.0):
    e = R.m("ember")
    R.poly([(c[0] - 8 * s, c[1] + 7 * s), (c[0] + 8 * s, c[1] + 7 * s), (c[0] + 7 * s, c[1] - 2 * s),
            (c[0] + 3 * s, c[1] - 5 * s), (c[0] + 2 * s, c[1] - 13 * s), (c[0] - 3 * s, c[1] - 4 * s),
            (c[0] - 6 * s, c[1] - 7 * s), (c[0] - 8 * s, c[1])], e, normal=(0, -0.6, 0.8))
    R.ellipse(c[0], c[1] + 2 * s, 4.5 * s, 5 * s, R.m("ember", "glow"))
    R.ellipse(c[0], c[1] + 3 * s, 2.2 * s, 2.6 * s, R.m(ramp("#fff6d0", "#fffbe8"), "glow"))


def star(R, c, r, mat, points=5, inner=0.45):
    pts = []
    for i in range(points * 2):
        rr = r if i % 2 == 0 else r * inner
        pts.append(a(-90 + i * 180 / points, rr, c))
    R.poly(pts, mat, normal=(-0.3, -0.4, 0.85))


def banner(R, c=(11, 4), w=15, h=17, field="burgundy"):
    R.capsule((c[0], 29), (c[0], c[1]), 1.4, 1.2, R.m("wood"))
    R.ellipse(c[0], c[1] - 1, 2, 2, R.m("gold"))
    R.poly([(c[0] + 1, c[1] + 1), (c[0] + 1 + w, c[1] + 2), (c[0] + w - 1, c[1] + h * 0.55),
            (c[0] + 1 + w, c[1] + h), (c[0] + 1, c[1] + h - 1)], R.m(field), cyl=0.4)
    R.line((c[0] + 1, c[1] + 1.5), (c[0] + 1 + w, c[1] + 2.5), R.m("gold"), width=1.2)


# --- commands -----------------------------------------------------------------
def c_attack(R):
    sword(R)


def c_axe(R):
    R.line((8, 28), (21, 6), R.m("wood"), width=2.6)
    R.poly([(17, 5), (28, 4), (29, 15), (21, 13)], R.m("steel"), normal=(-0.4, -0.5, 0.75))
    R.line((28.2, 5), (28.6, 14), R.m("steel", "glow"), width=1)


def c_back(R):
    m = R.m(PARCH)
    pts = [a(d, 8, (17, 17)) for d in range(90, -181, -15)]
    for p, q in zip(pts, pts[1:]):
        R.line(p, q, m, width=3.0)
    p, q = pts[-2], pts[-1]
    dx, dy = q[0] - p[0], q[1] - p[1]
    L = math.hypot(dx, dy)
    ux, uy = dx / L, dy / L
    tip = (q[0] + ux * 5, q[1] + uy * 5)
    R.poly([tip, (q[0] - uy * 5, q[1] + ux * 5), (q[0] + uy * 5, q[1] - ux * 5)], m)


def c_banner(R):
    banner(R)
    R.poly([(16, 13), (21, 13), (21, 10), (19.5, 12), (18.5, 9), (17.5, 12), (16, 10)], R.m("gold"))


def c_build(R):
    R.line((9, 28), (20, 11), R.m("wood"), width=2.8)
    R.poly([(12, 9), (24, 3), (28, 10), (16, 15)], R.m("iron"), normal=(-0.4, -0.6, 0.7))
    R.line((13, 9.5), (24, 4), R.m("iron", "glow"), width=1)


def c_cancel(R):
    m = R.m(RED)
    R.line((7, 7), (25, 25), m, width=4.4)
    R.line((25, 7), (7, 25), m, width=4.4)


def c_cart(R):
    R.poly([(4, 10), (28, 10), (25, 21), (7, 21)], R.m("wood"), cyl=0.3)
    R.line((4, 10), (28, 10), R.m("wood_pale"), width=1.5)
    for x in (10, 22):
        R.ellipse(x, 24, 4.2, 4.2, R.m("iron"), bulge=0.4)
        R.ellipse(x, 24, 1.4, 1.4, R.m("wood_pale"))
    R.ellipse(16, 9, 9, 3, R.m("gold"), bulge=0.8)


def crown(R, c=(16, 18), s=1.0, gem="burgundy"):
    g = R.m("gold")
    R.poly([(c[0] - 12 * s, c[1] + 6 * s), (c[0] + 12 * s, c[1] + 6 * s), (c[0] + 12 * s, c[1] - 8 * s),
            (c[0] + 6 * s, c[1] - 1 * s), (c[0], c[1] - 11 * s), (c[0] - 6 * s, c[1] - 1 * s),
            (c[0] - 12 * s, c[1] - 8 * s)], g, cyl=0.6)
    R.rect(c[0] - 12 * s, c[1] + 3 * s, c[0] + 12 * s, c[1] + 7 * s, g, normal=(0, 0.2, 1))
    for dx in (-7, 0, 7):
        R.ellipse(c[0] + dx * s, c[1] + 5 * s, 1.6 * s, 1.4 * s, R.m(gem))
    for dx, dy in ((-12, -8), (0, -11), (12, -8)):
        R.ellipse(c[0] + dx * s, c[1] + dy * s, 1.6 * s, 1.6 * s, R.m("gold", "glow"))


def c_crown(R):
    crown(R)


def c_gather(R):
    R.line((6, 28), (20, 8), R.m("wood"), width=2.4)
    pts = [a(d, 11, (19, 15)) for d in range(200, 340, 15)]
    for p, q in zip(pts, pts[1:]):
        R.line(p, q, R.m("steel"), width=2.4, normal=(-0.3, -0.7, 0.6))
    R.ellipse(24, 24, 6, 5, R.m(P["linen"]))
    R.ellipse(24, 20, 2.6, 1.8, R.m("gold"))


def c_helmet(R):
    st = R.m("steel")
    R.ellipse(16, 15, 11, 11, st)
    R.rect(5, 15, 27, 26, st, normal=(0, 0.1, 1))
    R.rect(5, 15, 27, 26, st, normal=(0, 0.1, 1))
    R.rect(8, 16, 24, 18.5, R.m("eye_dark", "glow"))
    R.rect(14.8, 16, 17.2, 25, st, normal=(-0.6, 0, 0.7))
    R.line((16, 4), (16, 15), R.m("gold"), width=1.6)


def c_hold(R):
    shield(R, field=ramp("#4a3412", "#7a5a22", "#a8822e", "#d2aa48", "#f0d27a"))
    R.line((10, 29), (22, 29), R.m(GREEN), width=2)


def c_lantern(R):
    R.line((16, 2), (16, 6), R.m("iron"), width=1.6)
    R.ellipse(16, 7, 4, 2, R.m("iron"), bulge=0.5)
    R.rect(10, 9, 22, 25, R.m("iron"))
    R.rect(12, 11, 20, 23, R.m(P["holy"], "glow"))
    R.ellipse(16, 18, 2, 3, R.m(ramp("#fff6d0", "#ffffff"), "glow"))
    R.rect(9, 25, 23, 27, R.m("iron"))


def c_learn(R):
    R.poly([(4, 8), (15.5, 10), (15.5, 26), (4, 24)], R.m(PARCH), normal=(-0.3, 0, 1))
    R.poly([(16.5, 10), (28, 8), (28, 24), (16.5, 26)], R.m(PARCH), normal=(0.3, 0, 1), bias=-0.1)
    for y in (13, 16, 19):
        R.line((6, y), (13.5, y + 0.5), R.m("leather", "glow"), width=1)
        R.line((18.5, y + 0.5), (26, y), R.m("leather", "glow"), width=1)
    g = R.m(GREEN)
    R.rect(21, 18, 31, 22, g)
    R.rect(24, 15, 28, 25, g)


def c_mail(R):
    st = R.m("steel")
    R.poly([(8, 5), (24, 5), (28, 12), (24, 13), (24, 27), (8, 27), (8, 13), (4, 12)], st, cyl=0.8)
    dark = R.m("dark_steel", "glow")
    for y in range(8, 27, 3):
        for x in range(8 + (y // 3) % 2 * 1, 24, 3):
            R.dot(x, y, dark)


def c_move(R):
    b = R.m("leather")
    R.poly([(5, 6), (13, 6), (13, 20), (22, 22), (22, 28), (5, 28)], b, cyl=0.6)
    R.rect(4, 4, 14, 8, R.m("leather_dark"))
    arrow(R, (18, 18), (28, 6), R.m(GREEN), w=2.6)


def c_return(R):
    sack(R, (12, 20), 8)
    arrow(R, (19, 21), (29, 9), R.m(GREEN), w=2.6)


def c_stop(R):
    R.ellipse(16, 16, 13, 13, R.m(RED), bulge=0.7)
    R.rect(7, 13.5, 25, 18.5, R.m(ramp("#c8c0b0", "#f8f4ec"), "glow"))


# --- abilities (on a coloured seal) -------------------------------------------
SEAL_EMBER = ramp("#2a0e08", "#4a1a0e", "#6e2a14", "#8a3a1a")
SEAL_GOLD = ramp("#2e220e", "#4a3818", "#6a5224", "#8a6c34")
SEAL_BLUE = ramp("#0e1626", "#18243e", "#24365a", "#344a76")
SEAL_GREEN = ramp("#0e1e10", "#18301a", "#244a26", "#346036")
SEAL_ASH = ramp("#141212", "#221e1d", "#332d2b", "#463e3b")


def ab_ash_flame(R):
    flame(R, (16, 18), 1.0)


def ab_banner_aura(R):
    banner(R, (10, 5), 14, 15)
    m = R.m(P["holy"], "glow")
    for d in range(0, 360, 45):
        R.dot(*a(d, 13), m)


def ab_battle_cry(R):
    horn = R.m("tusk")
    R.poly([(5, 12), (8, 10), (22, 16), (24, 23), (19, 24), (7, 15)], horn, cyl=0.5)
    R.ellipse(22, 20, 4, 5, R.m("bronze"), bulge=0.6)
    m = R.m(P["holy"], "glow")
    for k in range(3):
        pts = [a(d, 5 + k * 3.2, (24, 20)) for d in range(-60, 61, 30)]
        for p, q in zip(pts, pts[1:]):
            R.line(p, q, m, width=1)


def ab_crushing_blow(R):
    R.line((6, 27), (18, 13), R.m("wood"), width=2.6)
    R.poly([(13, 8), (22, 4), (27, 13), (18, 17)], R.m("dark_steel"), normal=(-0.4, -0.6, 0.7))
    sp = R.m(P["holy"], "glow")
    for d in (200, 240, 280, 160):
        R.line(a(d, 4, (24, 24)), a(d, 8, (24, 24)), sp, width=1.2)
    star(R, (24, 24), 4, sp, 4, 0.35)


def ab_dawn_aura(R):
    R.ellipse(16, 21, 9, 9, R.m(P["holy"]), bulge=0.7)
    R.rect(3, 21, 29, 30, R.m(BLUE))
    m = R.m(P["holy"], "glow")
    for d in range(195, 346, 25):
        R.line(a(d, 11, (16, 21)), a(d, 15, (16, 21)), m, width=1.4)
    R.line((5, 23), (27, 23), R.m(ramp("#8ab0f0", "#c8dcff"), "glow"), width=1)


def ab_dawn_spark(R):
    star(R, (16, 16), 12, R.m(P["holy"]), 4, 0.3)
    R.ellipse(16, 16, 3, 3, R.m(ramp("#fffbe0", "#ffffff"), "glow"))
    star(R, (25, 8), 4, R.m(P["holy"], "glow"), 4, 0.3)


def ab_ember_ward(R):
    shield(R, (16, 16), 10, 13, field=P["robe_ash"], rim="iron")
    flame(R, (16, 17), 0.5)


def ab_fire_chant(R):
    R.ellipse(16, 18, 8, 8, R.m(ramp("#6a6050", "#9a8e76", "#c8bea2", "#e8e0c8")))
    for x in (13, 19):
        R.ellipse(x, 17, 2, 2.2, R.m("ember", "glow"))
    R.rect(13, 22, 19, 24, R.m("eye_dark", "glow"))
    flame(R, (9, 9), 0.4)
    flame(R, (24, 8), 0.45)


def ab_fire_rain(R):
    e = R.m("ember")
    g = R.m("ember", "glow")
    for (x, y) in ((9, 6), (17, 9), (24, 5), (12, 17), (21, 18)):
        R.line((x + 4, y - 5), (x, y + 3), e, width=1.6)
        R.ellipse(x, y + 3, 2, 2, g)


def ab_healing_light(R):
    g = R.m(GREEN)
    R.rect(12, 5, 20, 27, g)
    R.rect(5, 12, 27, 20, g)
    R.rect(14, 7, 16, 25, R.m(GREEN, "glow"))


def ab_last_stand(R):
    shield(R, (16, 16), 10, 13, field=P["burgundy"], rim="gold")
    sword(R, (10, 25), (22, 7), w=2.0)


def ab_starfall(R):
    m = R.m(P["holy"])
    for (x, y, r) in ((10, 9, 5), (22, 15, 6), (12, 23, 4)):
        R.line((x + r + 5, y - r - 4), (x + 1, y - 1), R.m(P["holy"], "glow"), width=1)
        star(R, (x, y), r, m)


# --- items ----------------------------------------------------------------------
def it_amulet_life(R):
    pts = [a(d, 10, (16, 12)) for d in range(200, 341, 20)]
    for p, q in zip(pts, pts[1:]):
        R.line(p, q, R.m("gold"), width=1.2)
    R.ellipse(16, 21, 6.5, 7, R.m("gold"), bulge=0.6)
    R.ellipse(16, 21, 4.2, 4.8, R.m(GREEN))
    R.dot(14.5, 19, R.m(GREEN, "glow"))


def potion(R, liquid):
    glass = R.m(ramp("#3a4248", "#5a6a72", "#8aa0a8", "#c8dce0"))
    R.rect(13, 4, 19, 8, R.m("wood"))
    R.rect(14, 8, 18, 13, glass)
    R.ellipse(16, 21, 9, 9, glass, bulge=0.8)
    R.ellipse(16, 23, 7.5, 6.5, R.m(liquid))
    R.erase_where(lambda x, y: False)
    R.ellipse(12.5, 17.5, 1.6, 2.6, R.m(ramp("#e8f4f4", "#ffffff"), "glow"))


def it_potion_health(R):
    potion(R, RED)


def it_potion_mana(R):
    potion(R, BLUE)


def it_ring_clarity(R):
    g = R.m("gold")
    R.ellipse(16, 19, 10, 9, g, bulge=0.7)
    R.ellipse(16, 20, 6.5, 5.5, R.m("eye_dark", "glow"))
    R.erase_where(lambda x, y: ((x - 16) / 6.5) ** 2 + ((y - 20) / 5.5) ** 2 < 1)
    R.ellipse(16, 9, 4.5, 4, R.m(BLUE))
    R.dot(14.5, 7.5, R.m(BLUE, "glow"))


def it_scroll_home(R):
    R.rect(7, 7, 25, 25, R.m(PARCH), normal=(-0.2, -0.2, 1))
    R.capsule((5, 7), (27, 7), 2.6, 2.6, R.m(PARCH))
    R.capsule((5, 25), (27, 25), 2.6, 2.6, R.m(PARCH))
    R.poly([(16, 10), (22, 15), (20, 15), (20, 21), (12, 21), (12, 15), (10, 15)], R.m(P["burgundy"]))
    R.ellipse(22, 22, 2.5, 2.5, R.m(RED))


def it_shield_guard(R):
    shield(R, (16, 16), 11, 14, field=BLUE, rim="steel")
    R.line((16, 9), (16, 22), R.m("gold"), width=2)
    R.line((11, 13), (21, 13), R.m("gold"), width=2)


def it_sword_steel(R):
    sword(R, (6, 26), (26, 6), w=3.0)


# --- resources ----------------------------------------------------------------
def r_gold(R):
    g = R.m(ramp("#5a3a10", "#7a5418", "#b8862c", "#e2b84a", "#fbe08a", "#fff6cf"))
    for (x, y, rx) in ((10, 21, 7), (21, 22, 7), (15.5, 14, 6.5)):
        R.ellipse(x, y, rx, rx * 0.72, g)
    R.dot(13, 11, R.m("gold", "glow"))


def r_wood(R):
    w = R.m("wood")
    for (y, x0, x1) in ((22, 4, 25), (15, 6, 27), (22, 9, 30)):
        R.capsule((x0, y), (x1, y - 2), 4, 4, w)
    end = R.m("wood_pale")
    for (x, y) in ((4, 22), (6, 15), (9, 22)):
        R.ellipse(x, y, 3.2, 3.6, end, bulge=0.3)
        R.dot(x, y, R.m("wood", "glow"))


def r_food(R):
    b = R.m(ramp("#5a3414", "#8a5422", "#b87a36", "#d8a050", "#f0c878"))
    R.ellipse(16, 18, 12, 8, b)
    for x in (10, 16, 22):
        R.line((x - 2, 14), (x + 2, 18), R.m(ramp("#6a3c18", "#8a5422"), "glow"), width=1.2)
    R.line((24, 4), (26, 13), R.m(ramp("#6a5a22", "#a89040", "#e0c860")), width=1.4)
    for k in range(4):
        R.ellipse(25 - k * 0.5 + (1.5 if k % 2 else -1.5), 6 + k * 2, 1.6, 1.0, R.m(ramp("#8a6a1a", "#e3c55a", "#fff0a0")))


COMMANDS = {k[2:]: v for k, v in globals().items() if k.startswith("c_")}
ABILITIES = {
    "ash_flame": (ab_ash_flame, SEAL_EMBER), "banner_aura": (ab_banner_aura, SEAL_GOLD),
    "battle_cry": (ab_battle_cry, SEAL_GOLD), "crushing_blow": (ab_crushing_blow, SEAL_ASH),
    "dawn_aura": (ab_dawn_aura, SEAL_BLUE), "dawn_spark": (ab_dawn_spark, SEAL_BLUE),
    "ember_ward": (ab_ember_ward, SEAL_EMBER), "fire_chant": (ab_fire_chant, SEAL_EMBER),
    "fire_rain": (ab_fire_rain, SEAL_ASH), "healing_light": (ab_healing_light, SEAL_GREEN),
    "last_stand": (ab_last_stand, SEAL_GOLD), "starfall": (ab_starfall, SEAL_BLUE),
}
ITEMS = {k[3:]: v for k, v in globals().items() if k.startswith("it_")}


def building_icon(name):
    """32x32 menu icon from the finished building sprite: shadow dropped,
    cropped to the opaque body, scaled down smoothly, re-outlined."""
    import numpy as np
    from PIL import Image
    from ac_kit import OUT_BUILD, add_outline
    src = Image.open(OUT_BUILD / f"{name}.png").convert("RGBA")
    arr = np.array(src)
    arr[arr[..., 3] < 255] = 0
    body = Image.fromarray(arr, "RGBA")
    body = body.crop(body.getbbox())
    k = 30.0 / max(body.width, body.height)
    small = body.resize((max(1, round(body.width * k)), max(1, round(body.height * k))), Image.LANCZOS)
    a = np.array(small)
    a[..., 3] = np.where(a[..., 3] >= 128, 255, 0)
    small = add_outline(Image.fromarray(a, "RGBA"), darken=0.35)
    out = Image.new("RGBA", (S, S))
    out.alpha_composite(small, ((S - small.width) // 2, S - small.height - (S - small.height) // 4))
    return out


BUILDING_ICONS = ["town_hall", "watch_tower", "warehouse", "house", "academy", "barracks", "altar", "merchant_stall",
                  "ashen_temple", "ashen_cell", "fire_sanctum"]


def main():
    for name, fn in COMMANDS.items():
        save(icon(fn), OUT_UI / "commands" / f"{name}.png")
    for name, (fn, seal) in ABILITIES.items():
        save(icon(fn, seal), OUT_UI / "abilities" / f"{name}.png")
    for name, fn in ITEMS.items():
        save(icon(fn), OUT_UI / "items" / f"{name}.png")
    for name in BUILDING_ICONS:   # needs generate_buildings_art.py first
        save(building_icon(name), OUT_UI / "buildings" / f"{name}.png")
    save(icon(r_gold), OUT_UI / "icon_gold.png")
    save(icon(r_wood), OUT_UI / "icon_wood.png")
    save(icon(r_food), OUT_UI / "icon_food.png")
    print("icons: %d commands, %d abilities, %d items, 3 resources (32x32)" %
          (len(COMMANDS), len(ABILITIES), len(ITEMS)))


if __name__ == "__main__":
    main()
