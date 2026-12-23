#!/usr/bin/env python3
"""Terrain atlas and nature props (2x art rework).

Tiles: isometric diamond 128x64 (shown at 64x32 in the world: the Terrain
node is scaled 0.5), atlas region 144x80 = diamond + 8 px ragged fringe on
every side. The base texture of each terrain is periodic over the iso
lattice (neighbours at +-64, +-32), so equal tiles and all variants of one
terrain join without seams; variants differ only in details at least 14 px
inside the diamond.

Props (pivot = ground contact point, Sprite2D.offset = -pivot, scale 0.5):
  tree_broadleaf_a/b 96x128 (48,114) | tree_pine_a 80x128 (40,116)
  bush_a 52x40 (26,32) | rock_large 64x48 (32,40) | rock_small 40x30 (20,22)
  tree_stump 44x28 (22,20) | dead_tree_a/b 72x112 (36,100)
  rock_rubble 40x24 (20,16)
Run:  python3 tools/art/generate_terrain_art.py
"""
import math
import random

import numpy as np
from PIL import Image

from ac_kit import (BAYER4, OUT_ENV, OUT_TILES, P, Raster, add_outline, ramp, rgb, save,
                    shadow_ellipse)

TW, TH = 128, 64
PAD = 8
REG_W, REG_H = TW + 2 * PAD, TH + 2 * PAD
LATTICE = [(64 * k + 64 * l, 32 * k - 32 * l) for k in range(-2, 3) for l in range(-2, 3)]


def half_width(ty):
    return 2 * ty + 1 if ty < 32 else 2 * (63 - ty) + 1


def edge_dist(tx, ty):
    return abs(tx + 0.5 - 64) - half_width(ty)


# ---------------------------------------------------------------------------
# periodic noise over the iso lattice (numpy)
# ---------------------------------------------------------------------------
def _lattice_ab(xs, ys):
    a = (xs + 0.5) / 128.0 + (ys + 0.5) / 64.0
    b = (xs + 0.5) / 128.0 - (ys + 0.5) / 64.0
    return a, b


def torus_noise(rng, g, xs, ys):
    v = np.array([[rng.random() for _ in range(g)] for _ in range(g)])
    a, b = _lattice_ab(xs, ys)
    u, w = (a % 1.0) * g, (b % 1.0) * g
    i, j = np.floor(u).astype(int), np.floor(w).astype(int)
    fu, fw = u - i, w - j
    fu, fw = fu * fu * (3 - 2 * fu), fw * fw * (3 - 2 * fw)
    v00 = v[i % g, j % g]
    v10 = v[(i + 1) % g, j % g]
    v01 = v[i % g, (j + 1) % g]
    v11 = v[(i + 1) % g, (j + 1) % g]
    return (v00 * (1 - fu) + v10 * fu) * (1 - fw) + (v01 * (1 - fu) + v11 * fu) * fw


def fbm(rng, xs, ys, grids=(4, 8, 16, 32), weights=(0.45, 0.28, 0.17, 0.10)):
    out = np.zeros(xs.shape)
    for g, wgt in zip(grids, weights):
        out += torus_noise(rng, g, xs, ys) * wgt
    return out / sum(weights)


