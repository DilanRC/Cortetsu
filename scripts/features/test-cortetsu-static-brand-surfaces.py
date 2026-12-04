#!/usr/bin/env python3
"""Every first-party surface that shows the Cortetsu mark uses the shared renderer.

The mark's size and colour belong to each surface's design; the contract is
that the mark is drawn by CortetsuEvolvingMark in monochrome (so it follows
the theme), never by loading the raw SVG, and that static surfaces do not
animate it.
"""
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
QML = sorted((ROOT / "cortetsu/modules").rglob("*.qml"))
RAW = "assets/branding/cortetsu-mark-ascended.svg"

assert not [p for p in QML if RAW in p.read_text(encoding="utf-8")], "a surface loads the raw mark SVG"

def marks(path):
    text = path.read_text(encoding="utf-8")
    parts = text.split("CortetsuEvolvingMark {")[1:]
    return [part.split("}", 1)[0] for part in parts]

STATIC = ["osd/FullContent.qml"]
CONTEXTUAL = ["lock/LockCard.qml", "SessionHost.qml"]
for name in STATIC + CONTEXTUAL:
    blocks = marks(ROOT / "cortetsu/modules" / name)
    assert blocks, f"{name} lost its mark"
    for block in blocks:
        assert "monochrome: true" in block and "monochromeColor:" in block, name
        assert any(k in block for k in ("Layout.preferredWidth:", "width:", "anchors.fill: parent")), f"{name}: the mark has a fixed box"
# The lock mark answers with colour (rejected, accepted) and moves only
# when motion is allowed.
lock = (ROOT / "cortetsu/modules/lock/LockCard.qml").read_text(encoding="utf-8")
assert "animated: !CortetsuDesign.reducedMotion" in lock
for name in STATIC:
    assert all("animated: false" in block for block in marks(ROOT / "cortetsu/modules" / name)), name

session = (ROOT / "cortetsu/modules/SessionHost.qml").read_text(encoding="utf-8")
assert 'phase: window.open ? "Awakening" : "Human"' in session, "the session mark reflects its state"
assert "phase: root.markPhase" in (ROOT / "cortetsu/modules/lock/LockCard.qml").read_text(encoding="utf-8")
hub_button = (ROOT / "cortetsu/modules/HubButton.qml").read_text(encoding="utf-8")
assert "CortetsuEvolvingMark" in hub_button and "root.buttonSize * 0.68" in hub_button

print("PASS: product surfaces draw the mark with the shared, theme-following renderer")
