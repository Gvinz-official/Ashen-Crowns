#!/usr/bin/env python3
"""Procedural PLACEHOLDER pixel art for Milestone 1: worker, Town Hall,
tree stump, selection ring, move marker, resource icons.

Same rules as generate_placeholder_art.py (top-left light, 64x32 iso grid,
colour outlines). Run:  python3 tools/art/generate_settlement_art.py
"""
import math
import random
from pathlib import Path

from PIL import Image

from generate_placeholder_art import BARK, SHADOW, draw_shadow, new_sprite, rgb, pal

ROOT = Path(__file__).resolve().parents[2]
OUT_UNITS = ROOT / "assets" / "sprites" / "units"
OUT_BUILD = ROOT / "assets" / "sprites" / "buildings"
OUT_ENV = ROOT / "assets" / "sprites" / "environment"
OUT_UI = ROOT / "assets" / "ui"

OUTLINE = rgb("#22170f")

# ==========================================================================
# Worker: sheet of 8 columns x 2 rows, frame 20x24, pivot (10, 22).
# Row 0 = facing towards camera (SE; flip for SW), row 1 = facing away (NE).
# Columns: 0 idle, 1-4 walk, 5-7 chop (raise, swing, strike).
# ==========================================================================
FW, FH = 20, 24
HOOD = pal("#5a1f25", "#7a2b30", "#94393d")
SKIN = pal("#b47f5a", "#e0aa80")
TUNIC = pal("#84693f", "#a88a5a", "#c2a571")
BELT, BUCKLE = rgb("#4a3322"), rgb("#c9a44a")
PANTS = pal("#433a33", "#5a4f45")
BOOT = rgb("#3a2a1e")
HANDLE = rgb("#8a6036")
AXE = pal("#6d7376", "#a7adb0", "#d4d8d8")


class Frame:
    def __init__(self):
        self.px = {}

    def rect(self, x0, y0, x1, y1, c):
        for y in range(y0, y1 + 1):
            for x in range(x0, x1 + 1):
                self.px[(x, y)] = c

    def dot(self, x, y, c):
        self.px[(x, y)] = c

    def line(self, x0, y0, x1, y1, c):
        n = max(abs(x1 - x0), abs(y1 - y0))
        for i in range(n + 1):
            t = i / max(n, 1)
            self.px[(round(x0 + (x1 - x0) * t), round(y0 + (y1 - y0) * t))] = c

    def render(self, img, ox, oy):
        px = img.load()
        # soft ground shadow under feet
        for y in range(FH):
            for x in range(FW):
                if ((x + 0.5 - 11) / 6.0) ** 2 + ((y + 0.5 - 22.5) / 1.8) ** 2 <= 1:
                    px[ox + x, oy + y] = SHADOW
        # colour outline around the silhouette
        for (x, y) in self.px:
            for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                n = (x + dx, y + dy)
                if n not in self.px and 0 <= n[0] < FW and 0 <= n[1] < FH:
                    px[ox + n[0], oy + n[1]] = OUTLINE + (255,)
        for (x, y), c in self.px.items():
            if 0 <= x < FW and 0 <= y < FH:
                px[ox + x, oy + y] = c + (255,)


