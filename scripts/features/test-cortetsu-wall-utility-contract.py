#!/usr/bin/env python3
from __future__ import annotations

import argparse
import json
import tomllib
from pathlib import Path


ROOT = Path(__file__).resolve().parents[2]
CONTRACT_PATH = ROOT / "cortetsu/contracts/wall-utility.json"


def read_json(path: Path) -> dict:
    with path.open(encoding="utf-8") as handle:
        value = json.load(handle)
    assert isinstance(value, dict), path
    return value


contract = read_json(CONTRACT_PATH)
with (ROOT / "cortetsu.toml").open("rb") as handle:
    manifest = tomllib.load(handle)
with (ROOT / "dotfiles/home/.config/cortetsu/ui.toml").open("rb") as handle:
    ui = tomllib.load(handle)

assert contract["schema"] == 1
assert contract["id"] == "wall-utility-bcde"
assert contract["product"] == "Cortetsu"
assert contract["direction"] == {
    "wallpaperAware": True,
    "utilityFirst": True,
    "workbenchSettings": True,
    "configurableModularity": True,
}
assert contract["entrypoint"] == "modules/wallpaper/Content.qml"
assert contract["host"] == "modules/RetainedSurfacesHost.qml"
assert contract["wrapper"] == "modules/wallpaper/Wrapper.qml"
assert contract["configSource"] == "dotfiles/home/.config/cortetsu/ui.toml"
assert contract["runtimePreferences"] == "XDG config file cortetsu/preferences.json"
assert manifest["product"]["wall_utility"]["contract"] == "cortetsu/contracts/wall-utility.json"
assert manifest["product"]["wall_utility"]["config"] == contract["configSource"]
assert manifest["product"]["wall_utility"]["preferences"] == contract["runtimePreferences"]
assert set(contract["states"]) == {"idle", "selected", "applying", "applied", "failed"}
assert contract["modularity"] == {
    "dashboard": {
        "host": "modules/DashboardHost.qml",
        "content": "modules/dashboard/Dash.qml",
        "configPath": "dashboard",
        "moduleFlags": {
            "weather": "showWeather",
            "media": "showMedia",
            "performance": "showPerformance",
            "cpu": "performance.showCpu",
            "gpu": "performance.showGpu",
            "memory": "performance.showMemory",
            "storage": "performance.showStorage",
            "network": "performance.showNetwork",
            "battery": "performance.showBattery",
        },
    },
}
assert contract["screenPolicy"] == {
    "surfaceOwnership": "monitor-local",
    "shortcutTarget": "active-monitor",
    "selectionTarget": "clicked-monitor",
}
assert contract["applyLifecycle"]["acknowledgement"].endswith("cortetsu/wallpaper/path.txt")
assert contract["applyLifecycle"]["cosmicPolicy"] == "combined-success-pulse-only"
assert "cortetsu-apply-wallpaper-colors" in contract["applyLifecycle"]["smartSchemeAcknowledgement"]

for relative in (contract["entrypoint"], contract["host"], contract["wrapper"], contract["configSource"]):
    assert (ROOT / ("cortetsu" if relative.startswith("modules/") else "") / relative).is_file(), relative

wall_utility = ui["wall_utility"]
for key, expected in {
    "surface_radius": "shape.radius_surface",
    "panel_motion": "motion.panel_ms",
    "orbit_motion": "motion.standard_ms",
    "crossfade_motion": "motion.standard_ms",
    "orbit_top_gap": "spacing.section",
    "orbit_bottom_gap": "spacing.section",
    "footer_gap": "spacing.compact",
    "category_gap": "spacing.compact",
}.items():
    assert wall_utility[key] == expected, key

