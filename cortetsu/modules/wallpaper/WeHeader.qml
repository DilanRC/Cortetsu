import QtQuick
import "../../components"
import "../CortetsuTypography.js" as CortetsuTypography
import "WeTheme.js" as We

// Title with the monitor chooser, the tabs (the Workshop's two and Wallhaven
// only while each is enabled), the links at the right and the accent line under them.
Item {
    id: root

    property string monitorTitle
    property string tab: "installed"
    property bool wallhaven: false
    property bool workshop: false
    property bool wide: true
    signal tabRequested(string tab)
    signal screensRequested()
    signal qualityRequested()
    signal refreshRequested()
    signal compactRequested()
    signal propertiesRequested()
    property bool showProperties: false
    property bool propertiesOpen: false

    implicitHeight: 114
    z: 5

    CortetsuText {
        id: title
        objectName: "weTitle"
        x: We.margin + 13
        y: 30
        text: root.monitorTitle
        textSize: We.fontTitle
        color: We.text
    }
    // The pill next to the title opens «Elegir pantalla».
    // design-lint: allow layout-small-target: Wallpaper Engine's control metrics; the pointer target is the whole row or control
    Rectangle {
        objectName: "weMonitorMenu"
        x: title.x + title.implicitWidth + 12
        y: 40
        width: pillText.implicitWidth + 20
        height: 24
        radius: height / 2
        color: pillMouse.containsMouse ? We.controlHover : We.control
        border.width: pillMouse.activeFocus ? 1 : 0
        border.color: We.accent
        Accessible.role: Accessible.Button
        Accessible.name: qsTr("Elegir pantalla")
        CortetsuText { id: pillText; anchors.centerIn: parent; text: qsTr("Elegir pantalla"); textSize: We.fontNormal; color: We.text }
        MouseArea { id: pillMouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.screensRequested() }
    }

    Row {
        id: tabs
        x: We.margin
        y: 76
        spacing: 4
        Repeater {
            model: [
                { key: "installed", label: qsTr("Instalados"), icon: "image" },
                { key: "discover", label: qsTr("Descubrir"), icon: "explore" },
                { key: "workshop", label: qsTr("Workshop"), icon: "storefront" },
                { key: "wallhaven", label: "Wallhaven", icon: "image_search" }
            ].filter(item => item.key === "installed" || (item.key === "wallhaven" ? root.wallhaven : root.workshop))
            delegate: WeButton {
                required property var modelData
                objectName: "weTab-" + modelData.key
                width: implicitWidth + 12
                label: modelData.label
                icon: modelData.icon
                active: root.tab === modelData.key
                textSize: We.fontNormal
                onClicked: root.tabRequested(modelData.key)
            }
        }
    }

    // The tool buttons keep their labels only while they fit beside the tabs;
    // otherwise they show the icon and say the rest in the tooltip. Measured
    // from the font, not from the row, so the row's width never feeds back.
    readonly property var toolLabels: (root.tab === "installed" ? [qsTr("Actualizar")] : [])
        .concat([qsTr("Pantallas"), qsTr("Configuración"), qsTr("Vista compacta")])
    readonly property real iconToolsWidth: (root.toolLabels.length + (root.showProperties ? 1 : 0))
        * (CortetsuTypography.iconSmallPx + 24 + tools.spacing)
    readonly property real labelsWidth: root.toolLabels.reduce((sum, text) => sum + 6 + toolFont.advanceWidth(text), 0)
    readonly property bool toolsLabelled: root.wide
        && tabs.x + tabs.width + 16 + root.iconToolsWidth + root.labelsWidth <= root.width - tools.anchors.rightMargin
    CortetsuText { id: toolProbe; visible: false; textSize: We.fontNormal }
    FontMetrics { id: toolFont; font: toolProbe.font }

    Row {
        id: tools
        anchors.right: parent.right
        anchors.rightMargin: root.wide ? 15 : We.margin
        y: 76
        spacing: 2
        WeButton {
            objectName: "weProperties"
            visible: root.showProperties
            tone: "flat"
            active: root.propertiesOpen
            icon: "tune"
            tooltipText: qsTr("Propiedades")
            onClicked: root.propertiesRequested()
        }
        WeButton {
            objectName: "weRefresh"
            visible: root.tab === "installed"
            tone: "flat"
            icon: "refresh"
            label: root.toolsLabelled ? qsTr("Actualizar") : ""
            tooltipText: qsTr("Actualizar")
            onClicked: root.refreshRequested()
        }
        WeButton {
            objectName: "wePantallas"
            tone: "flat"
            icon: "desktop_windows"
            label: root.toolsLabelled ? qsTr("Pantallas") : ""
            tooltipText: qsTr("Elegir pantalla")
            onClicked: root.screensRequested()
        }
        WeButton {
            objectName: "weQuality"
            tone: "flat"
            icon: "settings"
            label: root.toolsLabelled ? qsTr("Configuración") : ""
            tooltipText: qsTr("Calidad y reproducción de este monitor")
            onClicked: root.qualityRequested()
        }
        WeButton {
            objectName: "weCompact"
            tone: "flat"
            icon: "close_fullscreen"
            label: root.toolsLabelled ? qsTr("Vista compacta") : ""
            tooltipText: qsTr("Vista compacta")
            onClicked: root.compactRequested()
        }
    }

    Rectangle {
        x: We.margin
        y: 109
        width: root.width - We.margin * 2
        height: 3
        color: We.accent
    }
}
