#!/usr/bin/env python3
"""Deterministic eval for honest, consistent power state presentation."""
from pathlib import Path

from settings_sources import pages_text

ROOT = Path(__file__).resolve().parents[2]
service = (ROOT / "cortetsu/services/CortetsuPower.qml").read_text(encoding="utf-8")
qsd = (ROOT / "cortetsu/modules/osd/FullContent.qml").read_text(encoding="utf-8")
hub = (ROOT / "cortetsu/modules/BottomHub.qml").read_text(encoding="utf-8")
dashboard = (ROOT / "cortetsu/modules/dashboard/Dash.qml").read_text(encoding="utf-8")
settings = pages_text()
lock = (ROOT / "cortetsu/modules/lock/LockSurface.qml").read_text(encoding="utf-8")
popup = (ROOT / "cortetsu/modules/bar/popouts/CortetsuBatteryPopup.qml").read_text(encoding="utf-8")
monitor = (ROOT / "cortetsu/modules/BatteryMonitor.qml").read_text(encoding="utf-8")

checks = {
    "clamps and rejects unready readings": all(marker in service for marker in (
        "root.ready && Number.isFinite(raw)",
        "raw >= 0",
        "Math.min(1, raw)",
        ": -1;",
    )),
    "unavailable battery has no fake percentage": all(marker in service for marker in (
        "property bool hasBattery: root.laptopBattery && root.available",
        "property int percent: root.hasBattery ? Math.round(root.value * 100) : -1",
    )),
    # Hub 2.0 reads the charge state from batteryState, the same field the
    # battery popup uses, so "plugged" and "charging" stay distinct.
    "BottomHub uses shared critical state": all(marker in hub for marker in (
        'CortetsuPower.batteryState === "charging"',
        "CortetsuPower.critical",
        "CortetsuPower.percent",
    )),
    "OSD uses shared capability": all(marker in qsd for marker in (
        "CortetsuPower.hasBattery",
        "CortetsuPower.percent",
        "CortetsuPower.critical",
    )),
    "surfaces use one value source": all("CortetsuPower" in text for text in (dashboard, settings, lock, popup)),
    "monitor starts and reacts through service": all(marker in monitor for marker in (
        "property var power: CortetsuPower",
        "target: root.power",
        "onPercentChanged",
        "Component.onCompleted: root.inspect()",
    )),
    "progress bar preserves unavailable sentinel": "value: CortetsuPower.value" in popup,
    "power profile provider is imported": "import Quickshell.Services.UPower" in popup,
}

assert all(checks.values()), [name for name, passed in checks.items() if not passed]
print(f"CortetsuPower eval: {sum(checks.values())}/{len(checks)}")
