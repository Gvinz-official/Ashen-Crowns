#!/usr/bin/env python3
"""Regenerates every sprite, tile and icon of Ashen Crowns (2x art rework).

    python3 tools/art/generate_all.py

Then rebuild the tileset and reimport (see README):
    godot --headless --path . --script res://tools/build_tileset.gd
    godot --headless --path . --import
"""
import time

import generate_terrain_art
import generate_units_art
import generate_heroes_art
import generate_creatures_art
import generate_buildings_art
import generate_world_art
import generate_stone_art
import generate_icons_art
import generate_portraits_art
import generate_fx_art
import generate_ui_art   # last: the menu backdrop reuses the Town Hall

STEPS = [generate_terrain_art, generate_units_art, generate_heroes_art, generate_creatures_art,
         generate_buildings_art, generate_stone_art, generate_world_art, generate_icons_art, generate_portraits_art, generate_fx_art, generate_ui_art]

if __name__ == "__main__":
    t0 = time.time()
    for mod in STEPS:
        mod.main()
    print("all art regenerated in %.1f s" % (time.time() - t0))
