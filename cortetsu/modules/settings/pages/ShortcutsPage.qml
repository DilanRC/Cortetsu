pragma ComponentBehavior: Bound

import QtQuick
import "../controls"
import "../sections"

SettingsPage {
    id: root

    ShortcutsSection { objectName: "shortcutsSection"; context: root.context }
}
