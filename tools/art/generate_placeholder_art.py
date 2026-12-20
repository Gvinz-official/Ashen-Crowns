#!/usr/bin/env python3
"""Procedural PLACEHOLDER pixel art for ASHEN CROWNS (Milestone 0 vertical slice).

These sprites are temporary (see docs/ART_STYLE_GUIDE.md, section "Asset list").
They follow the Visual Bible: 64x32 isometric diamond grid, top-left light,
colour-based outlines, restrained natural palette, no filtering.

Run from anywhere:  python3 tools/art/generate_placeholder_art.py
Outputs:
  assets/tilesets/terrain_atlas.png            (72x40 regions, see TILE_ORDER)
  assets/sprites/environment/*.png             (trees, bush, rocks)
"""
import math
import random
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parents[2]
OUT_TILES = ROOT / "assets" / "tilesets"
OUT_PROPS = ROOT / "assets" / "sprites" / "environment"

TILE_W, TILE_H = 64, 32
PAD = 4                       # fringe padding around the diamond
REG_W, REG_H = TILE_W + 2 * PAD, TILE_H + 2 * PAD   # 72x40 atlas region

LIGHT = (-0.55, -0.65, 0.52)  # top-left light, shared by every sprite
_l = math.sqrt(sum(c * c for c in LIGHT))
LIGHT = tuple(c / _l for c in LIGHT)


def rgb(h):
    h = h.lstrip("#")
    return tuple(int(h[i:i + 2], 16) for i in (0, 2, 4))


def pal(*hexes):
    return [rgb(h) for h in hexes]


# --------------------------------------------------------------------------
# Isometric diamond geometry (exact tessellating stepped diamond)
# Rows 0..15 have half-width 2*ty+1, rows 16..31 mirror. Neighbour tiles sit
# at (+-32, +-16) and partition the plane without gaps or overlaps.
# --------------------------------------------------------------------------
def half_width(ty):
    return 2 * ty + 1 if ty < 16 else 2 * (31 - ty) + 1


def edge_dist(tx, ty):
    """Horizontal distance (px) outside the diamond; <= 0 means inside."""
    return abs(tx + 0.5 - 32) - half_width(ty)


def in_core(tx, ty):
    return 0 <= ty < 32 and edge_dist(tx, ty) <= 0


def canon(tx, ty):
    """Map any plane pixel to its equivalent pixel inside the core diamond."""
    for k in range(-3, 4):
        for l in range(-3, 4):
            x, y = tx + 32 * k + 32 * l, ty + 16 * k - 16 * l
            if in_core(x, y):
                return x, y
    raise ValueError((tx, ty))


CORE = [(x, y) for y in range(32) for x in range(64) if in_core(x, y)]
assert len(CORE) == 1024


class TorusNoise:
    """Value noise periodic over the iso lattice -> seamless tiles."""

    def __init__(self, rng, grid):
        self.g = grid
        self.v = [[rng.random() for _ in range(grid)] for _ in range(grid)]

    def at(self, tx, ty):
        a = (tx + 0.5) / 64 + (ty + 0.5) / 32
        b = (tx + 0.5) / 64 - (ty + 0.5) / 32
        u, w = (a % 1.0) * self.g, (b % 1.0) * self.g
        i, j = int(u), int(w)
        fu, fw = u - i, w - j
        fu, fw = fu * fu * (3 - 2 * fu), fw * fw * (3 - 2 * fw)
        g = self.g
        v00 = self.v[i % g][j % g]
        v10 = self.v[(i + 1) % g][j % g]
        v01 = self.v[i % g][(j + 1) % g]
        v11 = self.v[(i + 1) % g][(j + 1) % g]
        return (v00 * (1 - fu) + v10 * fu) * (1 - fw) + (v01 * (1 - fu) + v11 * fu) * fw