# ---------------------------------------------------------------------------
# tile canvas
# ---------------------------------------------------------------------------
class Tile:
    def __init__(self, seed):
        self.rng = random.Random(seed)
        ys, xs = np.mgrid[0:REG_H, 0:REG_W]
        self.xs, self.ys = xs - PAD, ys - PAD          # diamond coordinates
        self.col = np.zeros((REG_H, REG_W, 3), np.uint8)
        self.detail_mask = np.zeros((REG_H, REG_W), bool)

    def fill(self, tones, field, contrast=1.0, dither=0.6):
        """Map a 0..1 field onto a colour ramp with ordered dithering."""
        by = BAYER4[(self.ys + PAD) % 4, (self.xs + PAD) % 4]
        n = len(tones)
        f = np.clip((field - 0.5) * contrast + 0.5, 0, 0.999) * n + (by - 0.5) * dither
        idx = np.clip(np.floor(f), 0, n - 1).astype(int)
        self.col[:] = np.array(tones, np.uint8)[idx]

    def put(self, x, y, c):
        """Periodic pixel: drawn on every lattice copy (base texture)."""
        for dx, dy in LATTICE:
            X, Y = int(x + dx) + PAD, int(y + dy) + PAD
            if 0 <= X < REG_W and 0 <= Y < REG_H:
                self.col[Y, X] = c

    def put_detail(self, x, y, c):
        """Variant detail: only well inside the diamond."""
        x, y = int(x), int(y)
        if 0 <= y < TH and edge_dist(x, y) <= -14:
            self.col[y + PAD, x + PAD] = c

    def rand_core(self, rng=None, margin=0):
        rng = rng or self.rng
        while True:
            x, y = rng.randrange(TW), rng.randrange(TH)
            if edge_dist(x, y) <= -margin:
                return x, y

    def render(self, amp, fseed):
        img = np.zeros((REG_H, REG_W, 4), np.uint8)
        img[..., :3] = self.col
        frng = random.Random(fseed)
        # ragged fringe: value noise on a 5 px grid
        g = 5
        cw, ch = REG_W // g + 3, REG_H // g + 3
        coarse = np.array([[frng.random() for _ in range(cw)] for _ in range(ch)])
        ys, xs = np.mgrid[0:REG_H, 0:REG_W]
        gx, gy = xs / g, ys / g
        i, j = gx.astype(int), gy.astype(int)
        fx, fy = gx - i, gy - j
        top = coarse[j, i] * (1 - fx) + coarse[j, i + 1] * fx
        bot = coarse[j + 1, i] * (1 - fx) + coarse[j + 1, i + 1] * fx
        fn = np.clip((top * (1 - fy) + bot * fy) * 1.5 - 0.25, 0, None)
        tx, ty = self.xs, self.ys
        hw = np.where(ty < 32, 2 * ty + 1, 2 * (63 - ty) + 1)
        e = np.abs(tx + 0.5 - 64) - hw
        core = (ty >= 0) & (ty < 64) & (e <= 0)
        fringe = (~core) & (e <= amp * fn)
        # fringe beyond the top/bottom rows: measure vertical distance too
        vy = np.where(ty < 0, -ty, np.where(ty >= 64, ty - 63, 0))
        fringe &= vy * 2 <= amp * fn + 1
        alpha = core | (fringe if amp > 0 else False)
        img[..., 3] = np.where(alpha, 255, 0)
        return Image.fromarray(img, "RGBA")


# ---------------------------------------------------------------------------
# palettes
# ---------------------------------------------------------------------------
GRASS = ramp("#2e5223", "#38602a", "#45722f", "#518134", "#5e923b", "#73a446", "#8ab656", "#a2c766")
FOREST = ramp("#1c3419", "#24401f", "#2d4e25", "#365c2b", "#416c31", "#4f7c38", "#5f8c40", "#709c4a")
DIRT = ramp("#3e2e22", "#4f3a2a", "#634833", "#77583d", "#8a6a4a", "#9e7e5a", "#b2936c")
PEBBLE = ramp("#4e4a44", "#6f6a60", "#8d887c", "#aaa496", "#c4bfb2")
SAND = ramp("#8a7449", "#9c8657", "#b19b67", "#c2ad77", "#d1bd88", "#ddcc9c", "#e8dcb2")
WATER = ramp("#12304a", "#183a55", "#1e4964", "#245a74", "#2b6b83", "#357c92")
FOAM = ramp("#4a93a6", "#7dbfc8", "#b8e2e4")
PLAINS = ramp("#5c6428", "#6c7432", "#7d8638", "#8e9640", "#a0a64a", "#b5b55a", "#ccc672", "#ddd88c")
ROCKY = ramp("#33302c", "#3f3c37", "#4d4a44", "#5c5850", "#6b665c", "#7a7468", "#8c867a", "#a09a8e")
ASH = ramp("#211e1d", "#2c2928", "#383432", "#433e3b", "#4f4945", "#5c5550", "#6b635d")
FLOWERS = [ramp("#9a9480", "#e8e2c8", "#ffffff"), ramp("#8a6a1a", "#e3c55a", "#fff0a0"),
           ramp("#6a1e2a", "#b6475a", "#e07a8a"), ramp("#2a3a7a", "#5a74c8", "#9ab0f0")]


