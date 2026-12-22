from pathlib import Path

repo = Path(__file__).resolve().parents[2]
services = (repo / "cortetsu/services/Notifs.qml").read_text(encoding="utf-8")

assert "import Quickshell.Services.Notifications" in services
assert "CortetsuHypr.fullscreenOn(screen)" in services
assert "CortetsuShellState.anySidebarOpen()" in services
# One relative-time clock for the whole list: a repeating Timer per NotifData
# woke the shell once per stored notification, history included.
data = (repo / "cortetsu/services/NotifData.qml").read_text(encoding="utf-8")
assert "repeat: true" not in data, "NotifData must not own a repeating timer"
assert "timeStrClock" in services and "running: root.list.length > 0" in services
# Waiting for a missing state file, or repeating a save the owner did not take,
# backs off instead of polling every second.
shell_notifs = (repo / "cortetsu/modules/CortetsuNotifications.qml").read_text(encoding="utf-8")
import re
for name, text, expected in (("Notifs.qml", services, 3), ("CortetsuNotifications.qml", shell_notifs, 3)):
    assert not re.search(r"interval:\s*1000\s+repeat:\s*true", text), f"{name}: a fixed 1 s retry polls forever"
    found = len(re.findall(r"\bCortetsuRetryTimer\s*\{", text))
    assert found == expected, f"{name}: {found} retries use CortetsuRetryTimer, {expected} expected"
print("PASS: notification backend uses Cortetsu Hyprland and screen-state contracts, one relative-time clock and backed-off retries")
