#!/usr/bin/env python3
"""Notification cards must be clickable wherever they sit.

A top Hub pushes the cards down. The input cutout used to be pinned at y 0 with
the cards' height, so their bottom (dismiss and action buttons) fell outside
the drawers' input mask and clicks went through to the window below.
"""
from pathlib import Path

regions = (Path(__file__).resolve().parents[2] / "cortetsu/modules/drawers/Regions.qml").read_text(encoding="utf-8")
cutout = regions.split("panel: root.panels.notifications", 1)[1].split("}", 1)[0]
assert "y:" not in cutout and "height:" not in cutout, cutout
print("PASS: the notification input cutout follows the cards")
