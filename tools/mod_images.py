#!/usr/bin/env python3
"""Builds the mod.io images (1920 x 1080) from the screenshots in assets/screenshots/. A screenshot that isn't there yet
becomes a placeholder that says what to capture. Dev only, not shipped. Needs Pillow and the kesso247-brand folder
(~/Development/kesso247-brand, or KESSO_BRAND).

Usage: python3 tools/mod_images.py OUT_DIR          drafts, placeholders allowed
       python3 tools/mod_images.py --final          writes _metadata/, refuses while a screenshot is missing
The list of screenshots and how to take them: docs/screenshots.md"""
import io
import os
import sys
from pathlib import Path

from PIL import Image, ImageCms, ImageDraw, ImageFilter

ROOT = Path(__file__).resolve().parent.parent
SHOTS, SLIDES = ROOT / "assets/screenshots", ROOT / "assets/slides"
BRAND = Path(os.environ.get("KESSO_BRAND", "~/Development/kesso247-brand")).expanduser()
sys.path.insert(0, str(BRAND / "title"))
import make_title as mt  # noqa: E402

W, H = 1920, 1080
LEFT_W = 560
BOX = (LEFT_W + 120, 70, W - 70, H - 70)  # the screenshots' area
TRACKING = 0.02 * 34  # body text: Lato Light 34, letter spacing 0.02 em, 46 px lines
UI_BG = (33, 38, 46)

# file name -> (what to capture, width / height of its place, crop (left, top, right, bottom) in pixels or None)
SHOT = {
    "map": ("Bus line in the editor: whole screen, Line Manager open", 1.64, None),
    "states": ("Train station: used, alternative, free and no-entry platforms", 1.17, None),
    "zoomed-out": ("Numbered mini buttons", 2.3, None),
}
# cut out of a screenshot: name -> (file, crop, the clicked button to outline or None), both boxes in its pixels
CUT = {
    "alt-before": ("station-free", (261, 510, 1446, 864), (1142, 760, 1282, 850)),
    "alt-after": ("station-alts", (212, 460, 1353, 801), None),
    "undo-before": ("station-alts", (212, 460, 1663, 893), (1200, 702, 1340, 792)),
    "undo-after": ("station-free", (261, 510, 1446, 864), None),
    "states-row": ("states", (60, 146, 943, 431), None),
    "map-crop": ("map", (1424, 432, 2340, 950), None),
    "bus-stop-tile": ("bus-stop", (135, 395, 780, 793), None),
    "hide": ("hidden", (55, 179, 982, 478), None),
    "states-tile": ("states", (138, 145, 657, 465), None),
    "tooltip": ("station-free", (261, 284, 2132, 1134), None),
}
missing = []


def load(path):
    """The screenshot in sRGB (macOS saves screenshots with the display's color profile)."""
    im = Image.open(path)
    profile = im.info.get("icc_profile")
    im = im.convert("RGB")
    if profile:
        im = ImageCms.profileToProfile(im, ImageCms.ImageCmsProfile(io.BytesIO(profile)), ImageCms.createProfile("sRGB"))
        im.info.pop("icc_profile", None)
    return im


