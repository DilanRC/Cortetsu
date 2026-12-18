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

    property alias text: field.text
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

    function focusSearch(): void { field.forceActiveFocus(); }
    function selectAll(): void { field.selectAll(); }
    readonly property alias searchField: field

    Rectangle {
        id: box
        x: We.margin
        width: Math.min(255, root.width * 0.34)
        height: 32
        color: We.search
        border.width: field.activeFocus ? 1 : 0
        border.color: We.accent
        TextField {
            id: field
            objectName: "weSearch"
            anchors.fill: parent
            leftPadding: 12
            rightPadding: 36
            topPadding: 0
            bottomPadding: 0
            verticalAlignment: TextInput.AlignVCenter
            background: null
            font.family: CortetsuDesign.fontUi
            font.pixelSize: CortetsuConfig.textPx(We.fontMedium - 3)
            color: We.text
            placeholderText: root.placeholderText
            placeholderTextColor: We.hint
            selectionColor: We.accent
            selectedTextColor: We.bg
            selectByMouse: true
            maximumLength: 4096
            Accessible.name: root.placeholderText
            onAccepted: root.accepted()
        }
        CortetsuIcon {
            anchors.right: parent.right
            anchors.rightMargin: 8
            anchors.verticalCenter: parent.verticalCenter
            text: field.text.length > 0 ? "close" : "search"
            iconSize: CortetsuTypography.iconSmallPx
            color: We.text
            MouseArea {
                anchors.fill: parent
                anchors.margins: -6
                enabled: field.text.length > 0
                cursorShape: Qt.PointingHandCursor
                onClicked: { field.clear(); field.forceActiveFocus(); }
            }
        }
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
