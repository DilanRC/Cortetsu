pragma ComponentBehavior: Bound

import QtQuick
import "../controls"
import "../sections"

SettingsPage {
    id: root

    BottomHubSection { context: root.context }
    DashboardSection { context: root.context }
}
