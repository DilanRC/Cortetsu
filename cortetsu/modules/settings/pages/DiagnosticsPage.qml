pragma ComponentBehavior: Bound

import QtQuick
import "../controls"
import "../sections"

SettingsPage {
    id: root

    DiagnosticsSection { context: root.context }
}