def draw_worker(back, legs=(0, 0), bob=0, arms="side", swing=0):
    """legs: lift of (left, right) leg in px; arms: side | raise | mid | strike."""
    f = Frame()
    by = bob  # body vertical offset (negative = up)
    # legs + boots
    for i, x0 in enumerate((8, 11)):
        lift = legs[i]
        f.rect(x0, 18 + by, x0 + 1, 20 - lift, PANTS[1] if i == 0 else PANTS[0])
        f.rect(x0, 21 - lift, x0 + 1, 21 - lift, BOOT)
    # tunic body (left side lit)
    f.rect(7, 12 + by, 12, 17 + by, TUNIC[1])
    f.rect(7, 12 + by, 7, 17 + by, TUNIC[2])
    f.rect(12, 12 + by, 12, 17 + by, TUNIC[0])
    f.rect(6, 17 + by, 13, 17 + by, TUNIC[0])
    f.rect(7, 15 + by, 12, 15 + by, BELT)
    if not back:
        f.dot(10, 15 + by, BUCKLE)
    # head + hood
    hy = 5 + by
    f.rect(7, hy, 12, hy + 2, HOOD[1])
    f.rect(8, hy - 1, 11, hy - 1, HOOD[1])
    f.rect(8, hy - 1, 9, hy, HOOD[2])
    f.rect(7, hy + 3, 7, hy + 5, HOOD[0])
    f.rect(12, hy + 3, 12, hy + 5, HOOD[0])
    if back:
        f.rect(8, hy + 3, 11, hy + 5, HOOD[1])
        f.rect(8, hy + 6, 11, hy + 6, HOOD[0])
    else:
        f.rect(8, hy + 3, 11, hy + 5, SKIN[1])
        f.rect(8, hy + 6, 11, hy + 6, SKIN[0])
        f.dot(9, hy + 4, SKIN[0])
        f.dot(11, hy + 4, SKIN[0])
    # arms + axe
    if arms == "side":
        f.rect(6, 12 + by, 6, 14 + by + swing, TUNIC[2])
        f.dot(6, 15 + by + swing, SKIN[1])
        f.rect(13, 12 + by, 13, 14 + by - swing, TUNIC[0])
        f.dot(13, 15 + by - swing, SKIN[0])
        hy2 = 15 + by - swing
        f.line(14, hy2 - 1, 14, hy2 + 4, HANDLE)
        f.rect(15, hy2 + 3, 16, hy2 + 5, AXE[1])
        f.dot(16, hy2 + 5, AXE[2])
        f.dot(15, hy2 + 3, AXE[0])
    elif arms == "raise":
        f.rect(6, 9 + by, 6, 12 + by, TUNIC[2])
        f.rect(13, 9 + by, 13, 12 + by, TUNIC[0])
        f.rect(12, 7 + by, 13, 8 + by, SKIN[1])
        f.line(13, 6 + by, 15, 1 + by, HANDLE)
        f.rect(15, 0 + by, 17, 2 + by, AXE[1])
        f.dot(17, 0 + by, AXE[2])
        f.dot(15, 2 + by, AXE[0])
    elif arms == "mid":
        f.rect(6, 12 + by, 6, 13 + by, TUNIC[2])
        f.rect(13, 11 + by, 14, 11 + by, TUNIC[0])
        f.rect(14, 10 + by, 15, 11 + by, SKIN[1])
        f.line(15, 10 + by, 18, 9 + by, HANDLE)
        f.rect(18, 7 + by, 19, 10 + by, AXE[1])
        f.dot(19, 10 + by, AXE[2])
    elif arms == "strike":
        f.rect(6, 12 + by, 6, 13 + by, TUNIC[2])
        f.rect(13, 12 + by, 14, 14 + by, TUNIC[0])
        f.rect(14, 15 + by, 15, 15 + by, SKIN[1])
        f.line(15, 16 + by, 17, 19 + by, HANDLE)
        f.rect(17, 19 + by, 19, 20 + by, AXE[1])
        f.dot(19, 20 + by, AXE[2])
        f.dot(17, 19 + by, AXE[0])
    return f


def build_worker_sheet():
    sheet = Image.new("RGBA", (FW * 8, FH * 2), (0, 0, 0, 0))
    for row, back in enumerate((False, True)):
        frames = [
            draw_worker(back),
            draw_worker(back, legs=(1, 0), bob=-1, swing=1),
            draw_worker(back, legs=(0, 0), bob=0, swing=0),
            draw_worker(back, legs=(0, 1), bob=-1, swing=-1),
            draw_worker(back, legs=(0, 0), bob=0, swing=0),
            draw_worker(back, arms="raise"),
            draw_worker(back, arms="mid"),
            draw_worker(back, arms="strike", bob=1),
        ]
        for col, fr in enumerate(frames):
            fr.render(sheet, col * FW, row * FH)
    OUT_UNITS.mkdir(parents=True, exist_ok=True)
    sheet.save(OUT_UNITS / "worker_sheet.png")


