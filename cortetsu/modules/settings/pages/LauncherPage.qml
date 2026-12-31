pragma ComponentBehavior: Bound

import QtQuick
import "../controls"
import "../sections"

SettingsPage {
    id: root

    LauncherSection { context: root.context }
    OverviewSection { context: root.context }
}
