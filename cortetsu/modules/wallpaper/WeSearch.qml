import QtQuick
import QtQuick.Controls
import ".."
import "../../components"
import "../../theme"
import "../CortetsuTypography.js" as CortetsuTypography
import "WeTheme.js" as We

// The black search field of Orbital: the tool rows and Wallhaven share it.
Rectangle {
    id: root

    property alias text: field.text
    readonly property alias field: field
    property string placeholderText: qsTr("Buscar")
    signal accepted()
    function clear(): void { field.clear(); field.forceActiveFocus(); }

    implicitWidth: 255
    implicitHeight: 32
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
            Accessible.role: Accessible.Button
            Accessible.name: qsTr("Borrar la búsqueda")
            Accessible.ignored: !enabled
            Accessible.onPressAction: root.clear()
            enabled: field.text.length > 0
            cursorShape: Qt.PointingHandCursor
            onClicked: root.clear()
        }
    }
}