build = (ROOT / "cortetsu/bin/build-runtime.sh").read_text(encoding="utf-8")
controller = (ROOT / "cortetsu/modules/WallpaperController.qml").read_text(encoding="utf-8")
shell = (ROOT / "cortetsu/shell.qml").read_text(encoding="utf-8")
display_controller = (ROOT / "cortetsu/modules/DisplayController.qml").read_text(encoding="utf-8")
hub = (ROOT / "cortetsu/modules/BottomHub.qml").read_text(encoding="utf-8")
full_osd = (ROOT / "cortetsu/modules/osd/FullContent.qml").read_text(encoding="utf-8")
orbital_widget = (ROOT / "cortetsu/modules/desktop/widgets/OrbitalWidget.qml").read_text(encoding="utf-8")
host = (ROOT / "cortetsu/modules/SurfaceWindowsHost.qml").read_text(encoding="utf-8")
service = (ROOT / "cortetsu/modules/CortetsuWallpapers.qml").read_text(encoding="utf-8")
content = (ROOT / "cortetsu/modules/wallpaper/Content.qml").read_text(encoding="utf-8")
wrapper = (ROOT / "cortetsu/modules/wallpaper/Wrapper.qml").read_text(encoding="utf-8")
dashboard_host = (ROOT / "cortetsu/modules/DashboardHost.qml").read_text(encoding="utf-8")
dashboard = (ROOT / "cortetsu/modules/dashboard/Dash.qml").read_text(encoding="utf-8")

assert 'WALL_UTILITY_CONTRACT="$REPO/cortetsu/contracts/wall-utility.json"' in build
assert 'install -m 0644 "$WALL_UTILITY_CONTRACT" "$STAGING/wall-utility.json"' in build
assert "wall-utility.json" in build
# Wallpaper and Display are the shared retained-surface controller: open(screen)
# for the full OSD and the desktop widget, openActive() for shortcuts and IPC.
shared = (ROOT / "cortetsu/modules/RetainedSurfaceController.qml").read_text(encoding="utf-8")
assert "pragma Singleton" in controller
assert "RetainedSurfaceController {" in controller and "RetainedSurfaceController {" in display_controller
assert "function open(screen): void" in shared
assert "function openActive(): void" in shared
assert "readonly property var wallpaperController: WallpaperController" in shell
assert 'ipcTarget: "wallpapermanager"' in controller
assert 'surfaceKey: "displayManager"' in display_controller
assert "CortetsuShellState.forScreen(screen) : CortetsuShellState.forActive()" in shared
assert "if (anyOpen())\n            close();\n        else\n            openActive();" in shared
assert "function open(): void { root.openActive(); }" in shared
assert "WallpaperController.open(root.screen);" in full_osd
assert "WallpaperController.open(screen);" in orbital_widget
assert "candidate === screen" not in hub
assert "Wallpaper.Wrapper { screen: window.place; screenState: window.screenState }" in host
assert "wallpaperManager: wallpaperComponent" in host
assert '? "applying"' in service and ': "idle"' in service
assert '"cortetsu-wallpaper-select", target' in service
assert 'cortetsu/wallpaper/path.txt' in service
assert "onWallpaperApplySucceeded" in content
assert "cosmicPulse" in content
assert 'import "../settings"' in content
assert "function returnToSettings(): void" in content
assert 'SettingsController.select("wallpaper")' in content
assert 'tooltipText: qsTr("Ajustes de fondo")' in content
assert "pendingScheme" in (ROOT / "cortetsu/modules/launcher/services/Schemes.qml").read_text(encoding="utf-8")
assert "wallUtility" in content + wrapper
assert "CortetsuDesign.wallUtilityPanelMotionMs" in wrapper
assert "CortetsuDesign.wallUtilityOrbitTopGap" in content
assert "CortetsuDesign.wallUtilityOrbitBottomGap" in content
assert contract["modularity"]["dashboard"]["host"] == "modules/DashboardHost.qml"
assert contract["modularity"]["dashboard"]["content"] == "modules/dashboard/Dash.qml"
assert "readonly property bool dashboardEnabled" in dashboard_host
assert "sourceComponent: root.currentKey" in dashboard
assert "id: mediaZone" in dashboard
assert "id: performanceZone" in dashboard

parser = argparse.ArgumentParser()
parser.add_argument("--runtime", type=Path)
parser.add_argument(
    "--historical",
    action="store_true",
    help="validate a previous generation without requiring the latest contract fields",
)
args = parser.parse_args()
if args.runtime:
    installed = read_json(args.runtime / "wall-utility.json")
    if args.historical:
        assert installed["schema"] == contract["schema"]
        assert installed["id"] == contract["id"]
        assert installed["product"] == contract["product"]
        assert installed["direction"] == contract["direction"]
        assert set(installed["states"]) == set(contract["states"])
        print(f"PASS: historical Wall Utility contract remains compatible with {args.runtime}")
    else:
        assert installed == contract
        print(f"PASS: installed Wall Utility contract matches {args.runtime}")
else:
    print("PASS: Wall Utility BCDE source contract and ownership are valid")
