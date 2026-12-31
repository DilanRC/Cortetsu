pragma ComponentBehavior: Bound

import QtQuick
import "../controls"
import "../sections"

SettingsPage {
    id: root

    WallpaperSection { context: root.context }
    VisualiserSection {}
    WidgetsSection { context: root.context }
    ScenesSection { context: root.context }
}