def shot(name):
    if name in CUT:
        source, box, button = CUT[name]
        im = load(SHOTS / f"{source}.png")
        if button:
            ImageDraw.Draw(im).rectangle(button, outline=mt.YELLOW, width=7)
        return im.crop(box)
    what, ratio, crop = SHOT[name]
    path = SHOTS / f"{name}.png"
    if path.exists():
        im = load(path)
        return im.crop(crop) if crop else im
    if name not in missing:
        missing.append(name)
    w, h = int(1200 * min(1, ratio)), int(1200 * min(1, ratio) / ratio)
    im = Image.new("RGB", (w, h), UI_BG)
    d = ImageDraw.Draw(im)
    for x in range(-h, w, 60):
        d.line((x, h, x + h, 0), fill=(43, 50, 61), width=14)
    d.rectangle((8, 8, w - 9, h - 9), outline=mt.YELLOW, width=6)
    big, small = mt.font("Bold", w // 15), mt.font("Regular", w // 21)
    lines = [(name + ".png", big, mt.YELLOW)] + [(l, small, mt.WHITE) for l in mt.wrap(d, what, small, w * 0.8)]
    y = (h - sum(f.size * 1.35 for _, f, _ in lines)) / 2
    for text, f, color in lines:
        d.text(((w - d.textlength(text, font=f)) / 2, y), text, font=f, fill=color)
        y += f.size * 1.35
    return im


def fit(im, w, h):
    s = min(w / im.width, h / im.height)
    return im.resize((int(im.width * s), int(im.height * s)), Image.LANCZOS)


def framed(bg, im, x, y):
    ImageDraw.Draw(bg).rectangle((x - 4, y - 4, x + im.width + 3, y + im.height + 3), fill=(230, 238, 248))
    bg.paste(im, (x, y))


def tracked(d, x, y, text, font, fill):
    for ch in text:
        d.text((x, y), ch, font=font, fill=fill)
        x += d.textlength(ch, font=font) + TRACKING


def wrap_tracked(d, text, font, width):
    lines, line = [], ""
    for word in text.split():
        test = (line + " " + word).strip()
        if d.textlength(test, font=font) + TRACKING * len(test) <= width:
            line = test
        else:
            lines.append(line)
            line = word
    return lines + [line]


def caption(bg, title, paragraphs):
    d = ImageDraw.Draw(bg)
    tf, bf = mt.font("Bold", 64), mt.font("Light", 34)
    head = mt.wrap(d, title, tf, LEFT_W)
    blocks = [wrap_tracked(d, p, bf, LEFT_W) for p in paragraphs]
    y = (H - len(head) * 76 - 40 - sum(len(b) * 46 + 22 for b in blocks)) // 2 - 20
    for text in head:
        d.text((100, y), text, font=tf, fill=mt.WHITE)
        y += 76
    y += 14
    d.rectangle((104, y, 214, y + 7), fill=mt.YELLOW)
    y += 40
    for block in blocks:
        for text in block:
            tracked(d, 102, y, text, bf, mt.SUB)
            y += 46
        y += 22


def logo(bg):
    lg = Image.open(BRAND / "logo/kesso247-logo@2x.png").convert("RGBA").resize((220, 84), Image.LANCZOS)
    bg.paste(lg, (24, H - 24 - 84), lg)


def label(bg, text, x, y):
    d = ImageDraw.Draw(bg)
    f = mt.font("Bold", 34)
    d.rectangle((x, y, x + d.textlength(text, font=f) + 28, y + 50), fill=mt.YELLOW)
    d.text((x + 14, y + 4), text, font=f, fill=(38, 52, 80))


def grid(title, paragraphs, cells, columns):
    """cells: (screenshot, label or None), in rows of `columns`."""
    bg = BACKGROUND.copy()
    caption(bg, title, paragraphs)
    gap, head = 40, 66 if cells[0][1] else 0
    rows = (len(cells) + columns - 1) // columns
    bw, bh = BOX[2] - BOX[0], BOX[3] - BOX[1]
    cw, ch = (bw - gap * (columns - 1)) // columns, (bh - gap * (rows - 1)) // rows - head
    for i, (name, text) in enumerate(cells):
        im = fit(shot(name), cw, ch)
        x = BOX[0] + (i % columns) * (cw + gap) + (cw - im.width) // 2
        y = BOX[1] + (i // columns) * (ch + head + gap) + head + (ch - im.height) // 2
        framed(bg, im, x, y)
        if text:
            label(bg, text, x - 4, y - 62)
    logo(bg)
    return bg


def rounded(bg, im, x, y, radius=14):
    w, h = im.size
    shadow = Image.new("RGBA", (w + 60, h + 60), (0, 0, 0, 0))
    ImageDraw.Draw(shadow).rounded_rectangle((30, 36, w + 30, h + 36), radius, fill=(0, 0, 0, 110))
    shadow = shadow.filter(ImageFilter.GaussianBlur(14))
    bg.paste(shadow, (x - 30, y - 30), shadow)
    mask = Image.new("L", (w, h), 0)
    ImageDraw.Draw(mask).rounded_rectangle((0, 0, w - 1, h - 1), radius, fill=255)
    bg.paste(im, (x, y), mask)


def cover():
    bg = BACKGROUND.copy()
    d = ImageDraw.Draw(bg)
    big, body = mt.font("Bold", 124), mt.font("Light", 44)
    d.text((118, 190), "Easy Platform", font=big, fill=mt.WHITE)
    d.text((118, 330), "Choices", font=big, fill=mt.WHITE)
    d.rectangle((122, 512, 252, 520), fill=mt.YELLOW)
    y = 570
    for text in mt.wrap(d, "A button for each platform on the map when you make or change a line. "
                           "Add, move and remove stops with one click, and undo it if you change your mind.", body, 700):
        d.text((120, y), text, font=body, fill=mt.SUB)
        y += 58
    rounded(bg, shot("map-crop").resize((920, 520), Image.LANCZOS), 940, 90)
    for i, (name, text) in enumerate((("bus-stop-tile", "Bus stops"), ("states-tile", "Train platforms"), ("zoomed-out", "Zoomed out"))):
        tile = Image.new("RGB", (290, 190), UI_BG)
        im = fit(shot(name), 272, 168)
        tile.paste(im, ((290 - im.width) // 2, (190 - im.height) // 2))
        x, f = 940 + i * 315, mt.font("Regular", 36)
        rounded(bg, tile, x, 670)
        d.text((x + 145 - d.textlength(text, font=f) / 2, 878), text, font=f, fill=mt.WHITE)
    logo(bg)
    return bg


def finished(name):
    return Image.open(SLIDES / f"{name}.png").convert("RGB")


BACKGROUND = mt.background()


def build():
    title = cover()
    return [
        title, title,
        grid("One button for each platform",
             ["When you make or change a line, each platform gets a button on the map.",
              "The button shows the platform number, the direction vehicles stop in, and if it is for passengers or cargo.",
              "Click the platforms in the order of the stops."], [("map", None)], 1),
        grid("Add all the platforms at once",
             ["Select a stop and click \"+5 alt\". The other platforms become alternatives.",
              "Where the line turns around, it adds both directions. At other stops, it adds only platforms in the same direction.",
              "A setting always adds both directions."], [("alt-before", "Before"), ("alt-after", "After")], 1),
        grid("Undo a click",
             ["Clicked the wrong platform? Click the arrow.",
              "It takes back your last 10 clicks on the line, one at a time."],
             [("undo-before", "Before"), ("undo-after", "After")], 1),
        grid("See what each click does",
             ["Hover over a button.",
              "The tooltip shows what Click, Shift + click, Ctrl + click and Ctrl + Shift + click do."],
             [("tooltip", None)], 1),
        finished("move-a-stop"),
        grid("All platform states",
             ["Line color: the line stops here.", "Outline and \"alt\": an alternative platform.",
              "Gray: this line doesn't stop here.", "No-entry sign: the line cannot use it.",
              "Train platforms also show their length."], [("states", None)], 1),
        finished("far-out"),
        grid("Change how the buttons look",
             ["Pick a button size.", "Hide the platforms your line cannot use.",
              "Switch on color-blind mode for a check mark and white outlines."],
             [("states-row", "Hide unusable: Off"), ("hide", "Hide unusable: On")], 1),
    ]


if __name__ == "__main__":
    if len(sys.argv) != 2:
        sys.exit(__doc__)
    images = build()
    final = sys.argv[1] == "--final"
    if missing:
        print("missing in assets/screenshots/:", ", ".join(missing))
        if final:
            sys.exit("not written: _metadata/ ships with the mod, so no placeholders there")
    out = ROOT / "src/kesso247_easy_platform_choices/_metadata" if final else Path(sys.argv[1])
    out.mkdir(parents=True, exist_ok=True)
    for i, im in enumerate(images):
        im.save(out / f"{i}.png", optimize=final)
    print(f"{len(images)} images in {out}")
