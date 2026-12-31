pragma ComponentBehavior: Bound

import QtQuick
import "../controls"
import "../sections"

SettingsPage {
    id: root

    ScreensSection { context: root.context }
}
