pragma ComponentBehavior: Bound

import QtQuick
import "../controls"
import "../sections"

SettingsPage {
    id: root

    PowerSection { context: root.context }
}