# ==========================================================================
# Isometric building helper
# P(x, y, z): x/y in cells along the TileMap axes, z in screen pixels up.
# ==========================================================================
class IsoCanvas:
    def __init__(self, w, h, ox, oy):
        self.img = Image.new("RGBA", (w, h), (0, 0, 0, 0))
        self.px = self.img.load()
        self.w, self.h, self.ox, self.oy = w, h, ox, oy

    def P(self, x, y, z=0.0):
        return (self.ox + (x - y) * 32, self.oy + (x + y) * 16 - z)

    def face(self, o, a, b, tex, tri=False):
        """Fill parallelogram o + s*a + t*b (s,t in [0,1]); tex(sx, ty, la, lb)."""
        det = a[0] * b[1] - a[1] * b[0]
        if abs(det) < 1e-9:
            return
        xs = [o[0], o[0] + a[0], o[0] + b[0], o[0] + a[0] + b[0]]
        ys = [o[1], o[1] + a[1], o[1] + b[1], o[1] + a[1] + b[1]]
        la, lb = math.hypot(*a), math.hypot(*b)
        for y in range(max(0, int(min(ys)) - 1), min(self.h, int(max(ys)) + 2)):
            for x in range(max(0, int(min(xs)) - 1), min(self.w, int(max(xs)) + 2)):
                dx, dy = x + 0.5 - o[0], y + 0.5 - o[1]
                s = (dx * b[1] - dy * b[0]) / det
                t = (a[0] * dy - a[1] * dx) / det
                if 0 <= s < 1 and 0 <= t < 1 and (not tri or s + t < 1):
                    c = tex(s * la, t * lb, la, lb)
                    if c is not None:
                        self.px[x, y] = c + (255,)

    def box_faces(self, x0, y0, x1, y1, z0, z1, left_tex, right_tex, top_tex=None):
        # left (front-left) face: plane y = y1, from x0 to x1
        o = self.P(x0, y1, z0)
        a = _sub(self.P(x1, y1, z0), o)
        self.face(o, a, (0, -(z1 - z0)), left_tex)
        # right (front-right) face: plane x = x1, from y1 to y0
        o = self.P(x1, y1, z0)
        a = _sub(self.P(x1, y0, z0), o)
        self.face(o, a, (0, -(z1 - z0)), right_tex)
        if top_tex:
            o = self.P(x0, y0, z1)
            self.face(o, _sub(self.P(x1, y0, z1), o), _sub(self.P(x0, y1, z1), o), top_tex)


def _sub(p, q):
    return (p[0] - q[0], p[1] - q[1])


def flat(c):
    return lambda s, t, la, lb: c


