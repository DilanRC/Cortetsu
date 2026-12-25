#!/usr/bin/env python3
"""Every translucent ground is blurred behind and stays readable over anything.

The floor in CortetsuGlass.qml is a promise: at that opacity the secondary
text of every theme keeps 4.5:1 with black or white behind the ground. This
works the ratio out again for each theme, so a new one cannot break it.
"""
import json
import re
from pathlib import Path

REPO = Path(__file__).resolve().parents[2]
QML = REPO / "cortetsu"
GLASS = (QML / "theme/CortetsuGlass.qml").read_text()
LIGHT, DARK = map(float, re.search(r"floor: CortetsuDesign\.lightGround \? ([\d.]+) : ([\d.]+)", GLASS).groups())
PROFILES = json.loads((QML / "platform-rs/templates/theme-profiles.json").read_text())
DEFAULTS = dict(re.findall(r'var (color\w+) = "(#\w{6})"', (QML / "theme/CortetsuDesignDefaults.js").read_text()))


def channels(colour: str) -> list[int]:
    return [int(colour[i:i + 2], 16) for i in (1, 3, 5)]


def luminance(values: list[float]) -> float:
    linear = [v / 255 / 12.92 if v / 255 <= 0.04045 else ((v / 255 + 0.055) / 1.055) ** 2.4 for v in values]
    return sum(w * c for w, c in zip((0.2126, 0.7152, 0.0722), linear))


def contrast(a: list[float], b: list[float]) -> float:
    high, low = sorted((luminance(a), luminance(b)), reverse=True)
    return (high + 0.05) / (low + 0.05)


for name, tokens in PROFILES.items():
    ground = channels(tokens.get("colorSumi", DEFAULTS["colorSumi"]))
    text = channels(tokens.get("colorOnSurfaceVariant", DEFAULTS["colorMuted"]))
    floor = LIGHT if luminance(ground) > 0.5 else DARK
    for behind in (0, 255):
        ratio = contrast(text, [floor * g + (1 - floor) * behind for g in ground])
        assert ratio >= 4.5, f"{name}: secondary text is {ratio:.2f}:1 at {floor} over {behind}"

# Every window that can hold a ground asks for the blur, and only there: a
# whole-layer rule would blur the full screen on each frame of what is below.
for path in ("components/containers/StyledWindow.qml", "modules/BottomHub.qml", "modules/screenshare/ScreenSharePicker.qml"):
    assert "BackgroundEffect.blurRegion: GlassRegion" in (QML / path).read_text(), path
# A destroyed ground leaves its area with nothing to measure until it goes.
region = (QML / "components/containers/GlassRegion.qml").read_text()
assert "modelData?.radius" in region and "modelData.radius" not in region, "a destroyed ground is read"
rules = (REPO / "dotfiles/home/.config/hypr/hyprland/rules.lua").read_text()
assert not re.search(r'namespace = "cortetsu-[^\n]*blur', rules), "a layer rule blurs a whole Cortetsu window"
for path in ("components/CortetsuInkPanel.qml", "modules/CortetsuIsland.qml"):
    source = (QML / path).read_text()
    assert "CortetsuGlass.add(root)" in source and "CortetsuGlass.remove(root)" in source, path
print(f"PASS: {len(PROFILES)} themes readable at {DARK} and {LIGHT} over black and white")
