pragma ComponentBehavior: Bound

import QtQuick
import "../controls"
import "../sections"

SettingsPage {
    id: root

    NotificationsSection { context: root.context }
    OsdSection {}
}
