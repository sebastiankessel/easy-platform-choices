"""Draws the toolbar icon: a platform button with its number and direction arrow. White mask (L mode),
48x48 @2x TGA, as in Seb's other mods. Dev only (needs Pillow); the rendered TGA ships, this script does not.
Usage: python3 tools/make_toolbar_icon.py <out.tga>"""
import math
import sys
from PIL import Image, ImageDraw

U = 16  # draw at 16x, then shrink for smooth edges
im = Image.new("L", (48 * U, 48 * U), 0)
d = ImageDraw.Draw(im)


def poly(points):
    d.polygon([(x * U, y * U) for x, y in points], fill=0)


d.rounded_rectangle([4 * U, 6 * U, 44 * U - 1, 42 * U - 1], 6 * U, fill=255)
# the number 1: stem and flag
poly([(14, 13), (19, 13), (19, 35), (14, 35)])
poly([(14, 13), (14, 18.6), (9.4, 21), (9.4, 16.4)])
# the arrow, up to the right
x0, y0, x1, y1, width, head, half = 25, 32, 38, 14.5, 4, 8.5, 6.5
a = math.atan2(y1 - y0, x1 - x0)
ux, uy = math.cos(a), math.sin(a)
bx, by = x1 - ux * head, y1 - uy * head
d.line([(x0 * U, y0 * U), (bx * U, by * U)], fill=0, width=width * U)
r = width / 2
d.ellipse([(x0 - r) * U, (y0 - r) * U, (x0 + r) * U, (y0 + r) * U], fill=0)
poly([(x1, y1), (bx - uy * half, by + ux * half), (bx + uy * half, by - ux * half)])
im.resize((48, 48), Image.LANCZOS).save(sys.argv[1])
