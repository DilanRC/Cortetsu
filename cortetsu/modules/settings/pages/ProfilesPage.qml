pragma ComponentBehavior: Bound

import QtQuick
import "../controls"
import "../sections"

SettingsPage {
    id: root

    SettingsFlow {
        KeptCopySection {}
        ThemeProfileSection {}
        ThemeResetSection {}
    }
}
