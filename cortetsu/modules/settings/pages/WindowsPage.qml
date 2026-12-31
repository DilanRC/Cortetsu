pragma ComponentBehavior: Bound

import QtQuick
import "../controls"
import "../sections"

SettingsPage {
    id: root

    WindowsSection { context: root.context }
}
