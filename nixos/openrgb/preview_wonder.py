"""Draw a sheet of the effective application lighting on a Womier WK75."""

import argparse
from io import BytesIO
import json
from pathlib import Path
import subprocess

from PIL import Image, ImageDraw, ImageFont

from build_wonder_icons import ROOT, icon_directories, icon_path, image_data
from wonder import application_visual, app_pixels
from wonder_layout import KEYS, LEFT, TOP


MODE_LABELS = {"color": "Color", "logo": "Logo", "image": "Imagen", "keys": "Teclas personalizadas"}


def draw_card(canvas, x, y, config, rule, artwork, profiles, icon_roots, rsvg):
    draw = ImageDraw.Draw(canvas)
    name = rule["name"]
    mode, art = application_visual(config, rule, artwork)
    # A deterministic instant for the optional animated rainbow color.
    frame = app_pixels(rule["color"], art, 0)
    draw.rounded_rectangle((x, y, x + 534, y + 170), radius=12, fill="#1b2330")
    draw.text((x + 18, y + 10), name, fill="white", font_size=22)
    draw.text((x + 18, y + 39), MODE_LABELS[mode], fill="#bac4d4", font_size=14)

    source = None
    if mode == "image" and "image" in rule:
        source = profiles.parent / Path(rule["image"]).expanduser()
    elif mode in {"logo", "keys"}:
        source = icon_path(rule.get("icon", []), icon_roots)
    if source:
        try:
            with Image.open(BytesIO(image_data(source, rsvg))) as original:
                thumbnail = original.convert("RGBA")
            thumbnail.thumbnail((80, 80), Image.Resampling.LANCZOS)
            draw.rounded_rectangle((x + 18, y + 63, x + 108, y + 153), radius=8, fill="#303a49")
            canvas.paste(thumbnail, (x + 63 - thumbnail.width // 2, y + 108 - thumbnail.height // 2), thumbnail)
        except (OSError, subprocess.SubprocessError):
            print(f"Vista {name} · fuente no disponible en {source}")
    elif mode == "color":
        draw.text((x + 18, y + 76), rule["color"], fill="#bac4d4", font_size=13)

    for key, index, left, top, width, height in KEYS:
        offset = index * 4 + 1
        rgb = tuple(frame[offset:offset + 3])
        key_x = x + 146 + round((left - LEFT) * 0.53)
        key_y = y + 24 + round((top - TOP) * 0.53)
        right = key_x + round(width * 0.53)
        bottom = key_y + round(height * 0.53)
        draw.rounded_rectangle((key_x, key_y, right, bottom), radius=2, fill=rgb, outline="#48556a")
        if mode == "keys" and key in rule["keyProfile"]["keys"] and len(key) <= 3:
            draw.text(((key_x + right) // 2, (key_y + bottom) // 2), key.upper(),
                      font=ImageFont.load_default(size=8), fill="white", anchor="mm")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("output", type=Path)
    parser.add_argument("--profiles", type=Path, default=ROOT / "wonder-profiles.json")
    parser.add_argument("--artwork", type=Path, default=ROOT / "wonder-icons.json")
    parser.add_argument("--icon-dir", type=Path, action="append", default=[])
    parser.add_argument("--rsvg", default="rsvg-convert")
    parser.add_argument("--app", help="Preview one application")
    parser.add_argument("--mode", choices=MODE_LABELS, help="Preview another mode without changing the profile")
    args = parser.parse_args()
    if args.mode and not args.app:
        parser.error("--mode requires --app")
    config = json.loads(args.profiles.read_text())
    artwork = json.loads(args.artwork.read_text())
    rules = config["applications"]
    if args.app:
        rules = [rule for rule in rules if rule["name"].casefold() == args.app.casefold()]
    if not rules:
        parser.error("No se encontraron aplicaciones para la vista")
    if args.mode:
        rules[0] = dict(rules[0], mode=args.mode)
    columns = min(2, len(rules))
    rows = (len(rules) + columns - 1) // columns
    canvas = Image.new("RGB", (columns * 550 + 48, rows * 185 + 103), "#11151d")
    draw = ImageDraw.Draw(canvas)
    draw.text((30, 20), "RGB del Womier WK75", fill="white", font_size=30)
    draw.text((32, 61), "Colores por tecla para cada perfil", fill="#bac4d4", font_size=16)
    icon_roots = args.icon_dir + icon_directories()
    for index, rule in enumerate(rules):
        y, x = divmod(index, columns)
        draw_card(canvas, 32 + x * 550, 94 + y * 185, config, rule, artwork, args.profiles, icon_roots, args.rsvg)
    canvas.save(args.output)
    print(args.output)


if __name__ == "__main__":
    main()
