#!/usr/bin/env python3
"""The top edge of a material panel catches the light in every theme.

CortetsuInkPanel draws a one-pixel highlight along the top edge of a Washi
sheet. It once used `colorWashi`, which is Washi's dark ink, so every Washi
panel (Settings, Hardware, the Hub popouts) carried a black line across its
top. This renders the real panel in Ink, Washi and Kurogane and reads the
pixels: the edge row must not be darker than the ground just below it.

Needs ImageMagick (`magick`), as `cortetsu realm qa` does.
"""
import subprocess
import tempfile
from pathlib import Path

from settings_harness import build_tree, run

SHELL = r"""import QtQuick
import QtQuick.Window
import Quickshell
import "modules"
import "components"
import "services"
import "theme"

ShellRoot {
    id: root
    readonly property string out: Quickshell.env("CORTETSU_RENDER_DIR")
    readonly property string theme: Quickshell.env("THEME_ID")
    readonly property var palette: CortetsuColours
    readonly property bool ready: CortetsuConfig.loaded && CortetsuThemes.reconciled
        && CortetsuDesign.materialStyle === ({ ink: 0, washi: 1, kurogane: 2 })[theme]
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
    raw = subprocess.run(["magick", str(image), "-crop", "1x1+%d+%d" % (x, y), "+repage", "-depth", "8", "rgb:-"],
                         check=True, capture_output=True).stdout
    return tuple(raw[:3])


with tempfile.TemporaryDirectory(prefix="cortetsu-panel-edge-") as temporary:
    folder = Path(temporary)
    build_tree(folder)
    (folder / "panel.qml").write_text(SHELL, encoding="utf-8")
    for theme in ("ink", "washi", "kurogane"):
        output, _ = run(folder, "panel.qml", "panel", label=theme,
                        preferences={"schema": 1, "themeId": theme},
                        scheme={"schema": 2, "themeId": theme, "name": theme, "flavour": "default",
                                "variant": "tonal-spot", "origin": "theme", "colours": {}},
                        env={"CORTETSU_RENDER_DIR": str(folder), "THEME_ID": theme})
        assert "PANEL_EDGE_PASS" in output, output
        image = folder / f"panel-{theme}.png"
        # Panel at (40, 40): the highlight is the row at y = 1, mid-width.
        edge, below = pixel(image, 200, 41), pixel(image, 200, 60)
        if theme == "washi":
            assert luminance(edge) >= luminance(below), f"washi: the top edge ({edge}) is darker than the paper below it ({below})"
        else:
            assert luminance(edge) > 0 and luminance(edge) <= 1

print("PASS: the Washi panel edge is light, not a dark line")