def stone_tex(tones, rng, block=9, row=5):
    shade = {}

    def tex(s, t, la, lb):
        r = int(t) // row
        off = (r % 2) * (block // 2)
        if int(t) % row == row - 1 or (int(s) + off) % block == block - 1:
            return tones[0]
        key = (r, (int(s) + off) // block)
        if key not in shade:
            shade[key] = tones[1 + rng.randrange(len(tones) - 1)]
        return shade[key]
    return tex


def timber_tex(plaster, beam, posts=16, brace=True):
    def tex(s, t, la, lb):
        si, ti = int(s), int(t)
        if ti < 2 or ti >= int(lb) - 2:
            return beam
        if si < 2 or si >= int(la) - 2 or si % posts < 2:
            return beam
        if brace:
            panel = si // posts
            local = si % posts - 2
            h = int(lb) - 4
            if panel % 2 == 0 and abs(local * h / (posts - 2) - (ti - 2)) < 1.2:
                return beam
        return plaster
    return tex


def shingle_tex(tones):
    def tex(s, t, la, lb):
        si, ti = int(s), int(t)
        r = ti // 4
        if ti % 4 == 0:
            return tones[0]
        if (si + (r % 2) * 3) % 6 == 0:
            return tones[1]
        if ti >= int(lb) - 2:          # ridge cap
            return tones[3]
        return tones[2] if (r + si // 6) % 5 else tones[1]
    return tex


def overlay(tex, rects):
    """rects: list of (s0, t0, s1, t1, colour_fn) drawn over a base texture."""
    def f(s, t, la, lb):
        for (s0, t0, s1, t1, cf) in rects:
            if s0 <= s < s1 and t0 <= t < t1:
                c = cf(s - s0, t - t0, s1 - s0, t1 - t0)
                if c is not None:
                    return c
        return tex(s, t, la, lb)
    return f


def window(frame, glass):
    def f(s, t, w, h):
        if s < 1 or s >= w - 1 or t < 1 or t >= h - 1:
            return frame
        if int(s) == int(w // 2):
            return frame
        return glass
    return f


def door(wood, dark, frame, handle):
    def f(s, t, w, h):
        if s < 1 or s >= w - 1 or t >= h - 1:
            return frame
        if t > h - 4 and (s < 2.5 or s > w - 3.5):   # rounded top
            return frame
        if int(s) == int(w - 3) and int(t) == int(h // 2):
            return handle
        return dark if int(s) % 3 == 0 else wood
    return f


def draw_board(c, a, b, color, thickness=2):
    """Pixel line from a to b, `thickness` px tall (barge boards, ridges)."""
    n = int(max(abs(b[0] - a[0]), abs(b[1] - a[1]))) + 1
    for i in range(n + 1):
        t = i / max(n, 1)
        x = int(a[0] + (b[0] - a[0]) * t)
        y = int(a[1] + (b[1] - a[1]) * t)
        for k in range(thickness):
            if 0 <= x < c.w and 0 <= y + k < c.h:
                c.px[x, y + k] = color + (255,)


# Gable roofs over a wall box [x0,x1] x [y0,y1] (wall extents, in cells).
# `eave` is the overhang on the sloped sides, `gable_over` the (small)
# overhang at the gable ends; a dark barge board closes the visible gable
# so no roof edge sticks out past the wall.

def gable_roof_x(c, x0, x1, y0, y1, zt, zr, front_tex, back_tex, gable_tex,
                 board, eave=0.15, gable_over=0.04):
    """Ridge along x. Front plane faces +y (lower-left), gable end on x1."""
    ym = (y0 + y1) / 2
    xa, xb, ya, yb = x0 - gable_over, x1 + gable_over, y0 - eave, y1 + eave
    o = c.P(xa, ya, zt)
    c.face(o, _sub(c.P(xb, ya, zt), o), _sub(c.P(xa, ym, zr), o), back_tex)
    g0 = c.P(x1, yb, zt)
    c.face(g0, _sub(c.P(x1, ya, zt), g0), _sub(c.P(x1, ym, zr), g0), gable_tex, tri=True)
    o = c.P(xa, yb, zt)
    c.face(o, _sub(c.P(xb, yb, zt), o), _sub(c.P(xa, ym, zr), o), front_tex)
    draw_board(c, c.P(xb, yb, zt), c.P(xb, ym, zr), board)
    draw_board(c, c.P(xb, ym, zr), c.P(xb, ya, zt), board)


def gable_roof_y(c, x0, x1, y0, y1, zt, zr, front_tex, back_tex, gable_tex,
                 board, eave=0.15, gable_over=0.04):
    """Ridge along y. Front plane faces +x (lower-right), gable end on y1."""
    xm = (x0 + x1) / 2
    xa, xb, ya, yb = x0 - eave, x1 + eave, y0 - gable_over, y1 + gable_over
    o = c.P(xa, yb, zt)
    c.face(o, _sub(c.P(xa, ya, zt), o), _sub(c.P(xm, yb, zr), o), back_tex)
    g0 = c.P(xa, y1, zt)
    c.face(g0, _sub(c.P(xb, y1, zt), g0), _sub(c.P(xm, y1, zr), g0), gable_tex, tri=True)
    o = c.P(xb, yb, zt)
    c.face(o, _sub(c.P(xb, ya, zt), o), _sub(c.P(xm, yb, zr), o), front_tex)
    draw_board(c, c.P(xa, yb, zt), c.P(xm, yb, zr), board)
    draw_board(c, c.P(xm, yb, zr), c.P(xb, yb, zt), board)


def wall_shadow(c, x1, y0, y1, depth=0.32):
    """Ground shadow cast to the +x side, starting right at the wall x1."""
    for y in range(c.h):
        for x in range(c.w):
            if c.px[x, y][3] != 0:
                continue
            sx, sy = x + 0.5 - c.ox, y + 0.5 - c.oy
            gx = (sx / 32 + sy / 16) / 2
            gy = (sy / 16 - sx / 32) / 2
            # slanted far edge: longer shadow towards +y (light from top-left)
            if x1 <= gx < x1 + depth * (0.6 + 0.4 * (gy - y0) / max(y1 - y0, 0.01)) and y0 <= gy < y1:
                c.px[x, y] = SHADOW


STONE_L = pal("#5f5b54", "#9a958a", "#8b867b", "#a8a396")
STONE_R = pal("#47443f", "#77736a", "#6c685f", "#827e74")
PLASTER_L, PLASTER_R = rgb("#d8c9a3"), rgb("#b09f7c")
BEAM_L, BEAM_R = rgb("#5a3d26"), rgb("#432d1c")
ROOF_F = pal("#2e2422", "#46362f", "#5b4540", "#7a5f55")
ROOF_B = pal("#251c1a", "#3a2c27", "#4a3733", "#5e4840")
GLASS = rgb("#2a2420")
BURGUNDY = pal("#4e1a20", "#6e2430", "#8a3240")
GOLD = pal("#8a6a2e", "#c9a44a", "#e8cc78")


def build_town_hall():
    rng = random.Random(77)
    W, H, OX, OY = 212, 196, 104, 92
    c = IsoCanvas(W, H, OX, OY)
    # stone platform
    c.box_faces(0.12, 0.12, 2.88, 2.88, 0, 4, flat(STONE_L[0]), flat(STONE_R[0]),
                stone_tex(pal("#77736a", "#b3ae9f", "#a7a294", "#bdb8a9"), rng, block=12, row=6))
    # ground floor (stone) with door and steps on the front-left face
    gf_l = overlay(stone_tex(STONE_L, rng), [
        (29, 0, 39, 16, door(rgb("#6b4a2c"), rgb("#4f3420"), STONE_L[0], GOLD[2])),
        (10, 9, 15, 15, window(STONE_L[0], GLASS)),
        (53, 9, 58, 15, window(STONE_L[0], GLASS)),
    ])
    gf_r = overlay(stone_tex(STONE_R, rng), [
        (14, 9, 19, 15, window(STONE_R[0], GLASS)),
        (48, 9, 53, 15, window(STONE_R[0], GLASS)),
    ])
    c.box_faces(0.45, 0.45, 2.55, 2.55, 4, 28, gf_l, gf_r)
    # steps in front of the door
    c.box_faces(1.25, 2.55, 1.75, 2.85, 0, 3, flat(STONE_L[3]), flat(STONE_R[1]),
                flat(rgb("#c2bdae")))
    # upper floor: plaster + timber, slight overhang
    uf_l = overlay(timber_tex(PLASTER_L, BEAM_L), [
        (12, 6, 19, 15, window(BEAM_L, GLASS)), (31, 6, 38, 15, window(BEAM_L, GLASS)),
        (50, 6, 57, 15, window(BEAM_L, GLASS)),
    ])
    uf_r = overlay(timber_tex(PLASTER_R, BEAM_R), [
        (20, 6, 27, 15, window(BEAM_R, GLASS)), (46, 6, 53, 15, window(BEAM_R, GLASS)),
    ])
    c.box_faces(0.38, 0.38, 2.62, 2.62, 28, 50, uf_l, uf_r)
    # gable roof, ridge along x; gable end on the right wall (x = 2.62)
    zt, zr, ym = 50, 88, 1.5
    gable = timber_tex(PLASTER_R, BEAM_R, posts=14, brace=False)
    gable_roof_x(c, 0.38, 2.62, 0.38, 2.62, zt, zr, shingle_tex(ROOF_F), shingle_tex(ROOF_B),
                 lambda s, t, la, lb: BEAM_R if t < 2 else gable(s, t, la, lb),
                 ROOF_F[0], eave=0.16)
    x1 = 2.62
    # chimney on the front roof plane
    cx0, cy0 = 0.75, 1.62
    c.box_faces(cx0, cy0, cx0 + 0.28, cy0 + 0.28, 74, 98, stone_tex(STONE_L, rng, 5, 4),
                stone_tex(STONE_R, rng, 5, 4), flat(rgb("#2a2624")))
    # banner pole at the gable end + Esterval banner
    top = c.P(x1 - 0.06, ym, zr)
    px = c.px
    tx, ty = int(top[0]), int(top[1])
    for y in range(ty - 26, ty + 1):
        px[tx, y] = BEAM_R + (255,)
    px[tx, ty - 27] = GOLD[2] + (255,)
    for y in range(ty - 25, ty - 11):
        for x in range(tx + 1, tx + 11):
            wave = 1 if (x - tx) in (4, 5, 6) else 0
            yy = y + wave
            if y == ty - 25 or x == tx + 10:
                col = GOLD[1]
            elif (x - tx) % 3 == 0:
                col = BURGUNDY[0]
            else:
                col = BURGUNDY[1] if x < tx + 6 else BURGUNDY[0]
            px[x, yy] = col + (255,)
    # tiny gold crown emblem on the banner
    for (dx, dy) in [(4, -20), (6, -20), (8, -20), (4, -19), (5, -19), (6, -19), (7, -19), (8, -19),
                     (4, -18), (5, -18), (6, -18), (7, -18), (8, -18)]:
        px[tx + dx, ty + dy + (1 if dx in (4, 5, 6) else 0)] = GOLD[2] + (255,)
    # notched banner bottom
    for x in range(tx + 1, tx + 11):
        if (x - tx) % 4 == 2:
            px[x, ty - 11 + (1 if (x - tx) in (4, 5, 6) else 0)] = (0, 0, 0, 0)
    _drop_shadow(c, 2.88, 0.12, 2.88)
    OUT_BUILD.mkdir(parents=True, exist_ok=True)
    c.img.save(OUT_BUILD / "town_hall.png")
    return c.img.size, (OX, OY + 48)


def _drop_shadow(c, x1, y0, y1):
    """Short shadow on the ground to the right of the building footprint."""
    shadow = SHADOW
    for y in range(c.h):
        for x in range(c.w):
            if c.px[x, y][3] != 0:
                continue
            # inverse projection to ground (z = 0)
            sx, sy = x + 0.5 - c.ox, y + 0.5 - c.oy
            gx = (sx / 32 + sy / 16) / 2
            gy = (sy / 16 - sx / 32) / 2
            if x1 <= gx < x1 + 0.35 and y0 + 0.15 <= gy < y1 - 0.05:
                c.px[x, y] = shadow


# ==========================================================================
# Small sprites
# ==========================================================================
def build_stump():
    img, px = new_sprite(22, 14)
    bx, by = 11, 10
    draw_shadow(px, 22, 14, bx + 2, by, 8, 2.5)
    for y in range(5, 11):
        for x in range(7, 15):
            idx = 3 if x < 9 else 2 if x < 12 else 1
            if x == 14:
                idx = 0
            px[x, y] = BARK[idx] + (255,)
    ring = pal("#b48a5a", "#d0a870", "#8a6640")
    for y in range(3, 7):
        for x in range(7, 15):
            if ((x + 0.5 - 11) / 4) ** 2 + ((y + 0.5 - 5) / 2) ** 2 <= 1:
                d = math.hypot((x + 0.5 - 11) / 4, (y + 0.5 - 5) / 2)
                px[x, y] = (ring[1] if d < 0.45 else ring[0] if d < 0.8 else ring[2]) + (255,)
    px[6, 10] = BARK[1] + (255,)
    px[15, 10] = BARK[0] + (255,)
    img.save(OUT_ENV / "tree_stump.png")
    return img.size, (bx, by)


def build_selection_ring():
    img, px = new_sprite(24, 12)
    gold, dark = GOLD[2], GOLD[0]
    for y in range(12):
        for x in range(24):
            d = ((x + 0.5 - 12) / 11) ** 2 + ((y + 0.5 - 6) / 5) ** 2
            if 0.72 <= d <= 1.0:
                px[x, y] = (gold if y < 7 else dark) + (255,)
    img.save(OUT_UI / "selection_ring.png")


def build_move_marker():
    img, px = new_sprite(16, 8)
    c = rgb("#d8e89a")
    for y in range(8):
        for x in range(16):
            e = abs(x + 0.5 - 8) / 8 + abs(y + 0.5 - 4) / 4
            if 0.75 <= e <= 1.0:
                px[x, y] = c + (255,)
    img.save(OUT_UI / "move_marker.png")


def build_wood_icon():
    """16x16 resource icon: three stacked logs."""
    img, px = new_sprite(16, 16)
    bark = pal("#3e2a1a", "#5e4128", "#7f5a37", "#9a7146")
    ring = pal("#a07a4a", "#d0a870", "#e6c58e")

    def log(cx, cy):
        for y in range(cy - 2, cy + 3):
            for x in range(cx - 6, cx + 4):
                idx = 3 if y == cy - 2 else 2 if y < cy + 1 else 1
                if y == cy + 2:
                    idx = 0
                px[x, y] = bark[idx] + (255,)
        for y in range(cy - 2, cy + 3):
            for x in range(cx + 2, cx + 7):
                d = ((x + 0.5 - (cx + 4)) / 2.5) ** 2 + ((y + 0.5 - cy) / 2.5) ** 2
                if d <= 1:
                    px[x, y] = (ring[2] if d < 0.25 else ring[1] if d < 0.7 else ring[0]) + (255,)
        px[cx + 4, cy] = bark[1] + (255,)

    log(6, 11)
    log(10, 11)
    log(8, 6)
    # colour outline for contrast on dark HUD
    out = rgb("#1a120c") + (255,)
    filled = {(x, y) for y in range(16) for x in range(16) if px[x, y][3]}
    for (x, y) in filled:
        for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
            n = (x + dx, y + dy)
            if n not in filled and 0 <= n[0] < 16 and 0 <= n[1] < 16:
                px[n] = out
    img.save(OUT_UI / "icon_wood.png")


def build_carry_logs():
    img, px = new_sprite(10, 6)
    bark = pal("#4a3220", "#6e4c2e", "#8f6840")
    for i, (x0, y0) in enumerate(((0, 2), (2, 0), (4, 2))):
        for y in range(y0, y0 + 3):
            for x in range(x0, x0 + 6):
                px[x, y] = bark[2 if y == y0 else 1 if y == y0 + 1 else 0] + (255,)
        px[x0 + 5, y0 + 1] = rgb("#d0a870") + (255,)
    img.save(OUT_UNITS / "carry_logs.png")


if __name__ == "__main__":
    for d in (OUT_UNITS, OUT_BUILD, OUT_ENV, OUT_UI):
        d.mkdir(parents=True, exist_ok=True)
    build_worker_sheet()
    print("town_hall", build_town_hall())
    print("tree_stump", build_stump())
    build_selection_ring()
    build_wood_icon()
    build_carry_logs()
    print("done")
