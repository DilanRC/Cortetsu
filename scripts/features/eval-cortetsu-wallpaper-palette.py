#!/usr/bin/env python3
"""Product eval for wallpaper-aware colour state without brand fallback loss."""
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
colours = (ROOT / "cortetsu/services/CortetsuColours.qml").read_text(encoding="utf-8")
design = (ROOT / "cortetsu/theme/CortetsuDesign.qml").read_text(encoding="utf-8")
wallpapers = (ROOT / "cortetsu/modules/CortetsuWallpapers.qml").read_text(encoding="utf-8")

criteria = {
    "FileView import": "import Quickshell.Io" in colours,
    "current scheme readback": "schemePath" in colours and "onFileChanged: reload()" in colours,
    "validated hex boundary": "normaliseHex" in colours and "#[0-9a-fA-F]{6}" in colours,
    "reactive active palette": "readonly property var activeColours:" in colours and "root.schemeColour(" in colours,
    "brand fallback": "Defaults.colorPrimary" in colours and all(token in design for token in ("Defaults.colorPrimary", "Defaults.colorSurface", "Defaults.colorWashi")),
    "danger semantic stable": 'colorVermillion: token("colorVermillion", readable(Defaults.colorVermillion' in design,
    "contrast fallback": all(token in design for token in ("Defaults.colorWashi", "Defaults.colorTetsu")),
    "readable text on any scheme": "function readable(" in design,
    "preview bridge": "CortetsuColours.load(text, true);" in wallpapers,
    "preview reset": "CortetsuColours.clearPreview();" in wallpapers and "function clearPreview(): void" in colours,
    "smart scheme gate": "if (CortetsuConfig.smartScheme)" in wallpapers,
}

missing = [name for name, passed in criteria.items() if not passed]
print(f"Wallpaper palette eval: {len(criteria) - len(missing)}/{len(criteria)}")
if missing:
    raise SystemExit("FAIL: " + ", ".join(missing))
