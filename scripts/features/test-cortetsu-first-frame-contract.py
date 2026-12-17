#!/usr/bin/env python3
"""Static contract of the first-frame decisions for the lock screen and the OSD.

Measured in the nested harness (features/bench-osd-lock-latency.py, numbers in
docs/PERFORMANCE.md):
- the OSD lives in the always-mapped drawer window and is already built, so its
  first frame is one vsync; making it lazy (Loader) would add what it removes;
- the lock surface built its whole scene before painting (~295 ms to the first
  frame with two outputs); now the mark, clock and password field come first
  and the rest is built after the first frame, asynchronously.
"""
import re
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2] / "cortetsu/modules"
card = (ROOT / "lock/LockCard.qml").read_text(encoding="utf-8")
surface = (ROOT / "lock/LockSurface.qml").read_text(encoding="utf-8")
panels = (ROOT / "drawers/Panels.qml").read_text(encoding="utf-8")

# LockCard: the deferred scene sits in one asynchronous Loader gated by `decorated`.
assert "property bool decorated: true" in card, "a card with no surface to wait for builds everything"
decor = card.index('objectName: "lockDecor"')
loader = card[card.rindex("Loader {", 0, decor):]
assert re.search(r"active: root\.decorated\s+asynchronous: true", loader), "lockDecor must be async and gated"
sky = card[card.rindex("Loader {", 0, card.index('objectName: "lockSkyLoader"')):]
assert re.search(r"active: root\.ambientMotion\s+asynchronous: true", sky.split("sourceComponent")[0]), "the sky must be async and gated"
assert "readonly property bool ambientMotion: root.decorated && !root.classic" in card, "the sky is gated on the built, non-Clásico scene"

# What a locked screen must show at once stays outside the Loader.
for name in ("lockBrand", "lockCenter", "lockMark", "lockClock", "lockPasswordField"):
    at = card.index(f'objectName: "{name}"')
    assert at < decor, f"{name} must be built before the deferred scene"
mark_loader = card[card.rindex("Loader {", 0, card.index('objectName: "lockMark"')):card.index('objectName: "lockMark"')]
assert "asynchronous" not in mark_loader, "the mark is part of the first frame"
# What waits for the first frame is inside it.
for name in ("lockBubbles", "lockMedia", "lockMissed", "lockStatusBar", "lockSessionControls"):
    assert card.index(f'objectName: "{name}"') > decor, f"{name} belongs to the deferred scene"

# LockSurface: the flag flips on the surface's first swap and gates card and backdrop.
assert "property bool firstFrameDone: false" in surface
assert re.search(r"target: keyboardFocus\.Window\.window\s+enabled: !root\.firstFrameDone\s+"
                 r"function onFrameSwapped\(\): void \{ root\.firstFrameDone = true \}", surface)
assert "decorated: root.firstFrameDone" in surface
assert "source: root.firstFrameDone ? CortetsuWallpapers.actualCurrent" in surface
assert "layer.enabled: status === Image.Ready" in surface, "the blur effect waits for the image"
assert "asynchronous: true" in surface and "sourceSize.width: root.width / 2" in surface
# PAM, keys and the release never wait for the decor.
assert "keyboardFocus" in surface and "pam.handleKey(event)" in surface

# OSD: built with the drawer window, never created when it shows.
block = panels[panels.index("Osd.Wrapper {") - 200:panels.index("Osd.Wrapper {")]
assert "Loader" not in block, "Osd.Wrapper must stay instantiated: its first frame is one vsync"
# The mini OSD is one variant in a Loader that is always active and loads in
# the same frame: only the chosen variant exists, and it exists before it shows.
def block_at(text: str, start: int) -> str:
    """The `{ ... }` block that opens at or after `start`, braces balanced."""
    depth, begin = 0, text.index("{", start)
    for index in range(begin, len(text)):
        depth += {"{": 1, "}": -1}.get(text[index], 0)
        if depth == 0:
            return text[start:index + 1]
    raise AssertionError("unbalanced block")


mini_start = panels.rindex("Loader {", 0, panels.index('objectName: "miniOsd"'))
mini = block_at(panels, mini_start)
mini = "\n".join(line for line in mini.splitlines() if not line.strip().startswith("//"))
assert "Loader {" in mini and "active: true" in mini and "asynchronous: false" in mini, mini
assert "sourceComponent: sources[variant] ?? floatingMini" in mini and "capsule: capsuleMini" in mini
# OSD 2.0: the default is the floating slab, never the capsule at the top
# centre, and a damaged choice builds the default, not the old capsule.
registry = (ROOT / "SurfaceRegistry.js").read_text(encoding="utf-8")
assert re.search(r'name: "miniOsd", fallback: "floating"', registry), "the mini OSD falls back to the floating slab"
assert "MiniPlacement.place(" in mini, "the mini OSD is placed by osd/MiniPlacement.js"
# Anchors that change with the variant fix the Loader's height for the next one.
assert "anchors." not in mini, "the mini OSD is placed by x and y, not by anchors"

assert "shown" not in mini.split("active:")[1].split("\n")[0], "the loader must not follow `shown`"
for item in ("Osd.MiniSlider {", "Osd.MiniFloating {", "Osd.MiniMinimal {"):
    assert panels.count(item) == 1, item
assert "visible: opacity > 0" in panels and "opacity: shown ? 1 : 0" in panels
print("PASS: the lock builds its mark, clock and field first and the rest after the first frame; the OSD stays pre-built in the drawer window")
