#!/usr/bin/env python3
"""Isometric building toolkit (2x art rework).

Geometry is written in the same units as before the rework -- x/y in cells
along the TileMap axes, z in *world* pixels up -- but the canvas is twice as
large: P(x, y, z) = (ox + (x - y) * 64, oy + (x + y) * 32 - 2 z). Textures
receive (s, t) in canvas texels along the face, so every material is drawn
with twice the detail. Sprites are shown at scale 0.5.

Materials are ramps (dark -> light); a face picks tones with a shade offset:
left / front-left walls 0 (lit), right walls -2 (shade), tops +1.
"""
import math
import random

import numpy as np
from PIL import Image

from ac_kit import BAYER4, P, add_outline, ramp, rgb, shadow_ellipse

SHADOW = (14, 24, 12, 96)
LIT, SHADE, TOP = 0, -2, 1


def tone(r, i, shade=0):
    return r[max(0, min(len(r) - 1, int(i) + shade))]


def _sub(p, q):
    return (p[0] - q[0], p[1] - q[1])


class Iso:
    def __init__(self, W, H, OX, OY):
        """W, H, OX, OY in the old (1x) units; the canvas is 2x."""
        self.w, self.h = W * 2, H * 2
        self.ox, self.oy = OX * 2, OY * 2
        self.img = Image.new("RGBA", (self.w, self.h), (0, 0, 0, 0))
        self.px = self.img.load()
        self.walls = []   # wall boxes for construction stages
        self.fx = []      # (kind, x, y) texel points for lights / particles

    def mark(self, kind, p):
        """Remember an effect point (window, lamp, fire, smoke) for the game."""
        self.fx.append((kind, round(p[0]), round(p[1])))

    def P(self, x, y, z=0.0):
        return (self.ox + (x - y) * 64, self.oy + (x + y) * 32 - z * 2)

    def put(self, x, y, c, a=255):
        x, y = int(x), int(y)
        if 0 <= x < self.w and 0 <= y < self.h:
            self.px[x, y] = tuple(c[:3]) + (a,)

    def face(self, o, a, b, tex, tri=False):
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
                        self.px[x, y] = tuple(c[:3]) + (255,)

    def box(self, x0, y0, x1, y1, z0, z1, left, right, top=None, ao=True, record=False):
        if ao and z0 <= 2:
            left, right = with_ao(left), with_ao(right)
        o = self.P(x0, y1, z0)
        self.face(o, _sub(self.P(x1, y1, z0), o), (0, -(z1 - z0) * 2), left)
        o = self.P(x1, y1, z0)
        self.face(o, _sub(self.P(x1, y0, z0), o), (0, -(z1 - z0) * 2), right)
        if top:
            o = self.P(x0, y0, z1)
            self.face(o, _sub(self.P(x1, y0, z1), o), _sub(self.P(x0, y1, z1), o), top)
        if record:
            self.walls.append((x0, y0, x1, y1, z0, z1))

    def paste(self, img, anchor, pivot):
        """Paste a sprite so that its `pivot` lands on canvas point `anchor`."""
        self.img.alpha_composite(img, (int(round(anchor[0] - pivot[0])), int(round(anchor[1] - pivot[1]))))
        self.px = self.img.load()

    def line(self, a, b, c, thickness=1):
        n = int(max(abs(b[0] - a[0]), abs(b[1] - a[1]))) + 1
        for i in range(n + 1):
            t = i / max(n, 1)
            x = a[0] + (b[0] - a[0]) * t
            y = a[1] + (b[1] - a[1]) * t
            for k in range(thickness):
                self.put(x, y + k, c)

    def vline(self, p, h, c, w=2, lit=None):
        """Vertical pole of width w (left column lit) from p upwards h texels."""
        x, y = int(p[0]), int(p[1])
        for k in range(int(h)):
            for dx in range(w):
                col = lit if (lit and dx == 0) else c
                self.put(x + dx - w // 2, y - k, col)

    # -- finishing ------------------------------------------------------------
    def ground_shadow(self, x1, y0, y1, depth=0.32):
        """Shadow on the ground to the +x side, starting right at wall x1."""
        arr = np.array(self.img)
        ys, xs = np.mgrid[0:self.h, 0:self.w]
        sx, sy = xs + 0.5 - self.ox, ys + 0.5 - self.oy
        gx = (sx / 64 + sy / 32) / 2
        gy = (sy / 32 - sx / 64) / 2
        far = x1 + depth * (0.6 + 0.4 * (gy - y0) / max(y1 - y0, 0.01))
        m = (arr[..., 3] == 0) & (gx >= x1) & (gx < far) & (gy >= y0) & (gy < y1)
        by = BAYER4[ys % 4, xs % 4]
        edge = (far - gx) < 0.05
        m_soft = m & edge & (by < 0.5)
        arr[m & ~edge] = SHADOW
        arr[m_soft] = SHADOW
        self.img = Image.fromarray(arr, "RGBA")
        self.px = self.img.load()

    def finish(self, outline=True):
        img = self.img
        if outline:
            arr = np.array(img)
            solid = arr.copy()
            solid[arr[..., 3] < 255] = 0       # outline the opaque body only
            ol = add_outline(Image.fromarray(solid, "RGBA"), darken=0.42)
            ol_arr = np.array(ol)
            new = (ol_arr[..., 3] == 255) & (arr[..., 3] < 255)
            arr[new] = ol_arr[new]
            img = Image.fromarray(arr, "RGBA")
        self.img = img
        self.px = img.load()
        return img


# ---------------------------------------------------------------------------
# texture helpers
# ---------------------------------------------------------------------------
def _h(*k):
    """Deterministic hash -> 0..1."""
    v = 0
    for i in k:
        v = (v * 1000003 + int(i) * 7919 + 12345) & 0xFFFFFFFF
    v ^= v >> 13
    v = (v * 1274126177) & 0xFFFFFFFF
    v ^= v >> 16
    return (v & 0xFFFF) / 65535.0


def with_ao(tex, height=7):
    """Ambient occlusion at the foot of a wall (t counts up from z0)."""
    def f(s, t, la, lb):
        c = tex(s, t, la, lb)
        if c is None:
            return None
        if t < height:
            k = 0.62 + 0.38 * (t / height)
            if t >= height * 0.5 and (int(s) + int(t)) % 2:
                k = min(1.0, k + 0.08)
            return tuple(int(v * k) for v in c[:3])
        return c
    return f


def flat(c):
    return lambda s, t, la, lb: c


def stone(r, shade=0, seed=0, block=14, row=8, mossy=0.0):
    """Ashlar courses: dark mortar, per-block tone, lit top-left edges."""
    def tex(s, t, la, lb):
        si, ti = int(s), int(t)
        rr = ti // row
        off = (rr % 2) * (block // 2) + int(_h(seed, rr) * 3)
        bs = si + off
        bi = bs // block
        u, v = bs % block, ti % row
        if v == row - 1 or u == block - 1:
            return tone(r, 0, shade)
        base = 2 + int(_h(seed, rr, bi) * (len(r) - 3.5))
        if v == 0 or u == 0:
            base += 1
        elif v == row - 2 or u == block - 2:
            base -= 1
        n = _h(seed + 7, si, ti)
        if n < 0.06:
            base -= 1
        elif n > 0.96:
            base += 1
        if mossy and ti < 10 and _h(seed + 3, si // 2, ti // 2) < mossy * (1 - ti / 10):
            return tone(P["moss"], 2 + (v == 0), shade // 2)
        return tone(r, base, shade)
    return tex


def rubble_stone(r, shade=0, seed=0):
    """Irregular fieldstone: cells of a jittered grid."""
    def tex(s, t, la, lb):
        best, second, cell = 9e9, 9e9, None
        gx, gy = int(s // 9), int(t // 7)
        for i in range(gx - 1, gx + 2):
            for j in range(gy - 1, gy + 2):
                cx = i * 9 + _h(seed, i, j) * 8
                cy = j * 7 + _h(seed + 1, i, j) * 6
                d = (s - cx) ** 2 + ((t - cy) * 1.3) ** 2
                if d < best:
                    best, second, cell = d, best, (i, j, cx, cy)
                elif d < second:
                    second = d
        if math.sqrt(second) - math.sqrt(best) < 1.2:
            return tone(r, 0, shade)
        i, j, cx, cy = cell
        base = 2 + int(_h(seed, i, j, 5) * (len(r) - 3))
        if (s - cx) + (t - cy) * -1 < -3:
            base += 1
        return tone(r, base, shade)
    return tex


def planks(r, shade=0, seed=0, width=8, horizontal=False):
    def tex(s, t, la, lb):
        si, ti = int(s), int(t)
        u, v = (ti, si) if horizontal else (si, ti)
        b = u // width
        w = u % width
        if w == 0:
            return tone(r, 0, shade)
        base = 2 + int(_h(seed, b) * 2.5)
        if w == 1:
            base += 1
        if w == width - 1:
            base -= 1
        # grain and knots
        g = _h(seed + 9, b, v // 3)
        if g < 0.12 and w in (3, 5):
            base -= 1
        if _h(seed + 4, b, v) < 0.006:
            return tone(r, 0, shade)
        return tone(r, base, shade)
    return tex


def logs(r, shade=0, seed=0, height=7):
    """Horizontal round logs: lit on top, dark seam below."""
    def tex(s, t, la, lb):
        si, ti = int(s), int(t)
        k = ti // height
        v = ti % height
        if v == 0:
            return tone(r, 0, shade)
        prof = [1, 2, 3, 4, 4, 3, 2, 2, 1][min(8, v * 9 // height)]
        base = prof + (1 if _h(seed, k) > 0.6 else 0)
        if _h(seed + 2, k, si // 4) < 0.08:
            base -= 1
        return tone(r, base, shade)
    return tex


def timber(plaster, beam, shade=0, posts=28, brace=True, beam_w=4, seed=0):
    def tex(s, t, la, lb):
        si, ti = int(s), int(t)
        L, H = int(la), int(lb)
        on_beam = ti < beam_w or ti >= H - beam_w or si < beam_w or si >= L - beam_w or si % posts < beam_w
        if not on_beam and brace:
            panel = si // posts
            local = si % posts - beam_w
            h = H - 2 * beam_w
            if panel % 2 == 0 and abs(local * h / (posts - beam_w) - (ti - beam_w)) < 2.0:
                on_beam = True
        if on_beam:
            edge = (si % posts == 0) or ti == H - beam_w
            return tone(beam, 3 if edge else 2 - (_h(seed, si // 3, ti // 5) < 0.2), shade)
        n = _h(seed + 1, si, ti)
        i = 3 + (n > 0.85) - (n < 0.1)
        if ti < beam_w + 3:           # grime under the beam
            i -= 1
        return tone(plaster, i, shade)
    return tex


def shingles(r, shade=0, seed=0, row=6, width=9, mossy=0.0):
    def tex(s, t, la, lb):
        si, ti = int(s), int(t)
        # t runs from the eave (0) to the ridge (lb)
        rr = ti // row
        v = ti % row
        off = (rr % 2) * (width // 2)
        b = (si + off) // width
        u = (si + off) % width
        if ti >= int(lb) - 3:
            return tone(r, 4 if ti == int(lb) - 3 else 3, shade)
        if v == 0:
            return tone(r, 0, shade)
        if u == 0:
            return tone(r, 1, shade)
        base = 2 + int(_h(seed, rr, b) * 2.2)
        if v == row - 1:
            base += 1
        if mossy and _h(seed + 5, rr, b) < mossy:
            return tone(P["moss"], 1 + (v > 2), 0)
        return tone(r, base, shade)
    return tex


def thatch(r, shade=0, seed=0, band=8):
    def tex(s, t, la, lb):
        si, ti = int(s), int(t)
        if ti >= int(lb) - 3:
            return tone(r, 1, shade)
        v = ti % band
        k = ti // band
        n = _h(seed, si, k)
        base = 3
        if v == 0:
            base = 0
        elif v == 1:
            base = 1
        else:
            if n < 0.25:
                base = 2
            elif n > 0.85:
                base = 4
            if _h(seed + 1, si, ti) > 0.97:
                base = 5
        return tone(r, base, shade)
    return tex


def flagstones(r, shade=1, seed=0, size=12):
    def tex(s, t, la, lb):
        si, ti = int(s), int(t)
        if si % size == 0 or ti % size == 0:
            return tone(r, 1, shade)
        base = 3 + int(_h(seed, si // size, ti // size) * 2)
        if si % size == 1 or ti % size == 1:
            base += 1
        return tone(r, base, shade)
    return tex


def overlay(tex, rects):
    """rects in OLD units along the face: (s0, t0, s1, t1, fn(s,t,w,h))."""
    rr = [(a * 2, b * 2, c * 2, d * 2, f) for (a, b, c, d, f) in rects]

    def f(s, t, la, lb):
        for (s0, t0, s1, t1, cf) in rr:
            if s0 <= s < s1 and t0 <= t < t1:
                c = cf(s - s0, t - t0, s1 - s0, t1 - t0)
                if c is not None:
                    return c
        return tex(s, t, la, lb)
    return f


GLASS = ramp("#14100e", "#221c18", "#2e2a2a", "#3e4650", "#5a6a78")
GLASS_WARM = ramp("#3a1c0c", "#7a3e14", "#c87828", "#f0b048", "#ffe08a")


def window(frame, shade=0, glass=GLASS, lit=False, arch=False, bars=True):
    """Framed window: frame 2 px, cross mullion, a glint top-left, sill."""
    g = GLASS_WARM if lit else glass

    def f(s, t, w, h):
        si, ti = int(s), int(t)
        W, H = int(w), int(h)
        if arch and ti >= H - 3 and (si < 2 + (ti - (H - 3)) or si >= W - 2 - (ti - (H - 3))):
            return None
        if ti < 2:
            return tone(frame, 4, shade)        # sill (lit)
        if si < 2 or si >= W - 2 or ti >= H - 2:
            return tone(frame, 1 if si >= W - 2 else 2, shade)
        if bars and (si in (W // 2 - 1, W // 2) or ti == H // 2):
            return tone(frame, 1, shade)
        if lit:
            return tone(g, 3 if ti > H // 2 else 2, 0)
        if si <= 3 and ti >= H - 5:
            return tone(g, 4, 0)
        return tone(g, 1 + (ti > H * 0.6), 0)
    return f


def door(wood, iron, frame, shade=0, arch=True, handle=None):
    def f(s, t, w, h):
        si, ti = int(s), int(t)
        W, H = int(w), int(h)
        if arch and ti >= H - 4:
            k = ti - (H - 4)
            if si < k + 1 or si >= W - k - 1:
                return None if k > 2 else tone(frame, 1, shade)
        if si < 2 or si >= W - 2:
            return tone(frame, 2 if si < 2 else 0, shade)
        if ti in (4, 5, H - 8, H - 7):
            return tone(iron, 2 if ti in (5, H - 7) else 1, 0)
        if handle and si == W - 5 and ti in (H // 2, H // 2 - 1):
            return handle
        u = (si - 2) % 5
        return tone(wood, 1 if u == 0 else 2 + (u == 1), shade)
    return f


def arch_dark(fill, shade=0):
    """Dark open doorway with an arched top."""
    def f(s, t, w, h):
        k = int(t) - (int(h) - 5)
        if k >= 0 and (s < k + 1 or s >= w - k - 1):
            return None
        return fill
    return f


# ---------------------------------------------------------------------------
# roofs
# ---------------------------------------------------------------------------
def gable_roof_x(c, x0, x1, y0, y1, zt, zr, front_tex, back_tex, gable_tex, board,
                 eave=0.15, gable_over=0.04):
    """Ridge along x. Front plane faces +y (lower-left), gable end on x1."""
    ym = (y0 + y1) / 2
    xa, xb, ya, yb = x0 - gable_over, x1 + gable_over, y0 - eave, y1 + eave
    o = c.P(xa, ya, zt)
    c.face(o, _sub(c.P(xb, ya, zt), o), _sub(c.P(xa, ym, zr), o), back_tex)
    g0 = c.P(x1, yb, zt)
    c.face(g0, _sub(c.P(x1, ya, zt), g0), _sub(c.P(x1, ym, zr), g0), gable_tex, tri=True)
    o = c.P(xa, yb, zt)
    c.face(o, _sub(c.P(xb, yb, zt), o), _sub(c.P(xa, ym, zr), o), front_tex)
    c.line(c.P(xb, yb, zt), c.P(xb, ym, zr), board, 4)
    c.line(c.P(xb, ym, zr), c.P(xb, ya, zt), board, 4)
    # eave drip line (shadow under the front eave)
    c.line(c.P(xa, yb, zt), c.P(xb, yb, zt), tone([board], 0), 1)


def gable_roof_y(c, x0, x1, y0, y1, zt, zr, front_tex, back_tex, gable_tex, board,
                 eave=0.15, gable_over=0.04):
    """Ridge along y. Front plane faces +x (lower-right), gable end on y1."""
    xm = (x0 + x1) / 2
    xa, xb, ya, yb = x0 - eave, x1 + eave, y0 - gable_over, y1 + gable_over
    o = c.P(xa, yb, zt)
    c.face(o, _sub(c.P(xa, ya, zt), o), _sub(c.P(xm, yb, zr), o), back_tex)
    g0 = c.P(xa, y1, zt)
    c.face(g0, _sub(c.P(xb, y1, zt), g0), _sub(c.P(xm, y1, zr), g0), gable_tex, tri=True)
    o = c.P(xb, yb, zt)
    c.face(o, _sub(c.P(xb, ya, zt), o), _sub(c.P(xm, yb, zr), o), front_tex)
    c.line(c.P(xa, yb, zt), c.P(xm, yb, zr), board, 4)
    c.line(c.P(xm, yb, zr), c.P(xb, yb, zt), board, 4)


def pyramid_roof(c, x0, y0, x1, y1, zt, apex_z, tex_l, tex_r, over=0.05):
    apex = c.P((x0 + x1) / 2, (y0 + y1) / 2, apex_z)
    a0, a1 = c.P(x0 - over, y1 + over, zt), c.P(x1 + over, y1 + over, zt)
    c.face(a0, _sub(a1, a0), _sub(apex, a0), tex_l, tri=True)
    b0, b1 = c.P(x1 + over, y1 + over, zt), c.P(x1 + over, y0 - over, zt)
    c.face(b0, _sub(b1, b0), _sub(apex, b0), tex_r, tri=True)
    return apex


# ---------------------------------------------------------------------------
# construction stages (generic, from the recorded wall boxes)
# ---------------------------------------------------------------------------
WOOD_RAW = ramp("#3a2a18", "#5e4428", "#8a6a40", "#b08c58", "#cfae74", "#e2c890")
ROPE = rgb("#c8b088")


def construction_sheet(W, H, OX, OY, footprint, walls, roof=None, seed=1, stone_r=None):
    """Two frames side by side: 0 = staked foundation with materials,
    1 = timber framework with scaffolding. footprint = (x0, y0, x1, y1) in
    cells; walls = [(x0, y0, x1, y1, z0, z1)]; roof = (axis, zt, zr) or None."""
    stone_r = stone_r or P["stone_warm"]
    rng = random.Random(seed)
    frames = []
    for stage in (0, 1):
        c = Iso(W, H, OX, OY)
        fx0, fy0, fx1, fy1 = footprint
        # dug earth under the site
        dirt = ramp("#3e2c1e", "#523a27", "#664a31", "#7a5a3b", "#8e6c48")
        c.box(fx0, fy0, fx1, fy1, 0, 0.5, flat(dirt[1]), flat(dirt[0]),
              lambda s, t, la, lb: tone(dirt, 2 + int(_h(seed, int(s) // 3, int(t) // 3) * 2.4)), ao=False)
        if walls:
            x0, y0, x1, y1, _z0, _z1 = walls[0]
            c.box(x0, y0, x1, y1, 0, 3, stone(stone_r, LIT, seed, 10, 6), stone(stone_r, SHADE, seed, 10, 6),
                  flagstones(stone_r, TOP, seed, 10))
        else:
            x0, y0, x1, y1 = fx0 + 0.2, fy0 + 0.2, fx1 - 0.2, fy1 - 0.2
        zt = roof[1] if roof else max((w[5] for w in walls), default=20)
        if stage == 0:
            # corner stakes with string, stacked logs and cut stone
            for (sx, sy) in ((x0, y0), (x1, y0), (x1, y1), (x0, y1)):
                c.vline(c.P(sx, sy, 3), 14, WOOD_RAW[2], 2, WOOD_RAW[4])
            for a, b in (((x0, y1), (x1, y1)), ((x1, y1), (x1, y0))):
                c.line(c.P(a[0], a[1], 9), c.P(b[0], b[1], 9), ROPE)
            lx, ly = fx1 - 0.02, fy0 + 0.3
            for k in range(3):
                c.box(lx - 0.02 * k, ly + 0.04 * k, lx + 0.1 - 0.02 * k, ly + 0.6 - 0.04 * k, k * 2.5, k * 2.5 + 2.5,
                      planks(WOOD_RAW, LIT, k, 5, True), planks(WOOD_RAW, SHADE, k, 5, True),
                      planks(WOOD_RAW, TOP, k, 5), ao=False)
            sx, sy = fx0 + 0.35, fy1 - 0.05
            for k in range(3):
                bx = sx + k * 0.22
                c.box(bx, sy - 0.2, bx + 0.18, sy, 0, 5, stone(stone_r, LIT, k, 8, 5),
                      stone(stone_r, SHADE, k, 8, 5), flat(tone(stone_r, 5)), ao=False)
        else:
            beam_l = planks(WOOD_RAW, LIT, seed, 4)
            beam_r = planks(WOOD_RAW, SHADE, seed, 4)
            pw = 0.07
            # partial board walls at the bottom
            c.box(x0, y0, x1, y1, 3, 3 + zt * 0.22, planks(WOOD_RAW, LIT, seed, 8), planks(WOOD_RAW, SHADE, seed, 8))
            # posts along every wall line
            nx = max(2, int((x1 - x0) / 0.45) + 1)
            ny = max(2, int((y1 - y0) / 0.45) + 1)
            posts = set()
            for i in range(nx):
                xx = x0 + (x1 - x0 - pw) * i / (nx - 1)
                posts.add((xx, y0)); posts.add((xx, y1 - pw))
            for i in range(ny):
                yy = y0 + (y1 - y0 - pw) * i / (ny - 1)
                posts.add((x0, yy)); posts.add((x1 - pw, yy))
            for (px_, py_) in sorted(posts, key=lambda p: p[0] + p[1]):
                c.box(px_, py_, px_ + pw, py_ + pw, 3, zt, beam_l, beam_r, flat(WOOD_RAW[4]), ao=False)
            # top plates
            c.box(x0, y1 - pw, x1, y1, zt - 2, zt, beam_l, beam_r, flat(WOOD_RAW[4]), ao=False)
            c.box(x1 - pw, y0, x1, y1, zt - 2, zt, beam_l, beam_r, flat(WOOD_RAW[4]), ao=False)
            # roof rafters
            if roof:
                axis, rzt, rzr = roof
                n = 4
                for i in range(n):
                    if axis == "x":
                        xx = x0 + (x1 - x0) * i / (n - 1)
                        ym = (y0 + y1) / 2
                        c.line(c.P(xx, y1, rzt), c.P(xx, ym, rzr), WOOD_RAW[3], 3)
                        c.line(c.P(xx, ym, rzr), c.P(xx, y0, rzt), WOOD_RAW[1], 3)
                    else:
                        yy = y0 + (y1 - y0) * i / (n - 1)
                        xm = (x0 + x1) / 2
                        c.line(c.P(x0, yy, rzt), c.P(xm, yy, rzr), WOOD_RAW[3], 3)
                        c.line(c.P(xm, yy, rzr), c.P(x1, yy, rzt), WOOD_RAW[1], 3)
                if axis == "x":
                    c.line(c.P(x0, (y0 + y1) / 2, rzr), c.P(x1, (y0 + y1) / 2, rzr), WOOD_RAW[4], 3)
                else:
                    c.line(c.P((x0 + x1) / 2, y0, rzr), c.P((x0 + x1) / 2, y1, rzr), WOOD_RAW[4], 3)
            # scaffolding in front of the two visible walls
            for i in range(3):
                t = (i + 0.5) / 3
                for (sx, sy) in ((x0 + (x1 - x0) * t, y1 + 0.16), (x1 + 0.16, y0 + (y1 - y0) * t)):
                    c.vline(c.P(sx, sy, 0), zt * 2 + 8, rgb("#6a5234"), 2, rgb("#9a7a50"))
            for z in (zt * 0.5, zt):
                c.box(x0, y1 + 0.1, x1 + 0.2, y1 + 0.24, z, z + 1.5, planks(WOOD_RAW, LIT, 3, 6, True),
                      planks(WOOD_RAW, SHADE, 3, 6, True), planks(WOOD_RAW, TOP, 4, 6), ao=False)
                c.box(x1 + 0.1, y0, x1 + 0.24, y1 + 0.1, z, z + 1.5, planks(WOOD_RAW, LIT, 5, 6, True),
                      planks(WOOD_RAW, SHADE, 5, 6, True), planks(WOOD_RAW, TOP, 6, 6), ao=False)
            # ladder
            a = c.P(x0 + 0.3, y1 + 0.32, 0)
            b = c.P(x0 + 0.3, y1 + 0.22, zt)
            for dx in (-3, 3):
                c.line((a[0] + dx, a[1]), (b[0] + dx, b[1]), WOOD_RAW[3], 1)
            for k in range(int(zt / 3)):
                tt = k / max(1, int(zt / 3))
                y = a[1] + (b[1] - a[1]) * tt
                x = a[0] + (b[0] - a[0]) * tt
                c.line((x - 3, y), (x + 3, y), WOOD_RAW[2], 1)
        c.finish()
        frames.append(c.img)
    sheet = Image.new("RGBA", (W * 4, H * 2), (0, 0, 0, 0))
    sheet.alpha_composite(frames[0], (0, 0))
    sheet.alpha_composite(frames[1], (W * 2, 0))
    return sheet


def _log_end(c, p):
    x, y = int(p[0]), int(p[1])
    for dy in range(-4, 5):
        for dx in range(-14, 6):
            if dx > -1:
                if (dx / 5.0) ** 2 + (dy / 4.2) ** 2 <= 1:
                    ring = (dx * dx + dy * dy) % 7 == 0
                    c.put(x + dx, y + dy, WOOD_RAW[3] if ring else WOOD_RAW[4])
            elif abs(dy) <= 4:
                c.put(x + dx, y + dy, WOOD_RAW[1 + (dy < -1) + (dy < -3)])


# ---------------------------------------------------------------------------
# effect points -> scripts/world/fx_points.gd (lights and particles in game)
# ---------------------------------------------------------------------------
import json
from pathlib import Path

FX_JSON = Path(__file__).resolve().parent / "fx_points.json"
FX_GD = Path(__file__).resolve().parents[2] / "scripts" / "world" / "fx_points.gd"


def lit_windows(img, colors, cell=14):
    """Centres of clusters of lit-window pixels (texel coordinates)."""
    arr = np.array(img)
    mask = np.zeros(arr.shape[:2], bool)
    for c in colors:
        mask |= (arr[..., 0] == c[0]) & (arr[..., 1] == c[1]) & (arr[..., 2] == c[2]) & (arr[..., 3] == 255)
    ys, xs = np.nonzero(mask)
    clusters = []
    for x, y in zip(xs, ys):
        for cl in clusters:
            if abs(cl[0] / cl[2] - x) < cell and abs(cl[1] / cl[2] - y) < cell:
                cl[0] += x; cl[1] += y; cl[2] += 1
                break
        else:
            clusters.append([x, y, 1])
    return [("window", round(cx / n), round(cy / n)) for cx, cy, n in clusters if n >= 6]


def save_fx(name, points):
    data = json.loads(FX_JSON.read_text()) if FX_JSON.exists() else {}
    data[name] = [list(p) for p in points]
    FX_JSON.write_text(json.dumps(data, indent=1, sort_keys=True))
    lines = ["class_name FxPoints",
             "extends RefCounted",
             "## GENERATED by tools/art (ac_iso.save_fx) -- do not edit by hand.",
             "## Effect points of building / world sprites, in texture pixels of the",
             "## 2x art: window (warm glow at night), lamp, fire (flickering light and",
             "## embers), smoke (chimney). Key = texture file name without extension.",
             "",
             "const POINTS := {"]
    for key in sorted(data):
        pts = ", ".join('[&"%s", Vector2(%d, %d)]' % (k, x, y) for k, x, y in data[key])
        lines.append('\t"%s": [%s],' % (key, pts))
    lines.append("}")
    FX_GD.write_text("\n".join(lines) + "\n")
