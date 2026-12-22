"""Flattens the Mossy Ruins arena into one small image before a build.

level2.tmx uses three tilesets that total about 10 MB, which makes the arena
take minutes to load on slow connections. Nothing in the map moves, so all tile
layers can be drawn once into a single picture. This script writes that picture,
points level2.tmx at it and removes the large images nothing else uses.

It is run by GitHub Actions on a temporary copy; the editable Tiled map and the
original artwork stay in the repository. Requires Pillow.
"""
import re
import xml.etree.ElementTree as ET
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
TILES = ROOT / "assets/tiles"
IMAGES = ROOT / "assets/images"
MAP = TILES / "level2.tmx"
BACKGROUND = (7, 6, 13, 255)  # ArenaGame.backgroundColor()

FLIP_H, FLIP_V, FLIP_D = 0x80000000, 0x40000000, 0x20000000
GID_MASK = 0x0FFFFFFF


def main():
    root = ET.parse(MAP).getroot()
    cols, rows = int(root.get("width")), int(root.get("height"))
    size = int(root.get("tilewidth"))

    tilesets = []
    for ref in root.findall("tileset"):
        tsx = ET.parse(TILES / ref.get("source")).getroot()
        source = (TILES / tsx.find("image").get("source")).resolve()
        tilesets.append(
            (int(ref.get("firstgid")), int(tsx.get("columns")),
             Image.open(source).convert("RGBA"), source)
        )
    tilesets.sort(key=lambda t: t[0], reverse=True)

    canvas = Image.new("RGBA", (cols * size, rows * size), BACKGROUND)
    for layer in root.findall("layer"):
        if layer.get("visible") == "0":
            continue
        opacity = float(layer.get("opacity", "1"))
        picture = Image.new("RGBA", canvas.size)
        gids = [int(v) for v in layer.find("data").text.split(",")]
        for index, raw in enumerate(gids):
            gid = raw & GID_MASK
            if gid == 0:
                continue
            first, columns, image, _ = next(t for t in tilesets if t[0] <= gid)
            y, x = divmod(gid - first, columns)
            tile = image.crop((x * size, y * size, (x + 1) * size, (y + 1) * size))
            if raw & FLIP_D:
                tile = tile.transpose(Image.Transpose.TRANSPOSE)
            if raw & FLIP_H:
                tile = tile.transpose(Image.Transpose.FLIP_LEFT_RIGHT)
            if raw & FLIP_V:
                tile = tile.transpose(Image.Transpose.FLIP_TOP_BOTTOM)
            picture.paste(tile, (index % cols * size, index // cols * size))
        if opacity < 1:
            picture.putalpha(picture.getchannel("A").point(lambda a: round(a * opacity)))
        canvas.alpha_composite(picture)

    canvas.convert("RGB").save(IMAGES / "level2_baked.jpg", quality=88, optimize=True)

    (TILES / "level2_baked.tsx").write_text(
        '<?xml version="1.0" encoding="UTF-8"?>\n'
        '<tileset version="1.10" tiledversion="1.12.2" name="level2_baked" '
        f'tilewidth="{size}" tileheight="{size}" tilecount="{cols * rows}" columns="{cols}">\n'
        f' <image source="../images/level2_baked.jpg" width="{cols * size}" height="{rows * size}"/>\n'
        "</tileset>\n"
    )

    data = ",\n".join(
        ",".join(str(r * cols + c + 1) for c in range(cols)) for r in range(rows)
    )
    text = MAP.read_text()
    header = text[: text.index("<tileset")].rstrip()
    objects = re.search(r"<objectgroup.*</objectgroup>", text, re.S).group(0)
    MAP.write_text(
        f"{header}\n"
        ' <tileset firstgid="1" source="level2_baked.tsx"/>\n'
        f' <layer id="1" name="baked" width="{cols}" height="{rows}">\n'
        f'  <data encoding="csv">\n{data}\n</data>\n </layer>\n {objects}\n</map>\n'
    )

    for path in IMAGES.glob("Mossy - *.png"):
        path.unlink()


if __name__ == "__main__":
    main()
