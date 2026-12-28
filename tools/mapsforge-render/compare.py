#!/usr/bin/env python3
"""Draw a spot with two Mapsforge themes and put them side by side, per zoom.

    tools/mapsforge-render/compare.py BEFORE.xml AFTER.xml --at 24.995,121.33 \
        --zoom 13,14,15,16 --out /tmp/taoyuan --place 桃園 \
        --note "13:公園名稱 → z15" --note "14:學校 → z15"

BEFORE and AFTER each need their resource folder (moiosm_res) next to them.
"""

import argparse
import math
import subprocess
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

HERE = Path(__file__).resolve().parent
ROOT = HERE.parent.parent


class Text:
    """Draw mixed text: the CJK fallback font may lack Latin letters and digits."""

    def __init__(self, draw, size):
        self.draw = draw
        self.size = size
        self.latin, self.cjk = (ImageFont.truetype(subprocess.run(
            ["fc-match", "-f", "%{file}", pattern], capture_output=True, text=True, check=True).stdout, size)
            for pattern in ("DejaVu Sans", "sans:lang=zh-tw"))

    def runs(self, text):
        for ch in text:
            font = self.latin if ch.isascii() or ch == "→" else self.cjk
            yield ch, font, self.draw.textlength(ch, font=font)

    def width(self, text):
        return sum(w for _, _, w in self.runs(text))

    def write(self, x, y, text, fill):
        for ch, font, w in self.runs(text):
            self.draw.text((x, y + self.size), ch, font=font, fill=fill, anchor="ls")
            x += w


def info_box(im, head, lines, metres_per_px):
    """Write a box in the bottom right corner: heading, lines, scale bar."""
    draw = ImageDraw.Draw(im, "RGBA")
    big, small = Text(draw, 28), Text(draw, 20)
    target = metres_per_px * 200
    step = 10 ** math.floor(math.log10(target))
    metres = max(m * step for m in (1, 2, 5) if m * step <= target)
    bar = round(metres / metres_per_px)
    label = f"{metres // 1000} km" if metres >= 1000 else f"{metres} m"

    pad, row = 16, 32
    width = max([big.width(head), bar + 12 + small.width(label)]
                + [small.width(t) for t in lines]) + pad * 2
    height = pad * 2 + 42 + row * (len(lines) + 1)
    x, y = im.width - width - 12, im.height - height - 12
    draw.rectangle((x, y, x + width, y + height), fill=(255, 255, 255, 235), outline=(34, 34, 34, 255), width=2)
    big.write(x + pad, y + pad, head, "#b00020")
    y += pad + 42
    for t in lines:
        small.write(x + pad, y, t, "#111111")
        y += row
    draw.line((x + pad, y + 16, x + pad + bar, y + 16), fill="#111111", width=5)
    small.write(x + pad + bar + 12, y, label, "#111111")


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("before", type=Path)
    ap.add_argument("after", type=Path)
    ap.add_argument("--map", default=str(ROOT / "build-taiwan/MOI_OSM_Taiwan_TOPO_Rudy.map"),
                    help=".map file, or several separated by commas")
    ap.add_argument("--map-after", help="another map for the AFTER side")
    ap.add_argument("--at", required=True, metavar="LAT,LON")
    ap.add_argument("--zoom", default="13,14,15,16")
    ap.add_argument("--style", default="-", help="style menu id; default: the theme's own default")
    ap.add_argument("--size", default="900x1100", help="pixels per side")
    ap.add_argument("--scale", default="2", help="device scale; 2 is close to a phone")
    ap.add_argument("--detail", default="1",
                    help="enlarge text, icons and lines but not the ground; 1.3 is close to Cartograph Maps 2 on a Mac")
    ap.add_argument("--out", required=True, help="output prefix")
    ap.add_argument("--place", help="name of the spot, for the info box")
    ap.add_argument("--labels", default="現行,修改後", help="names of the two sides")
    ap.add_argument("--note", action="append", default=[], metavar="ZOOM:TEXT",
                    help="a line for the AFTER box at that zoom; may be repeated")
    a = ap.parse_args()
    lat, lon = a.at.split(",")
    w, h = a.size.split("x")
    Path(a.out).parent.mkdir(parents=True, exist_ok=True)

    for side, theme in (("before", a.before), ("after", a.after)):
        subprocess.run(
            ["java", "-Djava.awt.headless=true", "-Xmx3g", "-cp", f"{HERE}/lib/*", str(HERE / "Render.java"),
             (a.map_after or a.map) if side == "after" else a.map, str(theme), a.style, lat, lon, a.zoom, w, h, a.scale, f"{a.out}-{side}", a.detail],
            check=True)

    gap = 12
    for z in a.zoom.split(","):
        # Mapsforge draws 256 px tiles times the device scale.
        mpp = 40075016.686 * math.cos(math.radians(float(lat))) / (256 * float(a.scale) * 2 ** int(z))
        where = [f"{a.place or a.at}　z{z}"]
        notes = [n.split(":", 1)[1] for n in a.note if n.split(":", 1)[0] == z]
        sheet = Image.new("RGB", (int(w) * 2 + gap, int(h)), "#222222")
        for i, (side, name) in enumerate(zip(("before", "after"), a.labels.split(","))):
            im = Image.open(f"{a.out}-{side}-z{z}.png").convert("RGB")
            info_box(im, name, where + (notes if side == "after" else []), mpp)
            sheet.paste(im, (i * (int(w) + gap), 0))
        sheet.save(f"{a.out}-compare-z{z}.png")
        print(f"{a.out}-compare-z{z}.png")


if __name__ == "__main__":
    main()
