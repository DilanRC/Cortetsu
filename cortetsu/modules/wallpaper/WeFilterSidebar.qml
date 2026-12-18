import QtQuick
import QtQuick.Controls
import "../../components"
import "WeTheme.js" as We

// The filter column, only present while «Filtrar resultados» is on. The
// owner fills it (Instalados and Workshop have different sections); the reset
// button is always the first row.
Item {
    id: root

    property bool resetEnabled: true
    default property alias content: column.data
    signal resetRequested()

    implicitWidth: We.sidebarWidth + 14

    Flickable {
        id: flick
        anchors.fill: parent
        contentWidth: width
        contentHeight: column.implicitHeight
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        ScrollBar.vertical: WeScrollBar {}
        Column {
            id: column
            width: We.sidebarWidth
            spacing: 14
            WeButton {
                objectName: "resetFilters"
                width: parent.width
                tone: "accent"
                icon: "refresh"
                label: qsTr("Restablecer filtros")
                disabled: !root.resetEnabled
                onClicked: root.resetRequested()
            }
        }
    }
}
