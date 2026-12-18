import QtQuick
import "../../components"
import "WeTheme.js" as We

// A Workshop filter section as in Wallpaper Engine: «Todo · Ninguno» links,
// then one checkbox per Steam tag. Checked means shown; the owner turns an
// unchecked box into an excluded tag.
WeSection {
    id: root

    property var tags: []            // [{ key, label }]
    property var excluded: []
    // Tags this section leaves out by default (the PG13 and R ratings).
    property var defaults: []
    property string idPrefix
    signal toggledTag(string key)
    signal allRequested(bool on)

    readonly property bool changed: root.tags.some(tag => root.excluded.includes(tag.key) !== root.defaults.includes(tag.key))
    note: root.changed ? qsTr("(Filtrado)") : ""

    Row {
        spacing: 12
        WeButton { objectName: root.idPrefix + "All"; tone: "flat"; label: qsTr("Todo"); height: 20; textSize: We.fontNormal; ink: We.author; onClicked: root.allRequested(true) }
        WeButton { objectName: root.idPrefix + "None"; tone: "flat"; label: qsTr("Ninguno"); height: 20; textSize: We.fontNormal; ink: We.author; onClicked: root.allRequested(false) }
    }
    Repeater {
        model: root.tags
        delegate: WeCheck {
            required property var modelData
            objectName: root.idPrefix + "-" + modelData.key
            label: modelData.label
            checked: !root.excluded.includes(modelData.key)
            onToggled: root.toggledTag(modelData.key)
        }
    }
}
