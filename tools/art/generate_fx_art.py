#!/usr/bin/env python3
"""Textures for lights and particles (atmosphere pass).

assets/sprites/fx/:
  light_soft.png 128x128 -- smooth radial falloff for PointLight2D (light is
                            not pixel art, so it is the one smooth texture);
  smoke_puff.png 16x16, ember.png 4x4, ash_flake.png 4x4, firefly.png 6x6 --
                            pixel-art particles (tinted in the game).
Run:  python3 tools/art/generate_fx_art.py
"""
import math

import numpy as np
from PIL import Image

from ac_kit import BAYER4, ROOT, save

OUT_FX = ROOT / "assets" / "sprites" / "fx"


def light_soft(n=128):
    ys, xs = np.mgrid[0:n, 0:n]
    d = np.hypot(xs + 0.5 - n / 2, ys + 0.5 - n / 2) / (n / 2)
    a = np.clip(1 - d, 0, 1) ** 1.8
    arr = np.zeros((n, n, 4), np.uint8)
    arr[..., :3] = 255
    arr[..., 3] = (a * 255).astype(np.uint8)
    return Image.fromarray(arr, "RGBA")


def puff(n=16):
    ys, xs = np.mgrid[0:n, 0:n]
    d = np.hypot(xs + 0.5 - n / 2, (ys + 0.5 - n / 2) * 1.1) / (n / 2)
    by = BAYER4[ys % 4, xs % 4]
    a = np.where(d < 0.55, 1.0, np.where(d < 1.0, (by < (1 - d) * 2.0).astype(float), 0.0))
    lit = ((xs - n / 2) + (ys - n / 2)) < 0
    arr = np.zeros((n, n, 4), np.uint8)
    arr[..., :3] = np.where(lit[..., None], 255, 205)
    arr[..., 3] = (a * 255).astype(np.uint8)
    return Image.fromarray(arr, "RGBA")


def dot(n, core):
    img = Image.new("RGBA", (n, n))
    px = img.load()
    c = (n - 1) / 2
    for y in range(n):
        for x in range(n):
            d = math.hypot(x - c, y - c)
            if d <= core:
                px[x, y] = (255, 255, 255, 255)
            elif d <= core + 1:
                px[x, y] = (255, 255, 255, 110)
    return img


def ash_flake():
    img = Image.new("RGBA", (4, 4))
    px = img.load()
    for (x, y, a) in ((1, 1, 255), (2, 1, 255), (1, 2, 200), (2, 2, 120), (0, 1, 90)):
        px[x, y] = (255, 255, 255, a)
    return img


def main():
    save(light_soft(), OUT_FX / "light_soft.png")
    save(puff(), OUT_FX / "smoke_puff.png")
    save(dot(4, 0.8), OUT_FX / "ember.png")
    save(ash_flake(), OUT_FX / "ash_flake.png")
    save(dot(6, 1.0), OUT_FX / "firefly.png")
    print("fx textures written")


if __name__ == "__main__":
    main()
