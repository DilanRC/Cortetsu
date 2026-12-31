pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import "../controls"
import ".."

SettingsPage {
    id: root

    wide: true
    NetworkPage { context: root.context; Layout.fillWidth: true }
}
