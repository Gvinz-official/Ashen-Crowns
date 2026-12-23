#!/usr/bin/env python3
"""The Stone Alliance's own look (faction pass): the same buildings and units
as Esterval, rebuilt in the mountain style -- granite instead of timber and
logs, slate roofs instead of shingles and thatch, steel-blue cloth and
silver instead of burgundy and gold, and the white-capped peak as their
arms. Written next to the originals as <name>_stone.png (and
<name>_stone_construction.png); the game uses them for team 2 (Unit /
Building: FactionSkins) instead of tinting Esterval's sprites blue.
Run after generate_buildings_art.py:  python3 tools/art/generate_stone_art.py
"""
from contextlib import contextmanager

import ac_iso
import generate_buildings_art as gb
import generate_heroes_art as gh
import generate_units_art as gu
from ac_iso import LIT, SHADE, construction_sheet, lit_windows, save_fx, shingles, stone, GLASS_WARM
from ac_kit import OUT_BUILD, OUT_UNITS, P, ramp, save

GRANITE = ramp("#1e2226", "#2c3238", "#3e454c", "#535b63", "#69727a", "#808a91", "#9aa3a9")
GRANITE_LIGHT = ramp("#2a3036", "#3c434a", "#535b63", "#6c757c", "#858e95", "#a0a8ad", "#bcc3c7")
SLATE_ROOF = ramp("#0e1418", "#151d23", "#1e2830", "#28343e", "#33424e", "#405260", "#506474")
STEEL_BLUE = ramp("#141e2c", "#1e2c42", "#2a3e5c", "#3a5478", "#4f6c94", "#6a88ae")
SILVER = ramp("#3a4048", "#5a626c", "#828a94", "#a8b0b8", "#d0d6dc", "#f2f6f8")
WOOL_BLUE = ramp("#161c24", "#222b36", "#2f3a48", "#3e4a5a", "#505e70")

BUILDINGS = ["town_hall", "town_hall_keep", "town_hall_castle", "house", "barracks", "warehouse", "altar", "watch_tower"]
UNITS = [("worker", gu.Worker), ("swordsman", gu.Swordsman), ("archer", gu.Archer), ("rider", gu.Rider),
         ("ram", gu.Ram)]
HEROES = [("ash_knight", gh.AshKnight), ("dawn_seer", gh.DawnSeer)]


@contextmanager
def patched(module, **values):
    old = {k: getattr(module, k) for k in values}
    for k, v in values.items():
        setattr(module, k, v)
    try:
        yield
    finally:
        for k, v in old.items():
            setattr(module, k, v)


@contextmanager
def palette(**ramps):
    old = {k: P[k] for k in ramps}
    P.update(ramps)
    try:
        yield
    finally:
        P.update(old)


def stone_timber(plaster, beam, shade=0, posts=28, brace=True, beam_w=4, seed=0):
    return stone(GRANITE_LIGHT, shade, seed + 40, 12, 8)


def stone_logs(r, shade=0, seed=0, height=7):
    return stone(GRANITE, shade, seed + 50, 14, 7, mossy=0.15)


def slate_thatch(r, shade=0, seed=0, band=8):
    return shingles(SLATE_ROOF, shade, seed, 5, 7)


def stone_banner(field="burgundy", trim="gold", emblem="crown", **kw):
    if field == "burgundy":
        field = STEEL_BLUE
    if emblem == "crown":
        emblem = "mountain"
    return ORIGINAL_BANNER(field, "silver" if trim == "gold" else trim, emblem, **kw)


ORIGINAL_BANNER = gb.banner_sprite


def build_buildings():
    dims = {name: d for name, fn, d in gb.BUILDINGS}
    fns = {name: fn for name, fn, d in gb.BUILDINGS}
    with patched(gb, STONE=GRANITE, STONE_C=GRANITE_LIGHT, ROOF=SLATE_ROOF, BURG=STEEL_BLUE, THATCH=SLATE_ROOF,
                 timber=stone_timber, logs=stone_logs, thatch=slate_thatch, banner_sprite=stone_banner), \
            palette(burgundy=STEEL_BLUE, silver=SILVER):
        for name in BUILDINGS:
            c, meta = fns[name]()
            img = c.finish()
            key = name + "_stone"
            save(img, OUT_BUILD / f"{key}.png")
            save_fx(key, lit_windows(img, GLASS_WARM[2:4]) + c.fx)
            sheet = construction_sheet(*dims[name], meta["footprint"], c.walls, meta.get("roof"),
                                       seed=len(name), stone_r=GRANITE)
            save(sheet, OUT_BUILD / f"{key}_construction.png")
            print("stone building", key)


def build_units():
    with palette(burgundy=STEEL_BLUE, gold=SILVER, tunic=WOOL_BLUE, linen=P["wool_grey"]), \
            patched(gu, EMBLEM=[gu.mountain_emblem]):
        for name, cls in UNITS + HEROES:
            save(cls().sheet(), OUT_UNITS / f"{name}_sheet_stone.png")
            print("stone unit", name)


def main():
    P.setdefault("silver", SILVER)
    build_buildings()
    build_units()


if __name__ == "__main__":
    main()
