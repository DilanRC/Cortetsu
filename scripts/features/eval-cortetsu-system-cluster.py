from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
segment = (ROOT / "cortetsu/modules/CortetsuStatusSegment.qml").read_text(encoding="utf-8")
hub = (ROOT / "cortetsu/modules/BottomHub.qml").read_text(encoding="utf-8")
hover = (ROOT / "cortetsu/modules/CortetsuHoverSurfaceController.qml").read_text(encoding="utf-8")
assert "CortetsuIsland {}" in segment
import re
# Hub 2.0 sizes: the four system controls (volume, network, Bluetooth,
# battery) share one hit target; the notification/session ends are larger.
sizes = [int(n) for n in re.findall(r"buttonSize: (\d+)", segment)]
assert len(sizes) >= 5, sizes
system_sizes = sizes[:4]
assert len(set(system_sizes)) == 1, f"system controls disagree: {system_sizes}"
assert system_sizes[0] >= 40, f"hit target below 40 px: {system_sizes[0]}"
assert all(n >= system_sizes[0] for n in sizes[4:]), sizes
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
leave_trigger = hover.split("function leaveTrigger(trigger = \"\"): void", 1)[1].split("function enterPopup(): void", 1)[0]
assert "openTimer.stop();" in leave_trigger
panel_window = (ROOT / "cortetsu/modules/drawers/ContentWindow.qml").read_text(encoding="utf-8")
assert "visible: (panel?.visible ?? false) && (panel?.width ?? 0) > 0 && (panel?.height ?? 0) > 0 && (panel?.offsetScale ?? 1) < 1" in panel_window
assert "panels.popouts.isDetached || panels.popouts.currentName === \"wirelesspassword\"" in panel_window
button = (ROOT / "cortetsu/modules/HubButton.qml").read_text(encoding="utf-8")
interactions = (ROOT / "cortetsu/modules/drawers/Interactions.qml").read_text(encoding="utf-8")
assert "property real visualScale" in button and "scale: 1" in button
assert "if (!popouts.bottomAttached" in interactions
print("PASS: system cluster uses consistent hit targets, grouped surface, and hover ownership")
