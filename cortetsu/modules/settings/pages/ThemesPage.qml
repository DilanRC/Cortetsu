pragma ComponentBehavior: Bound

import QtQuick
import "../controls"
import "../sections"

SettingsPage {
    id: root

    ThemeGallery {}
    SettingsFlow {
        ThemeOptionsSection {}
        ThemeGeometrySection { collapsible: true }
    }
    SchemeSection { context: root.context }
    RelatedSection {
        controller: root.controller
        pages: ["background", "sync", "profiles"]
    }
}
