# /// script
# requires-python = ">=3.11"
# dependencies = ["pillow"]
# ///
"""Build small, local-only preview assets from the wallpaper collection."""

import json
from pathlib import Path

from PIL import Image, ImageDraw, ImageOps

ROOT = Path(__file__).parent
SOURCE = Path("/data/Wallpapers")
ASSETS = ROOT / "assets"
FILES = [
    "natures_mountain_waters.jpg",
    "lofoten2.jpg",
    "mountain_lake.jpg",
    "cliff-edge.jpg",
    "california.jpg",
    "copper_mountain.jpg",
    "nightfall_by_the_lake.jpg",
    "lake.jpg",
    "autumn_leaves.jpg",
    "beach_landscape.png",
    "train_and_lake.png",
    "alien_planet.jpeg",
    "the_boreal_glow.png",
    "japanese_train.png",
    "sunset_lookout.jpg",
    "mobile-girl.jpg",
]

ASSETS.mkdir(exist_ok=True)
items = []
sheet = Image.new("RGB", (1000, 4 * 170), "#171a1c")
draw = ImageDraw.Draw(sheet)
for index, name in enumerate(FILES):
    with Image.open(SOURCE / name) as source:
        picture = ImageOps.exif_transpose(source).convert("RGB")
        width, height = picture.size
        preview = picture.copy()
        preview.thumbnail((1920, 1440), Image.Resampling.LANCZOS)
        preview.save(ASSETS / f"wallpaper-{index}.webp", quality=88)
        thumb = ImageOps.fit(picture, (480, 300), method=Image.Resampling.LANCZOS)
        thumb.save(ASSETS / f"thumb-{index}.webp", quality=82)
        sheet.paste(thumb.resize((250, 145)), ((index % 4) * 250, (index // 4) * 170))
        draw.text(((index % 4) * 250 + 6, (index // 4) * 170 + 150), f"{index}: {name}", fill="white")
        items.append({
            "id": index, "name": name, "width": width, "height": height,
            "src": f"assets/wallpaper-{index}.webp",
            "thumb": f"assets/thumb-{index}.webp",
        })

sheet.save("/tmp/hypr-wallpaper-contact.jpg")
(ROOT / "wallpapers.js").write_text("window.wallpapers = " + json.dumps(items, indent=2) + ";\n")
