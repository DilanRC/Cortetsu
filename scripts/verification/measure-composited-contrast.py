#!/usr/bin/env python3
"""WCAG contrast of text as it was actually composited, read from a capture.

Token pairs (qml-design-lint) assume opaque colours; translucent ink over a
wallpaper does not. This reads a PNG (a `cortetsu realm qa` capture) and, for
each box around one run of text, takes the background as the most common
colour in the box and the text as the pixel farthest from it in luminance.
Antialiasing only lowers the measured text contrast, so a pass is a pass.

Usage: measure-composited-contrast.py IMAGE NAME:X,Y,W,H [NAME:X,Y,W,H ...]
       measure-composited-contrast.py --words IMAGE [IMAGE ...]
Needs ImageMagick (`magick`), which `cortetsu realm qa` already requires.

--words finds the boxes by itself (tesseract with its Spanish data, on the capture enlarged three
times) and lists every word under 4.5:1. It exits 1 if there is one. OCR misses
words, and reads icons as words at times: look at the box before calling it a
defect, and never take an empty list as proof that all the text was read.
"""
import csv
import io
import re
import subprocess
import sys
from collections import Counter


def luminance(rgb):
    def channel(c):
        c /= 255
        return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4
    r, g, b = (channel(c) for c in rgb)
    return 0.2126 * r + 0.7152 * g + 0.0722 * b


def ratio(a, b):
    hi, lo = sorted((luminance(a), luminance(b)), reverse=True)
    return (hi + 0.05) / (lo + 0.05)


def pixels(image, x, y, w, h):
    raw = subprocess.run(["magick", image, "-crop", f"{w}x{h}+{x}+{y}", "+repage", "-depth", "8", "rgb:-"],
                         check=True, capture_output=True).stdout
    return [tuple(raw[i:i + 3]) for i in range(0, len(raw) - 2, 3)]


def words(image, scale=3):
    """(word, x, y, w, h) of what tesseract reads with confidence."""
    big = subprocess.run(["magick", image, "-resize", f"{scale * 100}%", "-colorspace", "Gray", "png:-"],
                         check=True, capture_output=True).stdout
    tsv = subprocess.run(["tesseract", "-", "-", "-l", "spa", "--psm", "11", "tsv"],
                         input=big, check=True, capture_output=True).stdout.decode()
    for row in csv.DictReader(io.StringIO(tsv), delimiter="\t", quoting=csv.QUOTE_NONE):
        if float(row["conf"]) >= 70 and re.fullmatch(r"[\wáéíóúñü.:%/·-]{3,}", row["text"] or ""):
            yield row["text"], *(int(row[k]) // scale for k in ("left", "top", "width", "height"))


def scan(images):
    low = 0
    for image in images:
        size = subprocess.run(["magick", "identify", "-format", "%w", image], check=True, capture_output=True, text=True)
        width = int(size.stdout)
        whole = pixels(image, 0, 0, width, 100000)
        read = 0
        for word, x, y, w, h in words(image):
            px = [p for row in range(max(0, y - 2), y + h + 2) for p in whole[row * width + max(0, x - 2):row * width + x + w + 2]]
            if not px:
                continue
            read += 1
            background = Counter(px).most_common(1)[0][0]
            text = max(px, key=lambda p: abs(luminance(p) - luminance(background)))
            if ratio(text, background) < 4.5:
                low += 1
                print(f"{image}\t{word}\t{ratio(text, background):.2f}\t{x},{y},{w},{h}")
        print(f"{image}\t{read} words read", file=sys.stderr)
    return 1 if low else 0


def main(argv):
    if len(argv) >= 3 and argv[1] == "--words":
        sys.exit(scan(argv[2:]))
    if len(argv) < 3:
        sys.exit(__doc__)
    image = argv[1]
    for spec in argv[2:]:
        name, box = spec.split(":", 1)
        x, y, w, h = (int(v) for v in box.split(","))
        px = pixels(image, x, y, w, h)
        background = Counter(px).most_common(1)[0][0]
        text = max(px, key=lambda p: abs(luminance(p) - luminance(background)))
        print(f"{name}\t{ratio(text, background):.2f}\ttext={text}\tbackground={background}")


if __name__ == "__main__":
    main(sys.argv)
