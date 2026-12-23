#!/usr/bin/env python3
"""Shared toolkit of the 2x art generators (art rework, 2026-12-23).

Everything in Ashen Crowns is drawn at TWICE the world resolution and shown
with Sprite2D.scale = 0.5 (the terrain node is scaled the same way), so at the
default camera zoom x2 one texel is one screen pixel. The world itself (cells
64x32, positions, ranges) is unchanged.

This module holds what every generator shares:
  * palette helpers and ramps (dark -> light);
  * `Raster`: a tiny deferred renderer for sprites. Primitives write a
    material and a surface normal per pixel; `shade()` lights them with the
    one global light (top-left) and quantises to the material ramp with a
    light ordered dither, then a selective colour outline is added.
  * ground shadows, outlines and palette quantisation for finished images.
"""
import math
import random
from pathlib import Path

import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parents[2]
OUT_UNITS = ROOT / "assets" / "sprites" / "units"
OUT_BUILD = ROOT / "assets" / "sprites" / "buildings"
OUT_ENV = ROOT / "assets" / "sprites" / "environment"
OUT_UI = ROOT / "assets" / "ui"
OUT_TILES = ROOT / "assets" / "tilesets"

# Light from the top-left, slightly towards the viewer (x right, y down, z up
# out of the screen). Same vector as before the rework.
LIGHT = np.array([-0.55, -0.65, 0.52])
LIGHT = LIGHT / np.linalg.norm(LIGHT)

SHADOW_RGBA = (14, 24, 12, 96)

BAYER4 = np.array([[0, 8, 2, 10], [12, 4, 14, 6], [3, 11, 1, 9], [15, 7, 13, 5]]) / 16.0


def rgb(h):
    h = h.lstrip("#")
    return tuple(int(h[i:i + 2], 16) for i in (0, 2, 4))


def ramp(*hexes):
    return [rgb(h) for h in hexes]


def mix(a, b, t):
    return tuple(int(round(a[i] + (b[i] - a[i]) * t)) for i in range(3))


def darker(c, f=0.6):
    return tuple(int(v * f) for v in c[:3])


def lerp_ramp(dark, light, n):
    """n colours from dark to light (hue-shifted ramps are written by hand)."""
    a, b = rgb(dark), rgb(light)
    return [mix(a, b, i / (n - 1)) for i in range(n)]


