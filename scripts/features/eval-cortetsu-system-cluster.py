from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
segment = (ROOT / "cortetsu/modules/CortetsuStatusSegment.qml").read_text(encoding="utf-8")
hub = (ROOT / "cortetsu/modules/BottomHub.qml").read_text(encoding="utf-8")
hover = (ROOT / "cortetsu/modules/CortetsuHoverSurfaceController.qml").read_text(encoding="utf-8")
assert "CortetsuIsland {}" in segment
import re
# Hub 2.0 sizes come from HubMetrics: the four system controls (volume,
# network, Bluetooth, battery) share one hit target (`statusButton`); the
# notification/session ends use the larger `button`.
names = re.findall(r"buttonSize: root\.metrics\.(\w+)", segment)
assert len(names) >= 5, names
assert names[:4] == ["statusButton"] * 4, f"system controls disagree: {names[:4]}"
assert all(name == "button" for name in names[4:]), names
metrics = (ROOT / "cortetsu/modules/HubMetrics.js").read_text(encoding="utf-8")
compact_block, standard_block = metrics.split("function of(compact, rowHeight)", 1)
compact = {key: int(value) for key, value in re.findall(r"\b(button|statusButton): (\d+)", compact_block)}
standard = {key: int(value) for key, value in re.findall(r"\b(button|statusButton): (\d+)", standard_block)}
for density, sizes in (("compact", compact), ("standard", standard)):
    assert set(sizes) == {"button", "statusButton"}, (density, sizes)
    assert sizes["button"] >= sizes["statusButton"], f"{density}: the ends are not smaller than the system controls: {sizes}"
# The compact density trades the 40 px target for a thinner Hub on purpose.
assert standard["statusButton"] >= 40, f"hit target below 40 px: {standard}"
assert "onHoveredChanged" in segment
assert "id: systemControlsHover" in segment
assert "signal systemControlsEntered()" in segment
assert "signal systemControlsExited()" in segment
assert "root.systemControlsEntered();" in segment
assert "root.systemControlsExited();" in segment
assert "root.syncSystemControlHover()" not in segment
assert "width: implicitWidth" in segment
assert "height: implicitHeight" in segment
assert "required property bool statusPopoutsEnabled" in segment
assert "statusPopoutsEnabled: CortetsuConfig.bar.popouts.statusIcons" in hub
assert "function cancelPending(): void" in hover
assert "function hasPendingPopup(): bool" in hover
assert "const samePending = pendingScreen === screen" in hover
assert "if (openTimer.running || (samePending && hasPendingPopup()))" in hover
assert "onStatusIconsChanged(): void" in hub
leave_trigger = hover.split("function leaveTrigger(trigger = \"\"): void", 1)[1].split("function scheduleClose(): void", 1)[0]
assert "openTimer.stop();" in leave_trigger
panel_window = (ROOT / "cortetsu/modules/drawers/ContentWindow.qml").read_text(encoding="utf-8")
assert "visible: (panel?.visible ?? false) && (panel?.width ?? 0) > 0 && (panel?.height ?? 0) > 0 && (panel?.offsetScale ?? 1) < 1" in panel_window
assert "panels.popouts.isDetached || panels.popouts.currentName === \"wirelesspassword\"" in panel_window
button = (ROOT / "cortetsu/modules/HubButton.qml").read_text(encoding="utf-8")
interactions = (ROOT / "cortetsu/modules/drawers/Interactions.qml").read_text(encoding="utf-8")
assert "property real visualScale" in button and "scale: 1" in button
assert "if (!popouts.bottomAttached" in interactions
print("PASS: system cluster uses consistent hit targets, grouped surface, and hover ownership")
