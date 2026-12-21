import re
from pathlib import Path

repo = Path(__file__).resolve().parents[2]
modules = repo / "cortetsu/modules"
service = (modules / "CortetsuNotifications.qml").read_text(encoding="utf-8")
hub = (modules / "BottomHub.qml").read_text(encoding="utf-8")
notifs = (repo / "cortetsu/services/Notifs.qml").read_text(encoding="utf-8")
notif_data = (repo / "cortetsu/services/NotifData.qml").read_text(encoding="utf-8")
view = (modules / "notifications/Notification.qml").read_text(encoding="utf-8")
wrapper = (modules / "notifications/Wrapper.qml").read_text(encoding="utf-8")

for marker in ("notifs.json", "notification-status.json", "property int count", "property bool dnd", "watchChanges: true"):
    assert marker in service, marker
assert "import qs.services" not in hub
assert "CortetsuNotifications.count" in hub and "CortetsuNotifications.dnd" in hub
assert not re.search(r"(?<!Cortetsu)Notifs\.", hub)
assert "notification-status.json" in notifs and "property bool dnd" in notifs
assert "property var list: []" in notifs
assert "property list<NotifData> list" not in notifs
assert "property int revision: 0" in notifs
# Drawing the popups and saving an arrival must not walk the history.
assert "return root.popupItems;" in notifs
assert "HistoryModel.patchRequest(" in notifs
assert "function notClosed(): var" in notifs
assert "function popups(): var" in notifs
assert "NotificationServer" in notifs and "modelData.close()" in view
assert "function inspect(): string" in notifs
assert "import Quickshell.Io" in notifs
assert "NotificationModel.popupsOn(Notifs.popups(), fullscreen, suppressed)" in wrapper
assert "expanded: CortetsuConfig.notificationOpenExpanded" in wrapper
assert "visibleNotifications" not in wrapper
assert "implicitWidth: 320" in wrapper
assert "CortetsuIconBadge" in view
for text in (notifs, notif_data, view):
    assert "Caelestia" not in text and "GlobalConfig" not in text
print("PASS: Bottom Hub notification state is Cortetsu-owned and XDG-backed")