# ---------------------------------------------------------------------------
# Shared palette (the whole game uses these ramps; see ART_STYLE_GUIDE.md)
# ---------------------------------------------------------------------------
P = {
    # people
    "skin": ramp("#5a3426", "#8a5a40", "#b47f5a", "#d9a47a", "#f0c79c"),
    "skin_dark": ramp("#3a241c", "#5e3c2a", "#7f5538", "#a06e4a", "#bd8a60"),
    "hair_brown": ramp("#2a1a12", "#432a1c", "#5e3c26", "#7a5232"),
    "hair_grey": ramp("#4a4644", "#6e6a66", "#96918a", "#c2bdb4"),
    "hair_blond": ramp("#5e4320", "#8a6a34", "#b8944c", "#dcc078"),
    # cloth
    "burgundy": ramp("#2e0f14", "#4e1a20", "#6e2430", "#8a3240", "#a8475a"),
    "tunic": ramp("#3e2e1c", "#5e4a2e", "#84693f", "#a88a5a", "#c9ab76"),
    "linen": ramp("#6e6250", "#9a8c72", "#c2b496", "#ddd1b4", "#f2ead6"),
    "leather": ramp("#24170f", "#3b2718", "#573a24", "#755034", "#93684a"),
    "leather_dark": ramp("#141010", "#221a17", "#33271f", "#46362a", "#5a4636"),
    "wool_grey": ramp("#25221f", "#3a3530", "#524b43", "#6c635a", "#877d72"),
    "pants": ramp("#1f1a17", "#332b25", "#433a33", "#5a4f45", "#706458"),
    "robe_ash": ramp("#1a1716", "#2a2523", "#3d3532", "#544a45", "#6d625b"),
    "robe_ember": ramp("#2a0c06", "#4a160b", "#6e2410", "#943414", "#bb4c1c"),
    "robe_white": ramp("#6e6a62", "#9c968a", "#c8c2b4", "#e6e0d2", "#fbf8ee"),
    "blue": ramp("#141c33", "#1f2c50", "#2c3f70", "#3d5590", "#5770b0"),
    "green_cloth": ramp("#13200f", "#1e3218", "#2b4522", "#3c5a2e", "#4f703a"),
    # metal
    "steel": ramp("#262a2e", "#40464c", "#5f676d", "#8a9296", "#b8c0c2", "#e8eeee"),
    "dark_steel": ramp("#141518", "#22242a", "#33363d", "#4a4e57", "#666b74", "#8c919a"),
    "gold": ramp("#4a3412", "#7a5a22", "#a8822e", "#d2aa48", "#f0d27a", "#fff2b8"),
    "iron": ramp("#1c1c1e", "#2e2e32", "#45454a", "#606067", "#7e7e86"),
    "bronze": ramp("#3a2210", "#5e3a1a", "#8a5a28", "#b07a38", "#d4a058"),
    # wood
    "wood": ramp("#2a1a10", "#422a18", "#5e3e24", "#7a5634", "#966e46", "#b08a5e"),
    "wood_pale": ramp("#4a3a26", "#6e5638", "#8e7450", "#ad9266", "#c8b082"),
    # nature
    "fur_ash": ramp("#1c1a19", "#2e2a28", "#454040", "#5e5856", "#7a7472", "#9a9490"),
    "fur_boar": ramp("#1e130d", "#33211a", "#4a3022", "#62412c", "#7c5638", "#9a6e48"),
    "tusk": ramp("#6e6450", "#a49a80", "#d2c9ae", "#f2ecd8"),
    "stone": ramp("#26282a", "#363a3e", "#4c5156", "#666c70", "#81878a", "#9ea4a5", "#bcc1c0"),
    "stone_warm": ramp("#2c2622", "#3e3630", "#544a42", "#6c6156", "#857a6c", "#a09484", "#bcb1a0"),
    "moss": ramp("#1b2a14", "#28401c", "#365726", "#466e30", "#5b863c"),
    "ember": ramp("#5a1206", "#93260a", "#c9480e", "#f07a1c", "#ffb040", "#ffe08a"),
    "aether": ramp("#103a3a", "#1f6262", "#3a9894", "#7fd6d0", "#c4f4ee"),
    "holy": ramp("#6a5a2a", "#a89040", "#e0c860", "#fff0a0", "#fffbe0"),
    "eye_dark": ramp("#1a1210", "#1a1210"),
    "blood": ramp("#3a0a0c", "#5e1216", "#861c20"),
}

OUTLINE_DEFAULT = rgb("#1a120c")


