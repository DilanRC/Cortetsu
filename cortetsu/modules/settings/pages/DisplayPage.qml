pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import "../controls"
import "../display" as Display

SettingsPage {
    id: root

    pinnedInset: displayPage.pinnedInset
    Display.DisplayPage { id: displayPage; context: root.context; Layout.fillWidth: true }
}
