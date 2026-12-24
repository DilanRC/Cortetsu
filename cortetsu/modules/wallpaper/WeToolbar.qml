import QtQuick
import QtQuick.Controls
import ".."
import "../../components"
import "../../theme"
import "../CortetsuTypography.js" as CortetsuTypography
import "WeTheme.js" as We

// Tool row under the tabs: black search field, «Filtrar resultados» (it
// toggles the sidebar and says «(Filtrado)» in orange while filters are on),
// the direction arrow and the sort drop-down.
Item {
    id: root

    property alias text: box.text
    property string placeholderText: qsTr("Buscar")
    property bool filtersOpen: false
    property bool filtered: false
    property var sortModel: []
    property string sortKey
    property bool sortOpen: false
    property bool descending: false
    property bool showDirection: true
    property bool wide: true
    signal accepted()
    signal filtersToggled()
    signal sortActivated(string key)
    signal sortToggled()
    signal directionToggled()

    implicitHeight: 34
    z: 6

    function focusSearch(): void { box.field.forceActiveFocus(); }
    function selectAll(): void { box.field.selectAll(); }
    readonly property var searchField: box.field

    WeSearch {
        id: box
        x: We.margin
        width: Math.min(255, root.width * 0.34)
        placeholderText: root.placeholderText
        onAccepted: root.accepted()
    }

    WeButton {
        id: filterButton
        objectName: "weFilterToggle"
        x: box.x + box.width + 9
        height: 32
        tone: "accent"
        icon: "checklist"
        textSize: We.fontNormal
        label: qsTr("Filtrar resultados")
        suffix: root.filtered ? qsTr("(Filtrado)") : ""
        tooltipText: root.filtersOpen ? qsTr("Ocultar los filtros") : qsTr("Mostrar los filtros")
        onClicked: root.filtersToggled()
    }
    WeDropdown {
        id: sortField
        objectName: "weSort"
        anchors.right: parent.right
        anchors.rightMargin: root.wide ? 15 : We.margin
        width: Math.min(220, root.width * 0.3)
        height: 32
        model: root.sortModel
        current: root.sortKey
        open: root.sortOpen
        onActivated: key => root.sortActivated(key)
        onToggled: root.sortToggled()
    }
    // design-lint: allow layout-small-target: Wallpaper Engine's control metrics; the pointer target is the whole row or control
    Item {
        objectName: "weDirection"
        visible: root.showDirection
        anchors.right: sortField.left
        anchors.rightMargin: 4
        width: 28
        height: 32
        activeFocusOnTab: visible
        Accessible.role: Accessible.Button
        Accessible.name: root.descending ? qsTr("Orden descendente") : qsTr("Orden ascendente")
        CortetsuIcon {
            anchors.centerIn: parent
            text: root.descending ? "arrow_drop_down" : "arrow_drop_up"
            iconSize: CortetsuTypography.iconLargePx
            color: We.text
        }
        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: root.directionToggled()
        }
        Keys.onReturnPressed: root.directionToggled()
        Keys.onSpacePressed: root.directionToggled()
    }
}
