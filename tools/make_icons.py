#!/usr/bin/env python3
"""Draws the buttons' small white icons: epc_check, epc_passenger, epc_cargo, epc_undo, epc_return, epc_loop_cw,
epc_loop_ccw, epc_star,
epc_warning, epc_line (@2x.tga, 64 x 64, white with
alpha, the star and the warning in color; the style colors the others). Dev only, not shipped. Needs Pillow.
Usage: python3 tools/make_icons.py [preview.png]"""
import math
import struct
import sys
from pathlib import Path

from PIL import Image, ImageDraw

N, SS = 64, 8
OUT = Path(__file__).resolve().parent.parent / "src/kesso247_easy_platform_choices/content/easy_platform_choices/gui"


def s(*values):
    return [v * SS for v in values]


def check(d):
    d.line(s(10, 34, 26, 50, 55, 15), fill=255, width=10 * SS, joint="curve")


def passenger(d):
    d.ellipse(s(22, 5, 42, 25), fill=255)
    d.rounded_rectangle(s(13, 29, 51, 75), radius=14 * SS, fill=255)
    d.rectangle(s(0, 59, 64, 64), fill=0)


def cargo(d):
    # a crate: outline, lid line, two boards
    d.rounded_rectangle(s(7, 11, 57, 55), radius=4 * SS, fill=255)
    d.rectangle(s(13, 25, 51, 49), fill=0)
    d.rectangle(s(27, 25, 37, 49), fill=255)


def undo(d):
    # an arc open at the lower left, its arrow head at the upper left
    d.arc(s(14, 14, 54, 54), start=205, end=130, fill=255, width=7 * SS)
    d.polygon(s(6, 12, 10, 37, 33, 27), fill=255)


def back(d):
    # a U-turn: from a stop, round and back
    d.line(s(10, 18, 40, 18), fill=255, width=8 * SS)
    d.arc(s(24, 14, 56, 50), 270, 90, fill=255, width=8 * SS)
    d.line(s(24, 46, 40, 46), fill=255, width=8 * SS)
    d.polygon(s(27, 30, 27, 62, 5, 46), fill=255)
    d.ellipse(s(2, 9, 20, 27), fill=255)


def loop(d, way):
    # a closed ring of two arrows that go `way` round (1 clockwise, -1 counterclockwise). Two arrows, so it doesn't
    # look like undo; the button writes CW or CCW beside it
    def at(r, a):
        return 32 + r * math.cos(math.radians(a)) * way, 32 + r * math.sin(math.radians(a))

    for start in (0, 180):
        a0, a1 = start + 24, start + 138
        d.line(s(*[v for a in range(a0, a1 + 1, 3) for v in at(22, a)]), fill=255, width=9 * SS, joint="curve")
        d.polygon(s(*at(38, a1 - 6), *at(5, a1 - 6), *at(25, a1 + 44)), fill=255)


def loop_cw(d):
    loop(d, 1)


def loop_ccw(d):
    loop(d, -1)


def star(d):
    # in its own colors: gold with a dark edge, so it shows on a yellow or orange line too
    def points(outer, inner):
        for i in range(10):
            r, a = (outer if i % 2 == 0 else inner), math.radians(-90 + 36 * i)
            yield from (32 + r * math.cos(a), 34 + r * math.sin(a))
    d.polygon(s(*points(33, 16.5)), fill=(24, 30, 40, 255))
    d.polygon(s(*points(24, 10.5)), fill=(255, 200, 61, 255))


def warning(d):
    # in its own colors, unlike the others: red with a white edge, so it shows on any line color
    white, red = (255, 255, 255, 255), (214, 32, 32, 255)
    d.polygon(s(32, 1, 64, 61, 0, 61), fill=white)
    d.polygon(s(32, 11, 55, 56, 9, 56), fill=red)
    d.rounded_rectangle(s(28, 25, 36, 42), radius=3 * SS, fill=white)
    d.ellipse(s(28, 45, 36, 53), fill=white)


def line(d):
    # two stops joined by a line
    d.line(s(16, 48, 48, 16), fill=255, width=9 * SS)
    for x, y in ((14, 50), (50, 14)):
        d.ellipse(s(x - 12, y - 12, x + 12, y + 12), fill=255)
        d.ellipse(s(x - 5, y - 5, x + 5, y + 5), fill=0)


tiles = []
for name, draw in {"check": check, "passenger": passenger, "cargo": cargo, "undo": undo, "return": back, "loop_cw": loop_cw,
                   "loop_ccw": loop_ccw, "star": star,
                   "warning": warning, "line": line}.items():
    if name in ("star", "warning"):
        image = Image.new("RGBA", (N * SS, N * SS), (255, 255, 255, 0))
        draw(ImageDraw.Draw(image))
        image = image.resize((N, N), Image.LANCZOS)
    else:
        mask = Image.new("L", (N * SS, N * SS), 0)
        draw(ImageDraw.Draw(mask))
        image = Image.new("RGBA", (N, N), "white")
        image.putalpha(mask.resize((N, N), Image.LANCZOS))
    # TGA: uncompressed true color, 32 bit, top-left origin, BGRA
    header = struct.pack("<BBBHHBHHHHBB", 0, 0, 2, 0, 0, 0, 0, 0, N, N, 32, 0x28)
    body = image.tobytes("raw", "BGRA")
    (OUT / f"epc_{name}@2x.tga").write_bytes(header + body)
    tiles.append(image)

if len(sys.argv) > 1:
    preview = Image.new("RGB", (len(tiles) * 100, 100), (79, 89, 99))
    for i, icon in enumerate(tiles):
        preview.paste(icon, (i * 100 + 4, 18), icon)
        small = icon.resize((22, 22), Image.LANCZOS)
        preview.paste(small, (i * 100 + 74, 39), small)
    preview.save(sys.argv[1])
