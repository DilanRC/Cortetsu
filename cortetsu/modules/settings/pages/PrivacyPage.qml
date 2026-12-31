pragma ComponentBehavior: Bound

import QtQuick
import "../controls"
import "../sections"

SettingsPage {
    id: root

    PrivacySection { context: root.context }
    RelatedSection {
        controller: root.controller
        pages: ["windows", "notifications", "capture", "automation"]
    }
}