# ---------------------------------------------------------------------------
# Deferred sprite raster
# ---------------------------------------------------------------------------
class Raster:
    """Material + normal buffer. Painter's order: later primitives win.

    mat:  int buffer, 0 = empty, else 1-based index into `self.mats`
    nrm:  float buffer of unit normals (x right, y down, z to viewer)
    Materials are (ramp, kind): kind 'lit' (default), 'flat' (ramp index
    given per pixel in `lvl`, no lighting) or 'glow' (brightest, unlit).
    """

    def __init__(self, w, h):
        self.w, self.h = w, h
        self.mat = np.zeros((h, w), np.int16)
        self.nrm = np.zeros((h, w, 3))
        self.nrm[..., 2] = 1.0
        self.bias = np.zeros((h, w))       # brightness bias per pixel (AO, rim)
        self.mats = []
        self._mat_ids = {}
        self.under = []                     # (img RGBA) drawn below the sprite
        self.ox, self.oy = 0.0, 0.0         # translation applied to all coords

    # -- materials -------------------------------------------------------
    def m(self, ramp_or_name, kind="lit", outline=None):
        key = (id(ramp_or_name) if not isinstance(ramp_or_name, str) else ramp_or_name, kind)
        if key in self._mat_ids:
            return self._mat_ids[key]
        r = P[ramp_or_name] if isinstance(ramp_or_name, str) else ramp_or_name
        self.mats.append((r, kind, outline))
        self._mat_ids[key] = len(self.mats)
        return len(self.mats)

    # -- coverage helpers -------------------------------------------------
    def _bbox(self, x0, y0, x1, y1):
        xa = max(0, int(math.floor(min(x0, x1))) - 1)
        xb = min(self.w, int(math.ceil(max(x0, x1))) + 2)
        ya = max(0, int(math.floor(min(y0, y1))) - 1)
        yb = min(self.h, int(math.ceil(max(y0, y1))) + 2)
        if xa >= xb or ya >= yb:
            return None
        ys, xs = np.mgrid[ya:yb, xa:xb]
        return xa, ya, xs + 0.5, ys + 0.5

    def _write(self, xa, ya, mask, mat, nx, ny, nz, bias=0.0):
        h, w = mask.shape
        sl = (slice(ya, ya + h), slice(xa, xa + w))
        self.mat[sl][mask] = mat
        n = np.stack([np.broadcast_to(nx, mask.shape), np.broadcast_to(ny, mask.shape),
                      np.broadcast_to(nz, mask.shape)], -1)
        ln = np.linalg.norm(n, axis=-1, keepdims=True)
        n = n / np.maximum(ln, 1e-6)
        self.nrm[sl][mask] = n[mask]
        b = np.broadcast_to(bias, mask.shape)
        self.bias[sl][mask] = b[mask]

    # -- primitives (coordinates are frame pixels, float) ------------------
    def ellipse(self, cx, cy, rx, ry, mat, bulge=1.0, bias=0.0, tilt=0.0):
        """Shaded ellipsoid. bulge<1 flattens it (normal leans to the view).
        tilt rotates the ellipse (radians)."""
        cx += self.ox
        cy += self.oy
        r = max(rx, ry)
        bb = self._bbox(cx - r, cy - r, cx + r, cy + r)
        if bb is None:
            return
        xa, ya, xs, ys = bb
        dx, dy = xs - cx, ys - cy
        if tilt:
            c, s = math.cos(-tilt), math.sin(-tilt)
            dx, dy = dx * c - dy * s, dx * s + dy * c
        u, v = dx / max(rx, 0.3), dy / max(ry, 0.3)
        d2 = u * u + v * v
        mask = d2 <= 1.0
        nz = np.sqrt(np.clip(1 - d2, 0, 1)) + (1 - bulge)
        if tilt:
            c, s = math.cos(tilt), math.sin(tilt)
            u, v = u * c - v * s, u * s + v * c
        self._write(xa, ya, mask, mat, u * bulge, v * bulge, nz, bias)

    def capsule(self, p0, p1, r0, r1, mat, bias=0.0, flat=0.0):
        """Tapered cylinder with round caps between p0 and p1."""
        x0, y0 = p0[0] + self.ox, p0[1] + self.oy
        x1, y1 = p1[0] + self.ox, p1[1] + self.oy
        R = max(r0, r1)
        bb = self._bbox(min(x0, x1) - R, min(y0, y1) - R, max(x0, x1) + R, max(y0, y1) + R)
        if bb is None:
            return
        xa, ya, xs, ys = bb
        vx, vy = x1 - x0, y1 - y0
        L2 = vx * vx + vy * vy
        t = np.clip(((xs - x0) * vx + (ys - y0) * vy) / max(L2, 1e-6), 0, 1)
        qx, qy = x0 + vx * t, y0 + vy * t
        dx, dy = xs - qx, ys - qy
        rad = r0 + (r1 - r0) * t
        d = np.sqrt(dx * dx + dy * dy) / np.maximum(rad, 0.3)
        mask = d <= 1.0
        nz = np.sqrt(np.clip(1 - d * d, 0, 1)) + flat
        self._write(xa, ya, mask, mat, dx / np.maximum(rad, 0.3), dy / np.maximum(rad, 0.3), nz, bias)

    def poly(self, pts, mat, normal=(0, 0, 1), cyl=0.0, bias=0.0, cyl_axis=None):
        """Filled polygon. `cyl` > 0 bends the normal across the polygon's
        width (a cloth / robe cylinder); `normal` is the base normal."""
        pts = [(x + self.ox, y + self.oy) for x, y in pts]
        xs_ = [p[0] for p in pts]
        ys_ = [p[1] for p in pts]
        bb = self._bbox(min(xs_), min(ys_), max(xs_), max(ys_))
        if bb is None:
            return
        xa, ya, xs, ys = bb
        mask = _point_in_poly(xs, ys, pts)
        nx = np.full(xs.shape, float(normal[0]))
        ny = np.full(xs.shape, float(normal[1]))
        nz = np.full(xs.shape, float(normal[2]))
        if cyl and mask.any():
            # per-row horizontal span -> normal.x from -1 (left) to +1 (right)
            for r in range(mask.shape[0]):
                row = np.nonzero(mask[r])[0]
                if row.size:
                    a, b = row[0], row[-1]
                    mid, half = (a + b) / 2.0, max((b - a) / 2.0 + 0.5, 0.5)
                    u = (np.arange(mask.shape[1]) - mid) / half
                    nx[r] = nx[r] + u * cyl
                    nz[r] = nz[r] * np.sqrt(np.clip(1 - (u * 0.8) ** 2, 0.05, 1))
        self._write(xa, ya, mask, mat, nx, ny, nz, bias)

    def line(self, p0, p1, mat, width=1.0, normal=(0, 0, 1), bias=0.0):
        """Hard-edged line of `width` px (blades, staffs, straps)."""
        x0, y0 = p0[0] + self.ox, p0[1] + self.oy
        x1, y1 = p1[0] + self.ox, p1[1] + self.oy
        R = width / 2.0 + 0.5
        bb = self._bbox(min(x0, x1) - R, min(y0, y1) - R, max(x0, x1) + R, max(y0, y1) + R)
        if bb is None:
            return
        xa, ya, xs, ys = bb
        vx, vy = x1 - x0, y1 - y0
        L2 = vx * vx + vy * vy
        t = np.clip(((xs - x0) * vx + (ys - y0) * vy) / max(L2, 1e-6), 0, 1)
        d = np.hypot(xs - (x0 + vx * t), ys - (y0 + vy * t))
        mask = d <= width / 2.0 + 0.15
        self._write(xa, ya, mask, mat, *normal, bias=bias)

    def dot(self, x, y, mat, normal=(0, 0, 1), bias=0.0):
        xi, yi = int(math.floor(x + self.ox)), int(math.floor(y + self.oy))
        if 0 <= xi < self.w and 0 <= yi < self.h:
            self.mat[yi, xi] = mat
            self.nrm[yi, xi] = normal
            self.bias[yi, xi] = bias

    def rect(self, x0, y0, x1, y1, mat, normal=(0, 0, 1), bias=0.0):
        self.poly([(x0, y0), (x1, y0), (x1, y1), (x0, y1)], mat, normal, bias=bias)

    def erase_where(self, fn):
        ys, xs = np.mgrid[0:self.h, 0:self.w]
        mask = fn(xs + 0.5 - self.ox, ys + 0.5 - self.oy)
        self.mat[mask] = 0

    # -- shading -----------------------------------------------------------
    def shade(self, outline=True, ambient=0.22, dither=0.55, outline_color=None):
        img = np.zeros((self.h, self.w, 4), np.uint8)
        lam = np.clip((self.nrm * LIGHT).sum(-1), 0, 1)
        # wrap lighting: back-facing areas keep some ramp steps
        v = ambient + (1 - ambient) * (0.15 + 0.85 * lam) + self.bias
        by = BAYER4[np.arange(self.h)[:, None] % 4, np.arange(self.w)[None, :] % 4]
        for i, (r, kind, _ol) in enumerate(self.mats, start=1):
            mask = self.mat == i
            if not mask.any():
                continue
            n = len(r)
            if kind == "glow":
                idx = np.full(mask.shape, n - 1)
                idx = np.clip(idx - (self.bias < -0.2), 0, n - 1)
            else:
                f = np.clip(v, 0, 1.0) * (n - 0.01) + (by - 0.5) * dither
                idx = np.clip(np.floor(f), 0, n - 1).astype(int)
            pal_arr = np.array(r, np.uint8)
            img[mask, :3] = pal_arr[idx[mask]]
            img[mask, 3] = 255
        if outline:
            self._outline(img, outline_color)
        return img

    def _outline(self, img, outline_color):
        filled = self.mat > 0
        H, W = filled.shape
        out = np.zeros_like(filled)
        src = np.zeros((H, W), np.int16)
        for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
            sh = np.zeros_like(filled)
            ms = np.zeros_like(self.mat)
            ys = slice(max(dy, 0), H + min(dy, 0))
            yd = slice(max(-dy, 0), H + min(-dy, 0))
            xs = slice(max(dx, 0), W + min(dx, 0))
            xd = slice(max(-dx, 0), W + min(-dx, 0))
            sh[yd, xd] = filled[ys, xs]
            ms[yd, xd] = self.mat[ys, xs]
            new = sh & ~filled & ~out
            src[new] = ms[new]
            out |= new
        for i, (r, kind, ol) in enumerate(self.mats, start=1):
            mask = out & (src == i)
            if not mask.any():
                continue
            col = ol or outline_color or darker(r[0], 0.7)
            img[mask, :3] = col
            img[mask, 3] = 255

    def to_image(self, **kw):
        arr = self.shade(**kw)
        img = Image.fromarray(arr, "RGBA")
        if self.under:
            base = Image.new("RGBA", img.size, (0, 0, 0, 0))
            for u in self.under:
                base.alpha_composite(u)
            base.alpha_composite(img)
            img = base
        return img


