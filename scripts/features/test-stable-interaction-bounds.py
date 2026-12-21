#!/usr/bin/env python3
"""Regression guard for stable hitboxes across first-party dense controls."""

from pathlib import Path


ROOT = Path(__file__).resolve().parents[2]
row = (ROOT / "cortetsu/components/CortetsuListRow.qml").read_text(encoding="utf-8")
button = (ROOT / "cortetsu/components/CortetsuButton.qml").read_text(encoding="utf-8")
rail = (ROOT / "cortetsu/modules/CortetsuAppRail.qml").read_text(encoding="utf-8")
tile = (ROOT / "cortetsu/components/CortetsuActionTile.qml").read_text(encoding="utf-8")
battery = (ROOT / "cortetsu/modules/bar/popouts/CortetsuBatteryPopup.qml").read_text(encoding="utf-8")

assert "scale: 1" in button
assert "property real visualScale" in row
assert "scale: root.visualScale" in row
assert "scale: 1" in row
assert "scale: appMouse" not in rail
assert "hovered: appMouse.containsMouse" in rail
assert "scale: root.visualScale" in tile and "property real visualScale" in tile
assert "hovered: root.hovered" in tile
assert "pressed: root.pressed" in tile
# The Hub 2.0 battery popup is read-only text and a meter: no pressable rows left.
assert "MouseArea" not in battery and "stateLayer" not in battery

print("PASS: dense first-party controls keep stable pointer bounds")