def blade(t, x, y, tones, h, put, lean=0):
    """A grass blade: dark base, lit tip (light from the top-left)."""
    n = len(tones)
    for k in range(h):
        c = tones[min(n - 1, 1 + k * (n - 2) // max(h - 1, 1))]
        put(x + (lean if k >= h // 2 else 0), y - k, c)


def tuft(t, rng, x, y, tones, put, size=3):
    for k in range(size):
        dx = k * 2 - size + 1
        blade(t, x + dx, y, tones, 2 + rng.randrange(3), put, lean=-1 if dx < 0 else (1 if dx > 0 else 0))


def pebble(t, x, y, pal, put, r=1):
    """Small shaded stone: highlight top-left, shadow bottom-right."""
    if r <= 1:
        put(x, y, pal[2]); put(x + 1, y, pal[1]); put(x, y - 1, pal[3]); put(x + 1, y + 1, pal[0])
        return
    for dy in range(-r, r + 1):
        for dx in range(-r - 1, r + 2):
            d = (dx / (r + 1)) ** 2 + (dy / r) ** 2
            if d <= 1:
                sh = -(dx * 0.6 + dy * 0.8) / (r + 1)
                i = int(np.clip(2 + sh * 2.2, 0, len(pal) - 1))
                put(x + dx, y + dy, pal[i])
    put(x + r + 1, y + r, pal[0])


def make_grass(variant, tones, seed, long_blades=False):
    t = Tile(seed)
    base = fbm(t.rng, t.xs, t.ys)
    t.fill(tones[1:7], base, contrast=1.35)
    # clumps of blades everywhere (periodic)
    for _ in range(150 if not long_blades else 120):
        x, y = t.rand_core()
        b = base[y + PAD, x + PAD]
        sub = tones[0:6] if b < 0.5 else tones[1:8]
        if long_blades:
            blade(t, x, y, sub, 3 + t.rng.randrange(4), t.put, lean=t.rng.choice((-1, 0, 1)))
        else:
            blade(t, x, y, sub, 2 + t.rng.randrange(3), t.put, lean=t.rng.choice((-1, 0, 0, 1)))
    for _ in range(26):
        x, y = t.rand_core()
        tuft(t, t.rng, x, y, tones[1:8], t.put, size=3 if not long_blades else 4)
    vr = random.Random(seed * 31 + variant)
    if variant == 1:                       # wild flowers
        for _ in range(9):
            x, y = t.rand_core(vr, 16)
            fl = FLOWERS[vr.randrange(len(FLOWERS) - (0 if tones is not PLAINS else 2))]
            t.put_detail(x, y + 1, tones[1])
            t.put_detail(x, y, fl[1]); t.put_detail(x - 1, y, fl[1]); t.put_detail(x + 1, y, fl[0])
            t.put_detail(x, y - 1, fl[2]); t.put_detail(x, y + 1, fl[0])
    elif variant == 2:                     # darker clover patch
        for y in range(TH):
            for x in range(TW):
                d = ((x - 64) / 26) ** 2 + ((y - 32) / 12) ** 2
                if d < 1 and vr.random() < 0.45 * (1 - d) + 0.1:
                    t.put_detail(x, y, tones[1] if vr.random() < 0.7 else tones[2])
        for _ in range(8):
            x, y = t.rand_core(vr, 20)
            t.put_detail(x, y, tones[4]); t.put_detail(x + 1, y, tones[3]); t.put_detail(x, y + 1, tones[3])
    elif variant == 3:                     # sunlit tufts and a pebble
        for _ in range(14):
            x, y = t.rand_core(vr, 16)
            tuft(t, vr, x, y, tones[3:8], t.put_detail, size=3)
        x, y = t.rand_core(vr, 22)
        pebble(t, x, y, PEBBLE, t.put_detail, r=2)
    return t


def make_forest(variant):
    t = make_grass(0, FOREST, 2002)
    leaves = [ramp("#3a2a14", "#5e4420", "#7a5a2a"), ramp("#4a3018", "#6e4420", "#8e5a2a"),
              ramp("#3a3a14", "#5a5a22", "#7a7a30")]
    for _ in range(28):                     # fallen leaves and needles (periodic)
        x, y = t.rand_core()
        lf = leaves[t.rng.randrange(3)]
        t.put(x, y, lf[1]); t.put(x + 1, y, lf[2]); t.put(x + 1, y + 1, lf[0])
    for _ in range(18):
        x, y = t.rand_core()
        for k in range(3):
            t.put(x + k, y - k // 2, ramp("#5a4420")[0])
    vr = random.Random(2002 + variant)
    if variant == 1:                        # mushrooms and moss
        for _ in range(4):
            x, y = t.rand_core(vr, 18)
            cap = ramp("#6a2a18", "#a8442a", "#d86a44")
            t.put_detail(x, y, rgb("#d8ccb0")); t.put_detail(x, y + 1, rgb("#a89c80"))
            for dx in (-1, 0, 1):
                t.put_detail(x + dx, y - 1, cap[1])
            t.put_detail(x - 1, y - 1, cap[2]); t.put_detail(x, y - 2, cap[2]); t.put_detail(x + 1, y - 1, cap[0])
        for _ in range(3):
            x0, y0 = t.rand_core(vr, 24)
            for k in range(30):
                t.put_detail(x0 + vr.randint(-5, 5), y0 + vr.randint(-2, 2), P["moss"][vr.randrange(2, 5)])
    return t


def make_dirt(variant):
    t = Tile(4001)
    base = fbm(t.rng, t.xs, t.ys)
    t.fill(DIRT[1:6], base, contrast=1.5)
    for _ in range(40):                      # clods and pebbles
        x, y = t.rand_core()
        if t.rng.random() < 0.55:
            pebble(t, x, y, PEBBLE, t.put, r=1)
        else:
            t.put(x, y, DIRT[5]); t.put(x + 1, y, DIRT[4]); t.put(x + 1, y + 1, DIRT[1]); t.put(x, y + 1, DIRT[2])
    for _ in range(7):                       # hairline cracks, wandering
        x, y = t.rand_core()
        for k in range(t.rng.randint(3, 6)):
            x += t.rng.choice((1, 2)) * t.rng.choice((-1, 1, 1))
            y += t.rng.choice((0, 1))
            t.put(x, y, DIRT[0])
    for _ in range(6):
        x, y = t.rand_core()
        pebble(t, x, y, PEBBLE, t.put, r=2)
    vr = random.Random(4001 + variant * 7)
    if variant == 1:                         # cart ruts along the road
        for i in range(-18, 19):
            for off, (dx, dy) in enumerate(((0, -6), (-4, 5))):
                x, y = 64 + i * 2 + dx, 32 + i + dy
                t.put_detail(x, y, DIRT[0]); t.put_detail(x + 1, y, DIRT[0])
                t.put_detail(x, y - 1, DIRT[1]); t.put_detail(x + 1, y + 1, DIRT[5])
    return t


def make_sand():
    t = Tile(5002)
    base = fbm(t.rng, t.xs, t.ys)
    a, b = _lattice_ab(t.xs, t.ys)
    ripple = 0.5 + 0.5 * np.sin((a * 6 + b * 2) * math.tau + base * 4)
    t.fill(SAND[1:6], base * 0.7 + ripple * 0.3, contrast=1.4)
    for _ in range(24):
        x, y = t.rand_core()
        t.put(x, y, SAND[0]); t.put(x + 1, y, SAND[6])
    for _ in range(6):
        x, y = t.rand_core()
        pebble(t, x, y, PEBBLE, t.put, r=1)
    return t


def make_water():
    t = Tile(6003)
    base = fbm(t.rng, t.xs, t.ys, grids=(4, 8, 16), weights=(0.5, 0.3, 0.2))
    a, b = _lattice_ab(t.xs, t.ys)
    swell = 0.5 + 0.5 * np.sin((a * 4 - b * 4) * math.tau + base * 5)
    t.fill(WATER[0:6], base * 0.6 + swell * 0.4, contrast=1.3, dither=0.8)
    for _ in range(16):                      # wave crests: short arcs, lit on top
        x, y = t.rand_core()
        ln = t.rng.randint(4, 9)
        for k in range(ln):
            yy = y - (1 if 1 <= k < ln - 1 else 0)
            t.put(x + k, yy, FOAM[0])
        t.put(x + ln // 2, y - 1, FOAM[1])
        for k in range(ln):
            t.put(x + k, y + 1, WATER[1])
    for _ in range(10):                      # glints
        x, y = t.rand_core()
        t.put(x, y, FOAM[2]); t.put(x + 1, y, FOAM[1])
    return t


def make_ground(tones, seed, variant, specks, rocks=False):
    t = Tile(seed)
    base = fbm(t.rng, t.xs, t.ys)
    t.fill(tones[1:6], base, contrast=1.5)
    for _ in range(44):
        x, y = t.rand_core()
        c = specks[t.rng.randrange(len(specks))]
        t.put(x, y, c)
        if t.rng.random() < 0.5:
            t.put(x + 1, y + 1, tones[0])
    if rocks:
        for _ in range(9):
            x, y = t.rand_core()
            pebble(t, x, y, tones[1:], t.put, r=t.rng.choice((1, 2, 2)))
        for _ in range(8):
            x, y = t.rand_core()
            for k in range(t.rng.randint(3, 6)):
                t.put(x + k * 2, y + k // 2, tones[0]); t.put(x + k * 2 + 1, y + k // 2, tones[0])
    vr = random.Random(seed * 7 + variant)
    if variant == 1:
        if rocks:
            for _ in range(3):
                x, y = t.rand_core(vr, 22)
                pebble(t, x, y, tones[1:], t.put_detail, r=3)
        else:                                # smouldering embers in the ash
            for _ in range(10):
                x, y = t.rand_core(vr, 16)
                t.put_detail(x, y, P["ember"][3]); t.put_detail(x + 1, y, P["ember"][1])
                t.put_detail(x, y - 1, P["ember"][2])
    return t


# Atlas order; scripts/world/terrain_types.gd uses the same column indices.
TILE_ORDER = [
    ("grass_0", lambda: make_grass(0, GRASS, 1001), 8, 11),
    ("grass_1", lambda: make_grass(1, GRASS, 1001), 8, 12),
    ("grass_2", lambda: make_grass(2, GRASS, 1001), 8, 13),
    ("grass_3", lambda: make_grass(3, GRASS, 1001), 8, 14),
    ("forest_0", lambda: make_forest(0), 8, 21),
    ("forest_1", lambda: make_forest(1), 8, 22),
    ("dirt_0", lambda: make_dirt(0), 6, 31),
    ("dirt_1", lambda: make_dirt(1), 6, 32),
    ("sand_0", make_sand, 6, 41),
    ("water_0", make_water, 0, 51),
    ("plains_0", lambda: make_grass(0, PLAINS, 3003, long_blades=True), 8, 61),
    ("plains_1", lambda: make_grass(1, PLAINS, 3003, long_blades=True), 8, 62),
    ("rocky_0", lambda: make_ground(ROCKY, 7007, 0, [ROCKY[6], ROCKY[0]], rocks=True), 6, 71),
    ("rocky_1", lambda: make_ground(ROCKY, 7007, 1, [ROCKY[6], ROCKY[0]], rocks=True), 6, 72),
    ("ash_0", lambda: make_ground(ASH, 8008, 0, [ASH[6], rgb("#1a1716"), rgb("#7a3a22")]), 6, 81),
    ("ash_1", lambda: make_ground(ASH, 8008, 1, [ASH[6], rgb("#1a1716"), rgb("#7a3a22")]), 6, 82),
]


def build_atlas():
    atlas = Image.new("RGBA", (REG_W * len(TILE_ORDER), REG_H), (0, 0, 0, 0))
    for i, (_name, fn, amp, fseed) in enumerate(TILE_ORDER):
        atlas.paste(fn().render(amp, fseed), (i * REG_W, 0))
    save(atlas, OUT_TILES / "terrain_atlas.png")
    return atlas


# ---------------------------------------------------------------------------
# Props
# ---------------------------------------------------------------------------
LEAF = ramp("#14281a", "#1b331c", "#264a24", "#33612c", "#467a33", "#5f9440", "#7fae4c", "#9cc460")
LEAF_B = ramp("#1e2a14", "#2a3a18", "#3a5020", "#4e6a2a", "#668436", "#82a044", "#a0b85a", "#bccf74")
PINE = ramp("#0e2016", "#132a1d", "#1b3a25", "#25492e", "#305a37", "#3f6d41", "#53834c", "#6a9858")
BARK = ramp("#22160f", "#33221a", "#4c3322", "#674630", "#7f5a3c", "#957050")
DEAD = ramp("#1e1a18", "#2e2826", "#423a36", "#584e48", "#6e645c", "#867a70")


def foliage(R, rng, clusters, mat, leaf_r=(2.0, 3.6), density=1.0):
    """Leafy mass: many small lit spheres inside bigger cluster spheres, so
    every clump reads lit on the top-left and dark underneath."""
    for (cx, cy, r) in clusters:
        n = int(r * r * 0.55 * density) + 6
        pts = []
        for _ in range(n):
            a = rng.random() * math.tau
            d = math.sqrt(rng.random()) * r
            pts.append((cx + math.cos(a) * d, cy + math.sin(a) * d * 0.85))
        pts.sort(key=lambda p: p[1])                    # back to front, top first
        for (x, y) in pts:
            lr = rng.uniform(*leaf_r)
            # leaves lower in the cluster are darker (self-shadowing)
            bias = -0.28 * ((y - (cy - r)) / (2 * r)) + 0.05 + rng.uniform(-0.05, 0.05)
            R.ellipse(x, y, lr, lr * 0.9, mat, bulge=0.9, bias=bias)


def make_broadleaf(seed, leaves=LEAF):
    rng = random.Random(seed)
    w, h, px, py = 96, 128, 48, 114
    R = Raster(w, h)
    bark = R.m(BARK)
    # trunk with root flare and two branches
    R.capsule((px, py - 2), (px - 1, py - 40), 4.2, 3.0, bark)
    R.capsule((px - 1, py - 4), (px - 7, py + 0.5), 2.0, 1.2, bark)
    R.capsule((px + 1, py - 4), (px + 7, py + 0.5), 2.0, 1.2, bark)
    R.capsule((px - 1, py - 34), (px - 14, py - 52), 2.2, 1.4, bark)
    R.capsule((px, py - 36), (px + 13, py - 56), 2.0, 1.3, bark)
    for k in range(5):                                   # bark grooves
        y = py - 8 - k * 6
        R.line((px - 1 + (k % 2), y), (px - 1 + (k % 2), y - 3), R.m(BARK[:2] * 2, "glow"), width=1)
    mat = R.m(leaves)
    clusters = [(px - 2, py - 62, 22), (px - 18, py - 54, 13), (px + 16, py - 56, 14),
                (px - 9, py - 76, 15), (px + 9, py - 74, 15), (px + 2, py - 86, 11),
                (px - 20 + rng.uniform(-2, 2), py - 66, 10), (px + 22, py - 66, 9)]
    foliage(R, rng, clusters, mat)
    img = R.to_image()
    out = Image.new("RGBA", (w, h))
    out.alpha_composite(shadow_ellipse(w, h, px + 8, py, 30, 8))
    out.alpha_composite(img)
    return out


def make_pine(seed):
    rng = random.Random(seed)
    w, h, px, py = 80, 128, 40, 116
    R = Raster(w, h)
    R.capsule((px, py - 1), (px, py - 30), 3.4, 2.4, R.m(BARK))
    mat = R.m(PINE)
    tiers = 7
    for k in range(tiers):
        top = py - 30 - k * 12.5 - 14
        base_y = py - 22 - k * 12.5
        half = 26 - k * 3.2
        # jagged tier skirt: alternating needle tips
        pts = [(px, top)]
        n = 9
        for i in range(n + 1):
            x = px + half - 2 * half * i / n
            y = base_y + (3.5 if i % 2 == 0 else 0) + rng.uniform(-0.8, 0.8) - abs(x - px) * 0.06
            pts.append((x, y))
        pts = [pts[0]] + pts[1:]
        R.poly(pts, mat, normal=(0, -0.2, 1), cyl=1.0, bias=-0.04 * (tiers - k) + 0.06)
        # needle texture: short darker strokes along the tier
        for _ in range(int(half * 1.2)):
            x = px + rng.uniform(-half * 0.8, half * 0.8)
            y = base_y - rng.uniform(1, 9) + abs(x - px) * 0.3
            if y > top + 3:
                R.line((x, y), (x + (1 if x > px else -1) * 1.5, y + 1.5), mat, width=1,
                       normal=(0.5 if x > px else -0.5, 0.5, 0.7), bias=-0.05)
    img = R.to_image()
    out = Image.new("RGBA", (w, h))
    out.alpha_composite(shadow_ellipse(w, h, px + 7, py, 24, 7))
    out.alpha_composite(img)
    return out


def make_bush(seed):
    rng = random.Random(seed)
    w, h, px, py = 52, 40, 26, 32
    R = Raster(w, h)
    mat = R.m(LEAF)
    foliage(R, rng, [(px - 6, py - 9, 9), (px + 6, py - 9, 9), (px, py - 15, 9)], mat, leaf_r=(1.8, 3.0))
    berries = R.m(ramp("#5a1218", "#a8303a", "#e0606a"))
    for _ in range(5):
        R.ellipse(px + rng.uniform(-11, 11), py - rng.uniform(6, 18), 1.1, 1.1, berries)
    img = R.to_image()
    out = Image.new("RGBA", (w, h))
    out.alpha_composite(shadow_ellipse(w, h, px + 4, py, 18, 5))
    out.alpha_composite(img)
    return out


def faceted_rock(R, rng, cx, cy, rx, ry, mat, height, moss=None, facets=7):
    """Low-poly boulder: a ring of facets around a top facet, each facet a
    flat polygon with its own normal (crisp, readable shading)."""
    ring = []
    for i in range(facets):
        a = math.tau * i / facets + rng.uniform(-0.25, 0.25)
        r = rng.uniform(0.82, 1.0)
        ring.append((cx + math.cos(a) * rx * r, cy + math.sin(a) * ry * r))
    top_c = (cx - rx * 0.12, cy - height)
    top = [((x - cx) * 0.55 + top_c[0], (y - cy) * 0.5 + top_c[1]) for x, y in ring]
    for i in range(facets):
        j = (i + 1) % facets
        a0, a1 = ring[i], ring[j]
        b0, b1 = top[i], top[j]
        mx = (a0[0] + a1[0]) / 2 - cx
        my = (a0[1] + a1[1]) / 2 - cy
        ln = math.hypot(mx / rx, my / ry) or 1
        n = (mx / rx / ln * 0.8, my / ry / ln * 0.8 - 0.1, 0.55)
        R.poly([a0, a1, b1, b0], mat, normal=n)
    R.poly(top, mat, normal=(-0.15, -0.35, 0.95))
    if moss:
        for _ in range(int(rx * 1.5)):
            x = top_c[0] + rng.uniform(-rx * 0.45, rx * 0.35)
            y = top_c[1] + rng.uniform(-ry * 0.3, ry * 0.25)
            R.ellipse(x, y, rng.uniform(1.0, 2.2), rng.uniform(0.8, 1.4), moss, bulge=0.5)


def make_rock(seed, scale=1.0):
    rng = random.Random(seed)
    w, h = (64, 48) if scale >= 1 else (40, 30)
    px, py = (32, 40) if scale >= 1 else (20, 22)
    R = Raster(w, h)
    st = R.m(P["stone"])
    moss = R.m("moss")
    faceted_rock(R, rng, px - 1, py - 6 * scale, 22 * scale, 10 * scale, st, 16 * scale, moss=moss, facets=8)
    if scale >= 1:
        faceted_rock(R, rng, px + 15, py - 2, 8, 4, st, 6, facets=6)
    out = Image.new("RGBA", (w, h))
    out.alpha_composite(shadow_ellipse(w, h, px + 5 * scale, py - 1, 26 * scale, 7 * scale))
    out.alpha_composite(R.to_image())
    return out


def make_stump():
    w, h, px, py = 44, 28, 22, 20
    R = Raster(w, h)
    bark = R.m(BARK)
    R.capsule((px, py - 2), (px, py - 8), 7.5, 7.0, bark, flat=0.3)
    R.capsule((px - 6, py - 1), (px - 11, py + 1.5), 2.2, 1.2, bark)
    R.capsule((px + 6, py - 1), (px + 11, py + 1.5), 2.2, 1.2, bark)
    wood = R.m(ramp("#6e5034", "#9a7650", "#c09a6c", "#d8b886"))
    R.ellipse(px, py - 11, 6.5, 3.0, wood, bulge=0.2)
    rings = R.m(ramp("#7a5a3a", "#8a6a44"), "glow")
    R.ellipse(px, py - 11, 3.5, 1.5, rings, bulge=0.1)
    R.ellipse(px, py - 11, 2.4, 0.9, wood, bulge=0.1)
    R.dot(px, py - 11, rings)
    out = Image.new("RGBA", (w, h))
    out.alpha_composite(shadow_ellipse(w, h, px + 4, py, 14, 4))
    out.alpha_composite(R.to_image())
    return out


def make_dead_tree(seed):
    rng = random.Random(seed)
    w, h, px, py = 72, 112, 36, 100
    R = Raster(w, h)
    m = R.m(DEAD)

    def branch(p, a, length, r, depth):
        end = (p[0] + math.sin(math.radians(a)) * length, p[1] - math.cos(math.radians(a)) * length)
        R.capsule(p, end, r, max(0.6, r * 0.6), m)
        if depth > 0:
            for da in (-28 - rng.uniform(0, 14), 24 + rng.uniform(0, 14)):
                if rng.random() < 0.9:
                    branch(end, a + da, length * rng.uniform(0.55, 0.75), r * 0.62, depth - 1)

    R.capsule((px - 6, py), (px, py - 6), 2.2, 3.0, m)
    R.capsule((px + 6, py + 0.5), (px, py - 6), 2.0, 3.0, m)
    branch((px, py - 2), rng.uniform(-6, 6), 34, 4.0, 3)
    ember = R.m("ember", "glow")
    for _ in range(3):
        R.dot(px + rng.uniform(-2, 2), py - rng.uniform(8, 30), ember)
    out = Image.new("RGBA", (w, h))
    out.alpha_composite(shadow_ellipse(w, h, px + 6, py, 18, 5))
    out.alpha_composite(R.to_image())
    return out


def make_rubble():
    rng = random.Random(55)
    w, h, px, py = 40, 24, 20, 16
    R = Raster(w, h)
    st = R.m(P["stone"])
    for (dx, dy, r) in ((-7, 0, 5), (5, 1, 6), (0, -3, 4), (10, -2, 3), (-12, 2, 3)):
        faceted_rock(R, rng, px + dx, py + dy, r, r * 0.55, st, r * 0.7, facets=5)
    out = Image.new("RGBA", (w, h))
    out.alpha_composite(shadow_ellipse(w, h, px + 3, py + 1, 17, 5))
    out.alpha_composite(R.to_image())
    return out


def build_props():
    save(make_broadleaf(7), OUT_ENV / "tree_broadleaf_a.png")
    save(make_broadleaf(19, LEAF_B), OUT_ENV / "tree_broadleaf_b.png")
    save(make_pine(23), OUT_ENV / "tree_pine_a.png")
    save(make_bush(31), OUT_ENV / "bush_a.png")
    save(make_rock(41, 1.0), OUT_ENV / "rock_large.png")
    save(make_rock(43, 0.6), OUT_ENV / "rock_small.png")
    save(make_stump(), OUT_ENV / "tree_stump.png")
    save(make_dead_tree(3), OUT_ENV / "dead_tree_a.png")
    save(make_dead_tree(8), OUT_ENV / "dead_tree_b.png")
    save(make_rubble(), OUT_ENV / "rock_rubble.png")


def main():
    build_atlas()
    build_props()
    print("terrain atlas: %d tiles of %dx%d; props written" % (len(TILE_ORDER), REG_W, REG_H))


if __name__ == "__main__":
    main()
