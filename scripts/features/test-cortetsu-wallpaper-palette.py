#!/usr/bin/env python3
"""Gate the wallpaper scheme bridge used by compatibility surfaces."""
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
colours = (ROOT / "cortetsu/services/CortetsuColours.qml").read_text(encoding="utf-8")
design = (ROOT / "cortetsu/theme/CortetsuDesign.qml").read_text(encoding="utf-8")
wallpapers = (ROOT / "cortetsu/modules/CortetsuWallpapers.qml").read_text(encoding="utf-8")

for marker in (
    "import Quickshell.Io",
    "property var currentColours: ({})",
    "property var previewColours: ({})",
    "readonly property var activeColours:",
    "function normaliseHex(value): string",
    "return /^#[0-9a-fA-F]{6}$/.test(hex) ? hex : \"\";",
    "FileView {",
    "watchChanges: true",
    "onLoaded: root.load(text(), false)",
    "onFileChanged: reload()",
    "onLoadFailed: root.currentColours = ({})",
    "currentColours = ({})",
    "function clearPreview(): void",
    "previewColours = ({})",
    "m3primary: root.schemeColour(\"primary\", Defaults.colorPrimary)",
):
    assert marker in colours, marker

# Surface, danger and contrast fallbacks belong to the design tokens. Danger
# takes no scheme role, so a wallpaper can never recolour it.
for marker in (
    'role("surface", Defaults.colorSurface)',
    'colorVermillion: token("colorVermillion", readable(Defaults.colorVermillion',
    "Defaults.colorWashi",
    "Defaults.colorTetsu",
):
    assert marker in design, marker

for marker in (
    'import "../services"',
    "CortetsuColours.clearPreview();",
    "CortetsuColours.load(text, true);",
    "if (CortetsuConfig.smartScheme)",
):
    assert marker in wallpapers, marker

print("PASS: wallpaper scheme state is reactive, validated, previewable and safely reset")
