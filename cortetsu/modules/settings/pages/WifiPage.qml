pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import "../controls"
import "../network" as Network

SettingsPage {
    id: root

    wide: true
    Network.NetworkPage { context: root.context; Layout.fillWidth: true }
}
