#!/usr/bin/env python3
"""Draws the buttons' small white icons: epc_check, epc_passenger, epc_cargo, epc_undo, epc_return, epc_star,
epc_warning, epc_line (@2x.tga, 64 x 64, white with
alpha; the style colors them). Dev only, not shipped. Needs Pillow.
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
    # there and back: an arrow to the right over an arrow to the left
    d.rectangle(s(6, 17, 42, 25), fill=255)
    d.polygon(s(38, 6, 38, 36, 59, 21), fill=255)
    d.rectangle(s(22, 41, 58, 49), fill=255)
    d.polygon(s(26, 30, 26, 60, 5, 45), fill=255)


def star(d):
    points = []
    for i in range(10):
        r, a = (30 if i % 2 == 0 else 12.5), math.radians(-90 + 36 * i)
        points += [32 + r * math.cos(a), 34 + r * math.sin(a)]
    d.polygon(s(*points), fill=255)


def warning(d):
    d.polygon(s(32, 4, 62, 58, 2, 58), fill=255)
    d.rounded_rectangle(s(28, 22, 36, 42), radius=3 * SS, fill=0)
    d.ellipse(s(28, 45, 36, 53), fill=0)


def line(d):
    # two stops joined by a line
    d.line(s(16, 48, 48, 16), fill=255, width=9 * SS)
    for x, y in ((14, 50), (50, 14)):
        d.ellipse(s(x - 12, y - 12, x + 12, y + 12), fill=255)
        d.ellipse(s(x - 5, y - 5, x + 5, y + 5), fill=0)


tiles = []
for name, draw in {"check": check, "passenger": passenger, "cargo": cargo, "undo": undo, "return": back, "star": star,
                   "warning": warning, "line": line}.items():
    image = Image.new("L", (N * SS, N * SS), 0)
    draw(ImageDraw.Draw(image))
    alpha = image.resize((N, N), Image.LANCZOS)
    # TGA: uncompressed true color, 32 bit, top-left origin, BGRA
    header = struct.pack("<BBBHHBHHHHBB", 0, 0, 2, 0, 0, 0, 0, 0, N, N, 32, 0x28)
    body = b"".join(bytes((255, 255, 255, a)) for a in alpha.tobytes())
    (OUT / f"epc_{name}@2x.tga").write_bytes(header + body)
    tiles.append(alpha)

if len(sys.argv) > 1:
    preview = Image.new("RGB", (len(tiles) * 100, 100), (79, 89, 99))
    for i, alpha in enumerate(tiles):
        white = Image.new("RGB", (N, N), "white")
        preview.paste(white, (i * 100 + 4, 18), alpha)
        small = alpha.resize((22, 22), Image.LANCZOS)
        preview.paste(white.resize((22, 22)), (i * 100 + 74, 39), small)
    preview.save(sys.argv[1])