def _point_in_poly(xs, ys, pts):
    inside = np.zeros(xs.shape, bool)
    n = len(pts)
    j = n - 1
    for i in range(n):
        xi, yi = pts[i]
        xj, yj = pts[j]
        cond = ((yi > ys) != (yj > ys))
        with np.errstate(divide="ignore", invalid="ignore"):
            xint = (xj - xi) * (ys - yi) / ((yj - yi) if yj != yi else 1e-9) + xi
        inside ^= cond & (xs < xint)
        j = i
    return inside


# ---------------------------------------------------------------------------
# Image helpers
# ---------------------------------------------------------------------------
def shadow_ellipse(w, h, cx, cy, rx, ry, alpha=96, color=(14, 24, 12)):
    """Soft ground shadow: a solid core and a dithered rim (no blur)."""
    ys, xs = np.mgrid[0:h, 0:w]
    d = ((xs + 0.5 - cx) / rx) ** 2 + ((ys + 0.5 - cy) / ry) ** 2
    by = BAYER4[ys % 4, xs % 4]
    a = np.zeros((h, w), np.uint8)
    a[d <= 0.62] = alpha
    rim = (d > 0.62) & (d <= 1.0)
    a[rim & (by < (1.0 - d) * 2.2)] = int(alpha * 0.7)
    arr = np.zeros((h, w, 4), np.uint8)
    arr[..., 0], arr[..., 1], arr[..., 2] = color
    arr[..., 3] = a
    return Image.fromarray(arr, "RGBA")


