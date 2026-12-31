pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import "../controls"
import "../bluetooth" as Bluetooth

SettingsPage {
    id: root

    wide: true
    Bluetooth.BluetoothPage { context: root.context; Layout.fillWidth: true }
}
