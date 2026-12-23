#!/usr/bin/env python3
"""Store-page art for itch.io (docs/itch/): the cover 630x500 and the banner
960x220, built from the menu backdrop with the title set in Noto Serif
(SIL Open Font License; only rendered into these images, not shipped).
Run after generate_ui_art.py:  python3 tools/art/generate_store_art.py
"""
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

from ac_kit import OUT_UI, ROOT

OUT = ROOT / "docs" / "itch"
FONT = "/usr/share/fonts/google-noto/NotoSerif-Bold.ttf"
GOLD, DARK = (240, 206, 110), (24, 12, 8)


def titled(img, title_size, sub_size, top, subtitle=True, shift=0):
    d = ImageDraw.Draw(img)
    w = img.width
    f = ImageFont.truetype(FONT, title_size)
    text = "ASHEN CROWNS"
    tw = d.textlength(text, font=f)
    d.text(((w - tw) / 2 + shift, top), text, font=f, fill=GOLD, stroke_width=max(2, title_size // 14), stroke_fill=DARK)
    if subtitle:
        fs = ImageFont.truetype(FONT, sub_size)
        sub = "Пепельные короны Астериона"
        sw = d.textlength(sub, font=fs)
        d.text(((w - sw) / 2 + shift, top + title_size * 1.18), sub, font=fs, fill=(226, 214, 190),
               stroke_width=2, stroke_fill=DARK)
    return img


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    bg = Image.open(OUT_UI / "menu_background.png").convert("RGB")
    # cover: the hall and the crown in the middle, the title in the sky
    crop = bg.crop((40, 0, 40 + 908, 720))
    cover = crop.resize((630, 500), Image.LANCZOS)
    cover = cover.crop((0, 0, 630, 500))
    save_cover = titled(cover, 50, 19, 14)
    save_cover.save(OUT / "cover_630x500.png")
    banner = bg.crop((0, 60, 1280, 353)).resize((960, 220), Image.LANCZOS)
    titled(banner, 54, 18, 52, shift=170).save(OUT / "banner_960x220.png")
    print("store art written")


if __name__ == "__main__":
    main()