def add_outline(img, color=None, darken=0.45):
    """Selective outline around an RGBA image: each new border pixel takes a
    darkened version of the colour it borders."""
    arr = np.array(img)
    a = arr[..., 3] > 0
    H, W = a.shape
    out = arr.copy()
    done = a.copy()
    for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
        ys = slice(max(dy, 0), H + min(dy, 0))
        yd = slice(max(-dy, 0), H + min(-dy, 0))
        xs = slice(max(dx, 0), W + min(dx, 0))
        xd = slice(max(-dx, 0), W + min(-dx, 0))
        sh = np.zeros_like(a)
        sh[yd, xd] = a[ys, xs]
        col = np.zeros_like(arr)
        col[yd, xd] = arr[ys, xs]
        new = sh & ~done
        if color is not None:
            out[new, :3] = color
        else:
            out[new, :3] = (col[new, :3] * darken).astype(np.uint8)
        out[new, 3] = 255
        done |= new
    return Image.fromarray(out, "RGBA")


def quantize(img, colors=64):
    """Limit an RGBA image to a palette (pixel-art consistency), alpha kept
    binary except for shadow pixels, which keep their alpha."""
    arr = np.array(img)
    alpha = arr[..., 3]
    rgbimg = Image.fromarray(arr[..., :3], "RGB")
    q = rgbimg.quantize(colors=colors, method=Image.Quantize.MEDIANCUT,
                        dither=Image.Dither.NONE).convert("RGB")
    out = np.dstack([np.array(q), alpha])
    return Image.fromarray(out.astype(np.uint8), "RGBA")


def save(img, path):
    path = Path(path)
    path.parent.mkdir(parents=True, exist_ok=True)
    img.save(path)
    return img


def rng(seed):
    return random.Random(seed)
