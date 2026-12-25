#!/usr/bin/env python3
"""The top edge of a material panel catches the light in every theme.

CortetsuInkPanel draws a one-pixel highlight along the top edge of a Washi
sheet. It once used `colorWashi`, which is Washi's dark ink, so every Washi
panel (Settings, Hardware, the Hub popouts) carried a black line across its
top. This renders the real panel in every theme and reads the pixels: on a
light ground the edge row must not be darker than the ground just below it.

Needs ImageMagick (`magick`), as `cortetsu realm qa` does.
"""
import json
import subprocess
import zlib
import struct
import tempfile
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

from settings_harness import ROOT, build_tree, run

SHELL = r"""import QtQuick
import QtQuick.Window
import Quickshell
import "modules"
import "components"
import "services"
import "theme"
import "theme/ThemeProfiles.js" as ThemeProfiles

ShellRoot {
    id: root
    readonly property string out: Quickshell.env("CORTETSU_RENDER_DIR")
    readonly property string theme: Quickshell.env("THEME_ID")
    readonly property var palette: CortetsuColours
    readonly property bool ready: CortetsuConfig.loaded && CortetsuThemes.reconciled
        && CortetsuDesign.materialStyle === (ThemeProfiles.tokens(theme).materialStyle ?? 0)
    Window {
        id: window
        width: 400; height: 240; visible: true; color: CortetsuDesign.colorSumi
        CortetsuInkPanel { x: 40; y: 40; width: 320; height: 160 }
    }
    Timer {
        interval: 800; running: root.ready
        onTriggered: window.contentItem.grabToImage(result => {
            result.saveToFile(`${root.out}/panel-${root.theme}.png`);
            console.log("PANEL_EDGE_PASS");
            Qt.quit();
        })
    }
}
"""


def luminance(rgb):
    def channel(c):
        c /= 255
        return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4
    r, g, b = (channel(c) for c in rgb)
    return 0.2126 * r + 0.7152 * g + 0.0722 * b


def pixel(image, x, y):
    """RGB of one pixel of Qt's 8-bit, non-interlaced PNG, with the standard
    library only: the CI image has no ImageMagick."""
    data = Path(image).read_bytes()
    assert data[:8] == b"\x89PNG\r\n\x1a\n", image
    pos, idat = 8, b""
    while pos < len(data):
        length, kind = struct.unpack(">I4s", data[pos:pos + 8])
        body = data[pos + 8:pos + 8 + length]
        if kind == b"IHDR":
            width, height, depth, colour, _, _, interlace = struct.unpack(">IIBBBBB", body)
        elif kind == b"IDAT":
            idat += body
        pos += 12 + length
    assert depth == 8 and interlace == 0 and colour in (2, 6), (depth, colour, interlace)
    bpp = 3 if colour == 2 else 4
    stride = width * bpp
    raw, previous = zlib.decompress(idat), bytearray(stride)
    for row in range(y + 1):
        start = row * (stride + 1)
        kind, line = raw[start], bytearray(raw[start + 1:start + 1 + stride])
        for i in range(stride):
            left = line[i - bpp] if i >= bpp else 0
            up = previous[i]
            corner = previous[i - bpp] if i >= bpp else 0
            if kind == 1:
                line[i] = (line[i] + left) & 255
            elif kind == 2:
                line[i] = (line[i] + up) & 255
            elif kind == 3:
                line[i] = (line[i] + (left + up) // 2) & 255
            elif kind == 4:
                p_ = left + up - corner
                pa, pb, pc = abs(p_ - left), abs(p_ - up), abs(p_ - corner)
                line[i] = (line[i] + (left if pa <= pb and pa <= pc else up if pb <= pc else corner)) & 255
        previous = line
    return tuple(previous[x * bpp:x * bpp + 3])


with tempfile.TemporaryDirectory(prefix="cortetsu-panel-edge-") as temporary:
    folder = Path(temporary)
    build_tree(folder)
    (folder / "panel.qml").write_text(SHELL, encoding="utf-8")
    palettes = json.loads((ROOT / "theme/ThemePalettes.json").read_text())

    def check(theme: str) -> None:
        output, _ = run(folder, "panel.qml", "panel", label=theme,
                        preferences={"schema": 1, "themeId": theme},
                        scheme={"schema": 2, "themeId": theme, "name": theme, "flavour": "default",
                                "variant": "tonal-spot", "origin": "theme", "colours": {}},
                        env={"CORTETSU_RENDER_DIR": str(folder), "THEME_ID": theme})
        assert "PANEL_EDGE_PASS" in output, output
        image = folder / f"panel-{theme}.png"
        # Panel at (40, 40): the highlight is the row at y = 1, mid-width.
        edge, below = pixel(image, 200, 41), pixel(image, 200, 60)
        ground = palettes[theme]["surface"].lstrip("#")
        if luminance(tuple(int(ground[k:k + 2], 16) for k in (0, 2, 4))) > 0.18:
            assert luminance(edge) >= luminance(below), f"{theme}: the top edge ({edge}) is darker than the paper below it ({below})"
        else:
            assert luminance(edge) > 0 and luminance(edge) <= 1

    with ThreadPoolExecutor(4) as pool:
        list(pool.map(check, palettes))

print(f"PASS: the top edge of a light panel is never a dark line, in {len(palettes)} themes")