class TileCanvas:
    def __init__(self):
        self.base = {}     # canonical core pixel -> colour (periodic, seamless)
        self.detail = {}   # interior-only variant details (never wrapped)

    def put(self, tx, ty, c):
        self.base[canon(tx, ty)] = c

    def put_detail(self, tx, ty, c):
        if in_core(tx, ty) and edge_dist(tx, ty) <= -7:
            self.detail[(tx, ty)] = c

    def render(self, fringe_amp, fringe_seed):
        img = Image.new("RGBA", (REG_W, REG_H), (0, 0, 0, 0))
        px = img.load()
        frng = random.Random(fringe_seed)
        coarse = [[frng.random() for _ in range(REG_W // 3 + 2)] for _ in range(REG_H // 3 + 2)]
        fnoise = [[_coarse_at(coarse, x, y) for x in range(REG_W)] for y in range(REG_H)]
        for y in range(REG_H):
            for x in range(REG_W):
                tx, ty = x - PAD, y - PAD
                e = edge_dist(tx, ty)
                if 0 <= ty < 32 and e <= 0:
                    c = self.detail.get((tx, ty), self.base[(tx, ty)])
                elif fringe_amp > 0 and e <= fringe_amp * _fringe(fnoise, x, y):
                    c = self.base[canon(tx, ty)]
                else:
                    continue
                px[x, y] = c + (255,)
        return img


def _coarse_at(c, x, y):
    # Value noise on a 3px grid -> ragged edge forms clumps, not single pixels.
    gx, gy = x / 3.0, y / 3.0
    i, j = int(gx), int(gy)
    fx, fy = gx - i, gy - j
    top = c[j][i] * (1 - fx) + c[j][i + 1] * fx
    bot = c[j + 1][i] * (1 - fx) + c[j + 1][i + 1] * fx
    return top * (1 - fy) + bot * fy


def _fringe(n, x, y):
    return max(0.0, n[y][x] * 1.5 - 0.25)


def base_fill(canvas, rng, tones, weights, grids=(7, 15)):
    n1, n2 = TorusNoise(rng, grids[0]), TorusNoise(rng, grids[1])
    cum = []
    acc = 0.0
    for wgt in weights:
        acc += wgt
        cum.append(acc)
    for (x, y) in CORE:
        v = n1.at(x, y) * 0.65 + n2.at(x, y) * 0.35
        idx = next(i for i, c in enumerate(cum) if v <= c or i == len(cum) - 1)
        canvas.base[(x, y)] = tones[idx]


def rand_core(rng):
    return CORE[rng.randrange(len(CORE))]


# --------------------------------------------------------------------------
# Terrain tiles
# --------------------------------------------------------------------------
GRASS = pal("#38602a", "#45722f", "#518134", "#5e923b", "#73a446", "#8ab656")
FOREST = pal("#24401f", "#2d4e25", "#365c2b", "#416c31", "#4f7c38", "#5f8c40")
DIRT = pal("#4f3a2a", "#634833", "#77583d", "#8a6a4a", "#9e7e5a")
PEBBLE = pal("#6f6a60", "#8d887c", "#aaa496")
SAND = pal("#9c8657", "#b19b67", "#c2ad77", "#d1bd88", "#ddcc9c")
WATER = pal("#183a55", "#1e4964", "#245a74", "#2b6b83", "#4a93a6", "#7dbfc8")
FLOWER = pal("#e8e2c8", "#e3c55a", "#b6475a")


def grass_tufts(canvas, rng, tones, count, put):
    dark, mid, light = tones[1], tones[3], tones[5]
    for _ in range(count):
        x, y = rand_core(rng)
        put(x, y, dark)
        put(x - 1, y - 1, mid)
        put(x + 1, y - 1, light)
        if rng.random() < 0.5:
            put(x, y - 1, mid)


def make_grass(variant, tones, seed_base):
    rng = random.Random(seed_base)            # identical base for every variant
    c = TileCanvas()
    base_fill(c, rng, tones[1:5], [0.12, 0.58, 0.25, 0.05])
    grass_tufts(c, rng, tones, 34, c.put)
    vr = random.Random(seed_base * 31 + variant)
    if variant == 1:      # wild flowers
        for _ in range(5):
            x, y = rand_core(vr)
            col = FLOWER[vr.randrange(2)]
            c.put_detail(x, y, col)
            c.put_detail(x + 1, y, tones[1])
    elif variant == 2:    # darker clover patch
        cx, cy = 32, 16
        for (x, y) in CORE:
            if ((x - cx) / 11) ** 2 + ((y - cy) / 5) ** 2 < 1 and vr.random() < 0.3:
                c.put_detail(x, y, tones[1])
    elif variant == 3:    # sunlit tufts
        grass_tufts(c, vr, [tones[0], tones[2], tones[3], tones[4], tones[5], tones[5]], 10, c.put_detail)
    return c


def make_dirt(variant):
    rng = random.Random(4001)
    c = TileCanvas()
    base_fill(c, rng, DIRT[1:5], [0.2, 0.45, 0.28, 0.07])
    for _ in range(14):                                   # pebbles
        x, y = rand_core(rng)
        c.put(x, y, PEBBLE[1])
        c.put(x + 1, y, PEBBLE[0])
        c.put(x, y - 1, PEBBLE[2])
    for _ in range(6):                                    # small cracks / ruts
        x, y = rand_core(rng)
        for i in range(rng.randint(2, 4)):
            c.put(x + i * 2, y + i, DIRT[0])
            c.put(x + i * 2 + 1, y + i, DIRT[0])
    vr = random.Random(4001 + variant * 7)
    if variant == 1:                                      # cart tracks
        for i in range(-8, 9):
            c.put_detail(32 + i * 2, 13 + i, DIRT[0])
            c.put_detail(33 + i * 2, 13 + i, DIRT[0])
            c.put_detail(30 + i * 2, 18 + i, DIRT[0])
            c.put_detail(31 + i * 2, 18 + i, DIRT[0])
    return c


def make_sand():
    rng = random.Random(5002)
    c = TileCanvas()
    base_fill(c, rng, SAND[1:5], [0.15, 0.45, 0.3, 0.1])
    for _ in range(10):
        x, y = rand_core(rng)
        c.put(x, y, SAND[0])
        c.put(x + 1, y, SAND[4])
    return c


def make_water():
    rng = random.Random(6003)
    c = TileCanvas()
    base_fill(c, rng, WATER[0:4], [0.06, 0.6, 0.3, 0.04], grids=(8, 16))
    for _ in range(4):                                    # light ripples
        x, y = rand_core(rng)
        ln = rng.randint(2, 4)
        for i in range(ln):
            c.put(x + i, y, WATER[4])
        c.put(x + 1, y - 1, WATER[5])
    return c


PLAINS = pal("#6c7432", "#7d8638", "#8e9640", "#a0a64a", "#b5b55a", "#ccc672")
ROCKY = pal("#3f3c37", "#4d4a44", "#5c5850", "#6b665c", "#7a7468", "#8c867a")
ASH = pal("#2c2928", "#383432", "#433e3b", "#4f4945", "#5c5550", "#6b635d")


def make_ground(tones, seed, variant, specks):
    """Generic bare ground (rocky, ash): noise base + small specks."""
    rng = random.Random(seed)
    c = TileCanvas()
    base_fill(c, rng, tones[1:5], [0.15, 0.5, 0.28, 0.07])
    for _ in range(18):
        x, y = rand_core(rng)
        col = specks[rng.randrange(len(specks))]
        c.put(x, y, col)
        if rng.random() < 0.5:
            c.put(x + 1, y, tones[0])
    vr = random.Random(seed * 7 + variant)
    if variant == 1:
        for _ in range(9):
            x, y = rand_core(vr)
            c.put_detail(x, y, tones[5])
            c.put_detail(x + 1, y, tones[0])
            c.put_detail(x, y - 1, tones[4])
    return c


# Atlas order; scripts/world/terrain_types.gd uses the same column indices.
TILE_ORDER = [
    ("grass_0", lambda: make_grass(0, GRASS, 1001), 4, 11),
    ("grass_1", lambda: make_grass(1, GRASS, 1001), 4, 12),
    ("grass_2", lambda: make_grass(2, GRASS, 1001), 4, 13),
    ("grass_3", lambda: make_grass(3, GRASS, 1001), 4, 14),
    ("forest_0", lambda: make_grass(0, FOREST, 2002), 4, 21),
    ("forest_1", lambda: make_grass(3, FOREST, 2002), 4, 22),
    ("dirt_0", lambda: make_dirt(0), 3, 31),
    ("dirt_1", lambda: make_dirt(1), 3, 32),
    ("sand_0", make_sand, 3, 41),
    ("water_0", make_water, 0, 51),
    ("plains_0", lambda: make_grass(0, PLAINS, 3003), 4, 61),
    ("plains_1", lambda: make_grass(1, PLAINS, 3003), 4, 62),
    ("rocky_0", lambda: make_ground(ROCKY, 7007, 0, [ROCKY[5], ROCKY[0]]), 3, 71),
    ("rocky_1", lambda: make_ground(ROCKY, 7007, 1, [ROCKY[5], ROCKY[0]]), 3, 72),
    ("ash_0", lambda: make_ground(ASH, 8008, 0, [ASH[5], rgb("#1e1b1a"), rgb("#7a3a22")]), 3, 81),
    ("ash_1", lambda: make_ground(ASH, 8008, 1, [ASH[5], rgb("#1e1b1a"), rgb("#7a3a22")]), 3, 82),
]


def build_atlas():
    atlas = Image.new("RGBA", (REG_W * len(TILE_ORDER), REG_H), (0, 0, 0, 0))
    for i, (_name, fn, amp, fseed) in enumerate(TILE_ORDER):
        atlas.paste(fn().render(amp, fseed), (i * REG_W, 0))
    OUT_TILES.mkdir(parents=True, exist_ok=True)
    atlas.save(OUT_TILES / "terrain_atlas.png")
    return atlas


# --------------------------------------------------------------------------
# Props (trees, bushes, rocks). Pivot = ground contact point, documented in
# the matching .tscn via Sprite2D.offset.
# --------------------------------------------------------------------------
LEAF = pal("#1b331c", "#264a24", "#33612c", "#467a33", "#5f9440", "#7fae4c")
PINE = pal("#132a1d", "#1b3a25", "#25492e", "#305a37", "#3f6d41", "#53834c")
BARK = pal("#33221a", "#4c3322", "#674630", "#7f5a3c")
STONE = pal("#363a3e", "#4c5156", "#666c70", "#81878a", "#9ea4a5", "#bcc1c0")
MOSS = pal("#4d6a33", "#62803c")
SHADOW = (14, 24, 12, 96)


def new_sprite(w, h):
    img = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    return img, img.load()


def draw_shadow(px, w, h, cx, cy, rx, ry):
    for y in range(h):
        for x in range(w):
            if ((x + 0.5 - cx) / rx) ** 2 + ((y + 0.5 - cy) / ry) ** 2 <= 1:
                px[x, y] = SHADOW


def shade_index(n, tones, bias=0.0):
    d = n[0] * LIGHT[0] + n[1] * LIGHT[1] + n[2] * LIGHT[2] + bias
    t = max(0.0, min(0.999, (d + 0.35) / 1.25))
    return int(t * len(tones))


def clump_layer(px, w, h, clumps, tones, rng, top_y, bottom_y):
    """Render overlapping shaded spheres (leaf clumps) with colour outlines."""
    mask = {}
    for y in range(h):
        for x in range(w):
            best = None
            for (cx, cy, r, cz) in clumps:
                dx, dy = (x + 0.5 - cx) / r, (y + 0.5 - cy) / r
                dd = dx * dx + dy * dy
                if dd <= 1:
                    z = cz + math.sqrt(1 - dd) * r
                    if best is None or z > best[0]:
                        best = (z, dx, dy, math.sqrt(1 - dd))
            if best:
                grad = 0.18 - 0.36 * (y - top_y) / max(1, bottom_y - top_y)
                jitter = (rng.random() - 0.5) * 0.22
                i = shade_index((best[1], best[2], best[3]), tones, grad + jitter)
                mask[(x, y)] = i
    for (x, y), i in mask.items():
        below = (x, y + 1) not in mask
        right = (x + 1, y) not in mask
        left = (x - 1, y) not in mask
        if below:
            i = 0
        elif right:
            i = min(i, 1)
        elif left and i > 2:
            i -= 1
        px[x, y] = tones[i] + (255,)
    return mask


def draw_trunk(px, x0, x1, y0, y1, flare=True):
    for y in range(y0, y1 + 1):
        ext = 1 if (flare and y >= y1 - 1) else 0
        for x in range(x0 - ext, x1 + ext + 1):
            rel = (x - (x0 - ext)) / max(1, (x1 + ext) - (x0 - ext))
            idx = 3 if rel < 0.25 else 2 if rel < 0.6 else 1
            if x == x1 + ext:
                idx = 0
            px[x, y] = BARK[idx] + (255,)


def make_broadleaf(seed):
    rng = random.Random(seed)
    w, h = 48, 64
    img, px = new_sprite(w, h)
    bx, by = 24, 57                       # pivot
    draw_shadow(px, w, h, bx + 4, by, 15, 4.5)
    draw_trunk(px, bx - 2, bx + 1, by - 13, by)
    ccx, ccy = bx, by - 28
    clumps = [(ccx, ccy, 13, 0)]
    for _ in range(13):
        ang = rng.random() * math.tau
        rad = rng.uniform(5, 11)
        cx = ccx + math.cos(ang) * rad * 1.2
        cy = ccy + math.sin(ang) * rad * 0.85
        r = rng.uniform(6, 8.5)
        clumps.append((cx, cy, r, (cy - ccy) * 0.6 + 2))
    clump_layer(px, w, h, clumps, LEAF, rng, ccy - 20, ccy + 16)
    return img, (bx, by)


def make_pine(seed):
    rng = random.Random(seed)
    w, h = 40, 64
    img, px = new_sprite(w, h)
    bx, by = 20, 58
    draw_shadow(px, w, h, bx + 4, by, 12, 4)
    draw_trunk(px, bx - 1, bx + 1, by - 7, by)
    tiers = [(by - 26, by - 5, 15), (by - 36, by - 16, 12), (by - 45, by - 27, 9), (by - 54, by - 37, 5.5)]
    for (yt, yb, rx) in tiers:            # bottom tier first, upper tiers overlap
        teeth = [rng.randint(0, 2) for _ in range(w)]
        for y in range(yt, yb + 1):
            t = (y - yt) / (yb - yt)
            hw = rx * (0.15 + 0.85 * t)
            for x in range(w):
                dx = x + 0.5 - bx
                if abs(dx) > hw:
                    continue
                if y > yb - teeth[x]:
                    continue
                nx = dx / max(hw, 1)
                n = (nx * 0.85, -0.35 + t * 0.5, 0.6)
                i = shade_index(n, PINE, 0.15 - 0.25 * t + (rng.random() - 0.5) * 0.2)
                if abs(dx) > hw - 1 and dx > 0:
                    i = min(i, 1)
                if y >= yb - teeth[x] - 0 and y == yb - teeth[x]:
                    i = 0
                px[x, y] = PINE[i] + (255,)
    return img, (bx, by)


def make_bush(seed):
    rng = random.Random(seed)
    w, h = 26, 20
    img, px = new_sprite(w, h)
    bx, by = 13, 16
    draw_shadow(px, w, h, bx + 2, by, 11, 3)
    clumps = [(bx - 4, by - 6, 5.5, 0), (bx + 4, by - 6, 5, 0), (bx, by - 9, 6, -1), (bx + 1, by - 4, 4.5, 3)]
    clump_layer(px, w, h, clumps, LEAF, rng, by - 15, by)
    return img, (bx, by)


def make_rock(seed, scale=1.0):
    rng = random.Random(seed)
    w, h = int(30 * scale) + 2, int(22 * scale) + 2
    img, px = new_sprite(w, h)
    bx, by = w // 2, h - 4
    draw_shadow(px, w, h, bx + 3, by, 13 * scale, 3.5 * scale)
    blobs = [(bx - 2 * scale, by - 6 * scale, 9 * scale, 6.5 * scale),
             (bx + 5 * scale, by - 4 * scale, 6 * scale, 4.5 * scale),
             (bx - 7 * scale, by - 3 * scale, 4.5 * scale, 3.5 * scale)]
    mask = {}
    for y in range(h):
        for x in range(w):
            for (cx, cy, rx, ry) in blobs:
                dx, dy = (x + 0.5 - cx) / rx, (y + 0.5 - cy) / ry
                dd = dx * dx + dy * dy
                if dd <= 1:
                    nz = math.sqrt(1 - dd)
                    # facet the normal for a chiselled look
                    n = (round(dx * 2) / 2, round(dy * 2) / 2 - 0.2, nz)
                    i = shade_index(n, STONE, (rng.random() - 0.5) * 0.15)
                    mask[(x, y)] = max(mask.get((x, y), 0), i)
                    break
    for (x, y), i in mask.items():
        if (x, y + 1) not in mask:
            i = 0
        elif (x + 1, y) not in mask:
            i = min(i, 1)
        px[x, y] = STONE[i] + (255,)
    keys = list(mask)
    for _ in range(int(3 * scale)):       # cracks
        x, y = keys[rng.randrange(len(keys))]
        if (x + 1, y + 1) in mask:
            px[x, y] = STONE[1] + (255,)
            px[x + 1, y + 1] = STONE[1] + (255,)
    tops = [k for k in keys if (k[0], k[1] - 1) not in mask]
    for _ in range(int(3 * scale)):       # moss on top
        x, y = tops[rng.randrange(len(tops))]
        px[x, y] = MOSS[rng.randrange(2)] + (255,)
    return img, (bx, by)


PROPS = {
    "tree_broadleaf_a": lambda: make_broadleaf(7),
    "tree_broadleaf_b": lambda: make_broadleaf(19),
    "tree_pine_a": lambda: make_pine(3),
    "bush_a": lambda: make_bush(5),
    "rock_large": lambda: make_rock(11, 1.0),
    "rock_small": lambda: make_rock(23, 0.6),
}


def build_props():
    OUT_PROPS.mkdir(parents=True, exist_ok=True)
    pivots = {}
    for name, fn in PROPS.items():
        img, pivot = fn()
        img.save(OUT_PROPS / f"{name}.png")
        pivots[name] = (img.size, pivot)
    return pivots


if __name__ == "__main__":
    build_atlas()
    for name, (size, pivot) in build_props().items():
        print(f"{name}: size={size} pivot={pivot}")
    print("atlas:", [t[0] for t in TILE_ORDER])
