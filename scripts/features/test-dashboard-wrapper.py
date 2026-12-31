"""The launcher and the dashboard are built once per screen, by their hosts.

The drawer window used to build a second copy of each, never shown: a launcher
list with its icons and a whole dashboard, on every start and every monitor.
"""
import re
from pathlib import Path

MODULES = Path(__file__).resolve().parents[2] / "cortetsu/modules"
drawers = {path.name: path.read_text(encoding="utf-8") for path in (MODULES / "drawers").glob("*.qml")}
for name, source in drawers.items():
    for folder in ("dashboard", "launcher"):
        assert not re.search(rf'import "\.\./{folder}"', source), f"drawers/{name} builds the {folder} again"

owners = {"Dash": [], "LauncherHost": []}
for path in MODULES.rglob("*.qml"):
    if re.search(r'"Dash\.qml"', path.read_text(encoding="utf-8")):
        owners["Dash"].append(path.name)
assert owners["Dash"] == ["DashboardLayer.qml"], owners["Dash"]

# Surfaces that are closed at start are not compiled by it: they load by URL,
# and WarmUp compiles them afterwards. One it names must exist, and one that
# loads by URL and is not named would be slow to open the first time.
warm = (MODULES / "WarmUp.qml").read_text(encoding="utf-8")
named = set(re.findall(r'"([\w/]+\.qml)"', warm))
for file in named:
    assert (MODULES / file).is_file(), file
lazy = set()
for path in [*MODULES.rglob("*Wrapper.qml"), MODULES / "SettingsHost.qml", MODULES / "dashboard/DashboardLayer.qml"]:
    for file in re.findall(r'setSource\(Qt\.resolvedUrl\("([\w/]+\.qml)"\)', path.read_text(encoding="utf-8")):
        lazy.add(str((path.parent / file).relative_to(MODULES)))
# Of the pages of Settings, only the one it opens on.
lazy.add("settings/pages/HomePage.qml")
assert lazy - {"center/Content.qml"} == named, lazy ^ named
# "active: true" would build it at start whatever its Loader says.
for file in ("calendar", "hardware", "keyboards", "clipboard", "wallpaper", "claude", "cheatsheet"):
    assert "active: true" not in (MODULES / file / "Wrapper.qml").read_text(encoding="utf-8"), f"{file} is built at start"
# Opened while WarmUp still compiles it, the content arrives after the opening:
# what gives it the keyboard has to run then too.
for file in ("hardware", "keyboards", "clipboard", "wallpaper", "claude", "cheatsheet"):
    source = (MODULES / file / "Wrapper.qml").read_text(encoding="utf-8")
    assert source.count("Qt.callLater(root.present)") == 2 and "onLoaded: Qt.callLater(root.present)" in source, file
# The strip that opens the launcher is as wide as the launcher.
assert "launcherWindow?.panelSize?.width" in drawers["Panels.qml"]
assert "panelSize: Qt.size(launcher.width, launcher.height)" in (MODULES / "LauncherHost.qml").read_text(encoding="utf-8")
assert "settings/Content.qml" in lazy and "hardware/Content.qml" in lazy
print("PASS: one launcher and one dashboard per screen; closed surfaces wait for WarmUp")
